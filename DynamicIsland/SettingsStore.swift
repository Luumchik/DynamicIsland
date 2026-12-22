import Foundation

/// Порт настроек из main.js: те же ключи, те же диапазоны, та же валидация.
final class SettingsStore {
    static let widgetIDs = ["music", "timer", "clock", "system", "notes", "calendar", "reminders"]

    static let defaults: [String: Any] = [
        "language": "auto",
        "islandEnabled": true,
        "expandMode": "hover",
        "hoverDelay": 0.08,
        "collapseDelay": 0.2,
        "peekDuration": 3.0,
        "display": "auto",
        "launchAtLogin": false,
        "showInDock": true,

        "background": "black",
        "accent": "#0a84ff",          // systemBlue
        "customBg": "#1c1c1e",        // systemGray6
        "expandedWidth": 480.0,
        "expandedHeight": 168.0,
        "cornerRadius": 38.0,
        "compactExtra": 140.0,
        "notchAuto": true,
        "notchWidth": 186.0,
        "notchHeight": 32.0,
        "shadow": true,
        "calibrate": false,
        "showArtwork": true,
        "showWaveform": true,

        "springResponse": 0.45,
        "springDamping": 0.72,

        "widgetOrder": ["music", "timer", "clock", "system", "notes", "calendar", "reminders"],
        "widgetEnabled": ["music": true, "timer": true, "clock": false, "system": false, "notes": false, "calendar": false, "reminders": false],
        "compactWidget": "auto",

        "musicSource": "music",
        "demoTitle": "Midnight City",
        "demoArtist": "Aurora Lights",
        "peekOnTrack": true,

        "timerMinutes": 25.0,
        "timerLabel": "",
        "timerSound": true,
        "peekOnTimer": true,

        "clock24h": true,
        "clockSeconds": false,
        "clockDate": true,

        "systemCpu": true,
        "systemBattery": true,

        // новое: обновлять виджеты WidgetKit
        "widgetsSync": true,

        // приложения Apple
        "appleRefreshSeconds": 60.0,
        "calendarDays": 3.0,
        "worldClocks": "",

        // AirPods
        "podsEnabled": true,
        "podsDuration": 4.0,
        "podsSound": true,
        "podsShowCase": true,
        "podsPollSeconds": 8.0,

        // дополнительно
        "autoRotate": false,
        "autoRotateSeconds": 8.0,
        "showDots": true,
        "systemPollSeconds": 2.0,
        "lowBattery": 20.0,
        "shadowStrength": 0.5,
    ]

    static let ranges: [String: (Double, Double)] = [
        "hoverDelay": (0, 0.6), "collapseDelay": (0, 1), "peekDuration": (1, 10),
        "expandedWidth": (360, 560), "expandedHeight": (150, 230), "cornerRadius": (14, 48),
        "compactExtra": (80, 240), "notchWidth": (100, 300), "notchHeight": (20, 48),
        "springResponse": (0.2, 0.9), "springDamping": (0.35, 1), "timerMinutes": (1, 180),
        "podsDuration": (2, 10), "podsPollSeconds": (3, 30), "autoRotateSeconds": (3, 30),
        "systemPollSeconds": (1, 10), "appleRefreshSeconds": (30, 600), "calendarDays": (1, 14), "lowBattery": (5, 50), "shadowStrength": (0.1, 1),
    ]
    static let integers: Set<String> = ["timerMinutes", "expandedWidth", "expandedHeight", "cornerRadius",
                                        "compactExtra", "notchWidth", "notchHeight", "peekDuration",
                                        "podsPollSeconds", "autoRotateSeconds", "systemPollSeconds", "lowBattery", "appleRefreshSeconds", "calendarDays"]
    static let enums: [String: [String]] = [
        "language": ["auto", "ru", "en"],
        "expandMode": ["hover", "click"],
        "background": ["black", "graphite", "tinted"],
        "compactWidget": ["auto", "none"] + widgetIDs,
        "musicSource": ["music"],
    ]
    static let colors: Set<String> = ["accent", "customBg"]

    enum Kind { case bool, number, string, other }

