import Foundation

/// Снимок состояния, который приложение пишет на диск, а виджеты (WidgetKit) читают.
/// Файл: ~/Library/Application Support/DynamicIsland/shared.json
/// (виджет в песочнице читает его через temporary-exception entitlement, без App Group).
struct DISnapshot: Codable {
    var hasTrack = false
    var playing = false
    var title = ""
    var artist = ""
    var source = ""
    var artwork: Data? = nil        // маленькая JPEG-обложка
    var timerEnd: Date? = nil       // когда таймер закончится (если идёт)
    var timerRemaining = 0          // секунд осталось (если на паузе)
    var timerTotal = 0
    var timerLabel = ""
    var cpu = 0
    var batteryPct: Int? = nil
    var batteryCharging = false
    var notes = ""                  // заголовок и текст последней заметки из приложения «Заметки»
    var events: [String] = []       // ближайшие события из «Календаря»
    var accent = ApplePalette.fallback
    var updated = Date()
}

/// Официальные системные цвета Apple (dark appearance). Приложение использует только их:
/// blue, purple, pink, red, orange, yellow, green и graphite — как в «Системных настройках».
enum ApplePalette {
    static let fallback = "#0a84ff"
    static let accents = ["#0a84ff", "#bf5af2", "#ff375f", "#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#8e8e93"]

    /// Ближайший системный цвет к произвольному HEX (так старые настройки переезжают на палитру Apple).
    static func snap(_ hex: String) -> String {
        let h = hex.lowercased()
        if accents.contains(h) { return h }
        func rgb(_ s: String) -> (Int, Int, Int)? {
            let t = s.hasPrefix("#") ? String(s.dropFirst()) : s
            guard t.count == 6, let n = Int(t, radix: 16) else { return nil }
            return ((n >> 16) & 255, (n >> 8) & 255, n & 255)
        }
        guard let c = rgb(h) else { return fallback }
        var best = fallback
        var bestDist = Int.max
        for a in accents {
            guard let p = rgb(a) else { continue }
            let d = (p.0 - c.0) * (p.0 - c.0) + (p.1 - c.1) * (p.1 - c.1) + (p.2 - c.2) * (p.2 - c.2)
            if d < bestDist { bestDist = d; best = a }
        }
        return best
    }
}

enum DIShared {
    /// Настоящий домашний каталог (внутри песочницы NSHomeDirectory() указывает в контейнер).
    static var realHome: String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return String(cString: dir)
        }
        return NSHomeDirectory()
    }

    static var directory: URL {
        URL(fileURLWithPath: realHome, isDirectory: true)
            .appendingPathComponent("Library/Application Support/DynamicIsland", isDirectory: true)
    }

    static var fileURL: URL { directory.appendingPathComponent("shared.json") }

    static func write(_ snap: DISnapshot) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let enc = JSONEncoder()
            enc.dateEncodingStrategy = .secondsSince1970
            try enc.encode(snap).write(to: fileURL, options: .atomic)
        } catch {
            NSLog("DynamicIsland: cannot write shared.json: \(error.localizedDescription)")
        }
    }

    static func read() -> DISnapshot {
        guard let data = try? Data(contentsOf: fileURL) else { return DISnapshot() }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .secondsSince1970
        return (try? dec.decode(DISnapshot.self, from: data)) ?? DISnapshot()
    }
}
