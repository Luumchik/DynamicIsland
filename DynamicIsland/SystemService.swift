import Foundation
import IOKit.ps
import EventKit

struct SystemInfo {
    var cpu = 0
    var battery: (pct: Int, charging: Bool, plugged: Bool)? = nil

    var payload: [String: Any] {
        var b: Any = NSNull()
        if let bat = battery { b = ["pct": bat.pct, "charging": bat.charging, "plugged": bat.plugged] }
        return ["cpu": cpu, "battery": b]
    }
}

final class SystemService {
    var onUpdate: ((SystemInfo) -> Void)?
    private(set) var info = SystemInfo()
    private var cpuTimer: Timer?
    private var batTimer: Timer?
    private var prev: (idle: UInt64, total: UInt64)?

    var cpuInterval: TimeInterval = 2

    func start() {
        stop()
        prev = nil
        pollCPU()
        pollBattery()
        cpuTimer = Timer.scheduledTimer(withTimeInterval: max(1, cpuInterval), repeats: true) { [weak self] _ in self?.pollCPU() }
        batTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.pollBattery() }
    }

    func stop() {
        cpuTimer?.invalidate(); batTimer?.invalidate()
        cpuTimer = nil; batTimer = nil
    }

    private func cpuTicks() -> (idle: UInt64, total: UInt64)? {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numInfo: mach_msg_type_number_t = 0
        let r = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &numInfo)
        guard r == KERN_SUCCESS, let ptr = cpuInfo else { return nil }
        var idle: UInt64 = 0
        var total: UInt64 = 0
        let states = Int(CPU_STATE_MAX)
        for i in 0..<Int(numCPUs) {
            let base = states * i
            let user = UInt64(UInt32(bitPattern: ptr[base + Int(CPU_STATE_USER)]))
            let sys = UInt64(UInt32(bitPattern: ptr[base + Int(CPU_STATE_SYSTEM)]))
            let nice = UInt64(UInt32(bitPattern: ptr[base + Int(CPU_STATE_NICE)]))
            let idl = UInt64(UInt32(bitPattern: ptr[base + Int(CPU_STATE_IDLE)]))
            idle += idl
            total += user + sys + nice + idl
        }
        let size = vm_size_t(numInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
        vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: ptr)), size)
        return (idle, total)
    }

    private func pollCPU() {
        if let cur = cpuTicks() {
            if let p = prev, cur.total > p.total {
                let dt = Double(cur.total - p.total)
                let di = Double(cur.idle - p.idle)
                info.cpu = max(0, min(100, Int(((1 - di / dt) * 100).rounded())))
            }
            prev = cur
        }
        onUpdate?(info)
    }

    private func pollBattery() {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            info.battery = nil
            onUpdate?(info)
            return
        }
        var found: (pct: Int, charging: Bool, plugged: Bool)?
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(snapshot, ps)?.takeUnretainedValue() as? [String: Any],
                  let cur = (d[kIOPSCurrentCapacityKey] as? NSNumber)?.intValue,
                  let mx = (d[kIOPSMaxCapacityKey] as? NSNumber)?.intValue, mx > 0 else { continue }
            let pct = Int((Double(cur) / Double(mx) * 100).rounded())
            let plugged = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let charging = (d[kIOPSIsChargingKey] as? NSNumber)?.boolValue ?? false
            found = (pct, charging, plugged)
            break
        }
        info.battery = found
        onUpdate?(info)
    }
}


// MARK: - AirPods

/// Следит за подключёнными Bluetooth-наушниками через system_profiler (без доп. прав и фреймворков).
/// При новом подключении шлёт событие "connect" — остров показывает анимацию.
final class AirPodsService {
    var onUpdate: ((_ payload: [String: Any]) -> Void)?
    private(set) var last: [String: Any] = ["connected": false, "event": "update"]

    private var timer: Timer?
    private var busy = false
    private var primed = false              // первый опрос — только запоминаем состояние, без анимации
    private var connectedName: String?
    private var lastSig = ""
    private let queue = DispatchQueue(label: "di.airpods", qos: .utility)

    func start(interval: TimeInterval) {
        stop()
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: max(3, interval), repeats: true) { [weak self] _ in self?.poll() }
    }

    func stop() {
        timer?.invalidate(); timer = nil
        primed = false; connectedName = nil; lastSig = ""
        last = ["connected": false, "event": "update"]
    }

    private func poll() {
        if busy { return }
        busy = true
        queue.async { [weak self] in
            let dev = AirPodsService.readDevice()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.busy = false
                self.handle(dev)
            }
        }
    }

    private func handle(_ dev: [String: Any]?) {
        guard timer != nil else { return }
        let name = dev?["name"] as? String
        let isNew = (name != nil && connectedName == nil && primed)
        connectedName = name
        primed = true

        var payload: [String: Any] = dev ?? [:]
        payload["connected"] = (dev != nil)
        payload["event"] = isNew ? "connect" : "update"

        let sig = "\(name ?? "-")|\(dev?["left"] ?? "")|\(dev?["right"] ?? "")|\(dev?["case"] ?? "")|\(dev?["main"] ?? "")"
        if !isNew && sig == lastSig { return }
        lastSig = sig
        last = payload
        onUpdate?(payload)
    }

    private static func pct(_ v: Any?) -> Any {
        guard let s = v as? String else { return NSNull() }
        let digits = s.filter { $0.isNumber }
        return Int(digits) ?? NSNull()
    }

    /// Первое подключённое аудио-устройство с индикатором заряда (AirPods, Beats и т. п.).
    private static func readDevice() -> [String: Any]? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        p.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let top = (root["SPBluetoothDataType"] as? [[String: Any]])?.first,
              let list = top["device_connected"] as? [[String: Any]] else { return nil }

        for entry in list {
            for (name, v) in entry {
                guard let props = v as? [String: Any] else { continue }
                let hasBattery = props.keys.contains { $0.hasPrefix("device_batteryLevel") }
                let lower = name.lowercased()
                let looksLikePods = lower.contains("airpods") || lower.contains("beats") || lower.contains("powerbeats")
                let minor = (props["device_minorType"] as? String ?? "").lowercased()
                guard looksLikePods || (hasBattery && (minor == "headphones" || minor == "headset")) else { continue }
                return [
                    "name": name,
                    "left": pct(props["device_batteryLevelLeft"]),
                    "right": pct(props["device_batteryLevelRight"]),
                    "case": pct(props["device_batteryLevelCase"]),
                    "main": pct(props["device_batteryLevelMain"]),
                ]
            }
        }
        return nil
    }
}