    static func kind(_ v: Any) -> Kind {
        if v is String { return .string }
        if let n = v as? NSNumber {
            return CFGetTypeID(n) == CFBooleanGetTypeID() ? .bool : .number
        }
        return .other
    }

    private(set) var values: [String: Any] = SettingsStore.defaults
    private(set) var isFirstRun = true
    private var saveWork: DispatchWorkItem?

    var fileURL: URL { DIShared.directory.appendingPathComponent("settings.json") }

    // MARK: typed access

    func bool(_ key: String) -> Bool { (values[key] as? NSNumber)?.boolValue ?? false }
    func double(_ key: String) -> Double { (values[key] as? NSNumber)?.doubleValue ?? 0 }
    func string(_ key: String) -> String { values[key] as? String ?? "" }
    func widgetEnabled(_ id: String) -> Bool { (values["widgetEnabled"] as? [String: Bool])?[id] ?? false }

    // MARK: sanitize

    func sanitize(_ patch: [String: Any], base: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in patch {
            guard let def = SettingsStore.defaults[k] else { continue }

            if k == "musicSource" { out[k] = "music"; continue }

            if k == "widgetOrder" {
                guard let arr = v as? [Any] else { continue }
                var order: [String] = []
                for item in arr {
                    if let s = item as? String, SettingsStore.widgetIDs.contains(s), !order.contains(s) { order.append(s) }
                }
                for w in SettingsStore.widgetIDs where !order.contains(w) { order.append(w) }
                out[k] = order
                continue
            }
            if k == "widgetEnabled" {
                guard let d = v as? [String: Any] else { continue }
                var next = (base[k] as? [String: Bool]) ?? [:]
                for w in SettingsStore.widgetIDs {
                    if let x = d[w] as? NSNumber { next[w] = x.boolValue }
                }
                out[k] = next
                continue
            }

            let dk = SettingsStore.kind(def)
            guard dk == SettingsStore.kind(v) else { continue }
            switch dk {
            case .bool:
                out[k] = (v as? NSNumber)?.boolValue ?? false
            case .number:
                guard var n = (v as? NSNumber)?.doubleValue, n.isFinite else { continue }
                if let r = SettingsStore.ranges[k] { n = min(r.1, max(r.0, n)) }
                if SettingsStore.integers.contains(k) { n = n.rounded() }
                out[k] = n
            case .string:
                guard let s = v as? String else { continue }
                if let allowed = SettingsStore.enums[k] {
                    if allowed.contains(s) { out[k] = s }
                } else if SettingsStore.colors.contains(k) {
                    if s.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil {
                        // акцент — только из системной палитры Apple
                        out[k] = k == "accent" ? ApplePalette.snap(s) : s.lowercased()
                    }
                } else if k == "notesText" {
                    out[k] = String(s.prefix(600))
                } else {
                    out[k] = String(s.prefix(60))
                }
            case .other:
                continue
            }
        }
        return out
    }

    // MARK: apply / persist

    /// Применяет патч и возвращает (старые, новые) значения.
    @discardableResult
    func apply(_ patch: [String: Any]) -> ([String: Any], [String: Any]) {
        let prev = values
        let clean = sanitize(patch, base: values)
        for (k, v) in clean { values[k] = v }
        scheduleSave()
        return (prev, values)
    }

    func load() {
        isFirstRun = !FileManager.default.fileExists(atPath: fileURL.path)
        guard let data = try? Data(contentsOf: fileURL),
              let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        let clean = sanitize(raw, base: values)
        for (k, v) in clean { values[k] = v }
    }

    func scheduleSave() {
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    func saveNow() {
        do {
            try FileManager.default.createDirectory(at: DIShared.directory, withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("DynamicIsland: save settings failed: \(error.localizedDescription)")
        }
    }

    static func changed(_ prev: [String: Any], _ next: [String: Any], _ keys: [String]) -> Bool {
        for k in keys {
            let a = prev[k] as AnyObject?
            let b = next[k] as AnyObject?
            if let a = a, let b = b { if !a.isEqual(b) { return true } }
            else if (a == nil) != (b == nil) { return true }
        }
        return false
    }
}
