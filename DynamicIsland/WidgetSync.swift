import AppKit
import Foundation
import WidgetKit

/// Собирает данные (музыка, таймер, система) в DISnapshot, пишет в shared.json
/// и просит WidgetKit обновить виджеты (не чаще чем раз в ~8 секунд).
final class WidgetSync {
    var enabled = true { didSet { if enabled { lastSig = ""; commit() } } }

    private var snap = DISnapshot()
    private var lastSig = ""
    private var lastReload = Date.distantPast
    private var reloadWork: DispatchWorkItem?
    private var artKey = ""
    private var artTask: Task<Void, Never>?

    // MARK: входящие данные

    func updateMusic(_ info: MusicInfo?) {
        guard let i = info else {
            snap.hasTrack = false; snap.playing = false; snap.title = ""; snap.artist = ""; snap.source = ""
            snap.artwork = nil; artKey = ""
            commit()
            return
        }
        snap.hasTrack = true
        snap.playing = i.playing
        snap.title = i.title
        snap.artist = i.artist
        snap.source = i.app
        let key = i.app + "|" + i.id + "|" + i.title
        if key != artKey {
            artKey = key
            snap.artwork = nil
            artTask?.cancel()
            if let raw = i.artData {
                snap.artwork = Self.thumbnail(raw)
            } else if i.artURL.hasPrefix("http"), let url = URL(string: i.artURL) {
                artTask = Task { [weak self] in
                    guard let (data, _) = try? await URLSession.shared.data(from: url), !Task.isCancelled else { return }
                    guard let owner = self else { return }
                    await MainActor.run {
                        guard owner.artKey == key else { return }
                        owner.snap.artwork = Self.thumbnail(data)
                        owner.commit()
                    }
                }
            }
        }
        commit()
    }

    func updateSystem(_ s: SystemInfo) {
        snap.cpu = s.cpu
        snap.batteryPct = s.battery?.pct
        snap.batteryCharging = s.battery?.charging ?? false
        commit()
    }

    func updateTimer(running: Bool, remaining: Int, total: Int, label: String) {
        snap.timerTotal = total
        snap.timerLabel = label
        snap.timerRemaining = remaining
        if running {
            let newEnd = Date().addingTimeInterval(TimeInterval(remaining))
            // не перезаписываем конец таймера из-за дрожания в пару секунд
            if let old = snap.timerEnd, abs(old.timeIntervalSince(newEnd)) < 7 { /* keep */ } else { snap.timerEnd = newEnd }
        } else {
            snap.timerEnd = nil
        }
        commit()
    }

    /// Данные из приложений Apple (Заметки, Календарь) → виджеты рабочего стола.
    func updateApple(_ p: [String: Any]) {
        if let n = p["notes"] as? [String: Any] {
            if let f = (n["items"] as? [[String: Any]])?.first {
                snap.notes = ((f["title"] as? String) ?? "") + "\n" + ((f["body"] as? String) ?? "")
            } else { snap.notes = "" }
        }
        if let e = p["events"] as? [String: Any] {
            let fmt = DateFormatter(); fmt.dateStyle = .none; fmt.timeStyle = .short
            let items = (e["items"] as? [[String: Any]]) ?? []
            snap.events = items.prefix(3).map { it in
                let t = (it["title"] as? String) ?? ""
                if (it["allDay"] as? Bool) == true { return t }
                let d = Date(timeIntervalSince1970: (it["start"] as? Double) ?? 0)
                return fmt.string(from: d) + " " + t
            }
        }
        commit()
    }

    func updateAccent(_ hex: String) {
        snap.accent = hex
        commit()
    }

    // MARK: запись и обновление

    private func commit() {
        guard enabled else { return }
        let endBucket = snap.timerEnd.map { Int($0.timeIntervalSince1970 / 3) } ?? 0
        let sig = [
            "\(snap.hasTrack)", "\(snap.playing)", snap.title, snap.artist, snap.source,
            "\(snap.artwork?.count ?? 0)", "\(endBucket)", "\(snap.timerRemaining / 5)", "\(snap.timerTotal)", snap.timerLabel,
            "\(snap.cpu / 10)", "\(snap.batteryPct ?? -1)", "\(snap.batteryCharging)", snap.accent, snap.notes, snap.events.joined(separator: "§"),
        ].joined(separator: "|")
        if sig == lastSig { return }
        lastSig = sig
        snap.updated = Date()
        DIShared.write(snap)
        scheduleReload()
    }

    private func scheduleReload() {
        let elapsed = Date().timeIntervalSince(lastReload)
        if elapsed >= 8 {
            reloadNow()
        } else if reloadWork == nil {
            let work = DispatchWorkItem { [weak self] in self?.reloadNow() }
            reloadWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (8 - elapsed), execute: work)
        }
    }

    private func reloadNow() {
        reloadWork = nil
        lastReload = Date()
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: превью обложки

    static func thumbnail(_ data: Data, maxDim: CGFloat = 200) -> Data? {
        guard let img = NSImage(data: data), img.size.width > 0, img.size.height > 0 else { return nil }
        let scale = min(1, maxDim / max(img.size.width, img.size.height))
        let w = max(1, Int(img.size.width * scale))
        let h = max(1, Int(img.size.height * scale))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        img.draw(in: NSRect(x: 0, y: 0, width: w, height: h), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }
}