// MARK: - Приложения Apple: Заметки (AppleScript), Календарь и Напоминания (EventKit)

final class AppleAppsService {
    var onUpdate: (([String: Any]) -> Void)?
    private(set) var last: [String: Any] = [:]

    private let store = EKEventStore()
    private var timer: Timer?
    private var task: Task<Void, Never>?
    private var cfg = (notes: false, calendar: false, reminders: false, days: 3)
    private var busy = false

    func start(notes: Bool, calendar: Bool, reminders: Bool, interval: TimeInterval, days: Int) {
        stop()
        guard notes || calendar || reminders else { return }
        cfg = (notes, calendar, reminders, max(1, days))
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: max(30, interval), repeats: true) { [weak self] _ in self?.refresh() }
    }

    func stop() {
        timer?.invalidate(); timer = nil
        task?.cancel(); task = nil
        busy = false
        last = [:]
    }

    private func refresh() {
        if busy { return }
        busy = true
        let c = cfg
        task = Task { [weak self] in
            guard let self = self else { return }
            var out: [String: Any] = [:]
            if c.notes { out["notes"] = await self.readNotes() }
            if c.calendar { out["events"] = await self.readEvents(days: c.days) }
            if c.reminders { out["reminders"] = await self.readReminders() }
            let result = out
            await MainActor.run {
                self.busy = false
                guard self.timer != nil else { return }
                self.last = result
                self.onUpdate?(result)
            }
        }
    }

    // MARK: Заметки

    private func readNotes() async -> [String: Any] {
        let script = """
        set us to character id 31
        set rs to character id 30
        tell application "Notes"
            set out to ""
            set total to count of notes
            if total > 3 then set total to 3
            repeat with i from 1 to total
                set nt to note i
                set b to plaintext of nt
                if (length of b) > 400 then set b to text 1 thru 400 of b
                set out to out & (name of nt) & us & b & rs
            end repeat
            return out
        end tell
        """
        do {
            let raw = try await runOSA(script, timeout: 10)
            var items: [[String: Any]] = []
            for rec in raw.components(separatedBy: "\u{1E}") {
                let p = rec.components(separatedBy: "\u{1F}")
                guard p.count >= 2 else { continue }
                let title = p[0].trimmingCharacters(in: .whitespacesAndNewlines)
                var body = p[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if body.hasPrefix(title) { body = String(body.dropFirst(title.count)).trimmingCharacters(in: .whitespacesAndNewlines) }
                items.append(["title": title, "body": body])
            }
            return ["status": items.isEmpty ? "none" : "ok", "items": items]
        } catch let e as OSAFailure {
            return ["status": e.message.contains("-1743") ? "denied" : "error", "items": [[String: Any]]()]
        } catch {
            return ["status": "error", "items": [[String: Any]]()]
        }
    }

    // MARK: Календарь

    private func readEvents(days: Int) async -> [String: Any] {
        var granted = false
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: granted = true
        case .notDetermined: granted = (try? await store.requestFullAccessToEvents()) ?? false
        default: granted = false
        }
        guard granted else { return ["status": "denied", "items": [[String: Any]]()] }
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now.addingTimeInterval(86400 * 3)
        let pred = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        let evs = store.events(matching: pred).filter { $0.endDate > now }.sorted { $0.startDate < $1.startDate }
        var items: [[String: Any]] = []
        for e in evs.prefix(4) {
            items.append(["title": e.title ?? "", "start": e.startDate.timeIntervalSince1970,
                          "end": e.endDate.timeIntervalSince1970, "allDay": e.isAllDay])
        }
        return ["status": items.isEmpty ? "none" : "ok", "items": items]
    }

    // MARK: Напоминания

    private func readReminders() async -> [String: Any] {
        var granted = false
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: granted = true
        case .notDetermined: granted = (try? await store.requestFullAccessToReminders()) ?? false
        default: granted = false
        }
        guard granted else { return ["status": "denied", "items": [[String: Any]]()] }
        let pred = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        let list: [EKReminder] = await withCheckedContinuation { cont in
            store.fetchReminders(matching: pred) { cont.resume(returning: $0 ?? []) }
        }
        func due(_ r: EKReminder) -> Date? { r.dueDateComponents.flatMap { Calendar.current.date(from: $0) } }
        let sorted = list.sorted { a, b in
            switch (due(a), due(b)) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            default: return false
            }
        }
        var items: [[String: Any]] = []
        for r in sorted.prefix(4) {
            var it: [String: Any] = ["title": r.title ?? ""]
            if let d = due(r) { it["due"] = d.timeIntervalSince1970 }
            items.append(it)
        }
        return ["status": items.isEmpty ? "none" : "ok", "items": items, "count": list.count]
    }
}
