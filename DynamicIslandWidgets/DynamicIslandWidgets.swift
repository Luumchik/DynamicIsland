import SwiftUI
import WidgetKit
import AppKit

// Оформление виджетов — по правилам Apple HIG для WidgetKit:
// • системный фон контейнера (светлая/тёмная тема и «тонированный» режим работают сами);
// • цвета только системные: .primary / .secondary / .tertiary / .quaternary и системные цвета Apple;
// • шрифт SF с моноширинными цифрами, отступы по сетке 4 pt, символы SF Symbols.

// MARK: - Данные

struct DIEntry: TimelineEntry {
    let date: Date
    let snap: DISnapshot
}

extension DISnapshot {
    static var sample: DISnapshot {
        var s = DISnapshot()
        s.hasTrack = true
        s.playing = true
        s.title = "Midnight City"
        s.artist = "Aurora Lights"
        s.source = "Music"
        s.timerRemaining = 17 * 60
        s.timerTotal = 25 * 60
        s.timerLabel = "Focus"
        s.cpu = 23
        s.batteryPct = 82
        return s
    }
}

struct DIProvider: TimelineProvider {
    func placeholder(in context: Context) -> DIEntry { DIEntry(date: Date(), snap: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (DIEntry) -> Void) {
        completion(DIEntry(date: Date(), snap: context.isPreview ? .sample : DIShared.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DIEntry>) -> Void) {
        let snap = DIShared.read()
        let now = Date()
        var entries = [DIEntry(date: now, snap: snap)]
        // когда таймер закончится — виджет перерисуется в состоянии «время вышло»
        if let end = snap.timerEnd, end > now { entries.append(DIEntry(date: end, snap: snap)) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60))))
    }
}

// MARK: - Палитра

/// Акцент из настроек → системный цвет Apple (blue, purple, pink, red, orange, yellow, green, graphite).
enum AppleTint {
    static func color(_ hex: String) -> Color {
        switch ApplePalette.snap(hex) {
        case "#bf5af2": return .purple
        case "#ff375f": return .pink
        case "#ff453a": return .red
        case "#ff9f0a": return .orange
        case "#ffd60a": return .yellow
        case "#30d158": return .green
        case "#8e8e93": return .gray
        default: return .blue
        }
    }
}

private func mmss(_ sec: Int) -> String {
    let t = max(0, sec)
    return String(format: "%d:%02d", t / 60, t % 60)
}

/// Заголовок виджета: символ + название, 13 pt semibold, цвет акцента.
private struct WidgetHeader: View {
    let symbol: String
    let title: String
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
            Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(tint)
        .widgetAccentable()
    }
}

// MARK: - Сейчас играет

struct NowPlayingView: View {
    let entry: DIEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.snap
        let tint = AppleTint.color(s.accent)
        Group {
            if s.hasTrack {
                if family == .systemSmall { small(s, tint) } else { medium(s, tint) }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "music.note").font(.system(size: 28, weight: .regular)).foregroundStyle(tint).widgetAccentable()
                    Text("Ничего не играет").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .containerBackground(.background, for: .widget)
        .widgetURL(URL(string: "dynamicisland://settings"))
    }

    private func art(_ s: DISnapshot, size: CGFloat) -> some View {
        Group {
            if let d = s.artwork, let img = NSImage(data: d) {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Rectangle().fill(.quaternary)
                    Image(systemName: "music.note").font(.system(size: size * 0.34)).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous).strokeBorder(.quaternary, lineWidth: 0.5))
    }

    private func small(_ s: DISnapshot, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                art(s, size: 52)
                Spacer(minLength: 0)
                Image(systemName: s.playing ? "waveform" : "pause.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                    .widgetAccentable()
            }
            Spacer(minLength: 8)
            Text(s.title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
            Text(s.artist).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ s: DISnapshot, _ tint: Color) -> some View {
        HStack(spacing: 16) {
            art(s, size: 108)
            VStack(alignment: .leading, spacing: 0) {
                Text(s.source).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint).widgetAccentable()
                Spacer(minLength: 4)
                Text(s.title).font(.system(size: 17, weight: .semibold)).lineLimit(2)
                Text(s.artist).font(.system(size: 15)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 8)
                HStack(spacing: 28) {
                    Link(destination: URL(string: "dynamicisland://prev")!) { Image(systemName: "backward.fill") }
                    Link(destination: URL(string: "dynamicisland://playpause")!) {
                        Image(systemName: s.playing ? "pause.fill" : "play.fill").font(.system(size: 24))
                    }
                    Link(destination: URL(string: "dynamicisland://next")!) { Image(systemName: "forward.fill") }
                }
                .font(.system(size: 18))
                .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DINowPlaying", provider: DIProvider()) { entry in
            NowPlayingView(entry: entry)
        }
        .configurationDisplayName("Сейчас играет")
        .description("Трек из Spotify, Музыки или YouTube Music.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Таймер

struct TimerView: View {
    let entry: DIEntry

    var body: some View {
        let s = entry.snap
        let tint = AppleTint.color(s.accent)
        let title = s.timerLabel.isEmpty ? "Фокус" : s.timerLabel
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(symbol: "timer", title: title, tint: tint)
            Spacer(minLength: 0)
            if let end = s.timerEnd, end > entry.date {
                let start = end.addingTimeInterval(-TimeInterval(max(1, s.timerTotal)))
                Text(timerInterval: entry.date...end, countsDown: true)
                    .font(.system(size: 40, weight: .semibold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Spacer().frame(height: 12)
                ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(tint)
            } else if s.timerEnd != nil {
                Text("0:00").font(.system(size: 40, weight: .semibold)).monospacedDigit()
                Spacer().frame(height: 12)
                Text("Время вышло").font(.system(size: 13, weight: .semibold)).foregroundStyle(tint).widgetAccentable()
            } else {
                let total = max(1, s.timerTotal)
                let remaining = s.timerRemaining > 0 ? s.timerRemaining : total
                Text(mmss(remaining)).font(.system(size: 40, weight: .semibold)).monospacedDigit()
                Spacer().frame(height: 12)
                ProgressView(value: Double(remaining), total: Double(total)).tint(tint)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.background, for: .widget)
        .widgetURL(URL(string: "dynamicisland://settings"))
    }
}

struct TimerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DITimer", provider: DIProvider()) { entry in
            TimerView(entry: entry)
        }
        .configurationDisplayName("Таймер")
        .description("Таймер фокуса из Dynamic Island.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Система

struct RingGauge: View {
    let value: Double      // 0...1
    let label: String
    let caption: String
    let tint: Color
    var size: CGFloat = 60

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 7)
                Circle().trim(from: 0, to: CGFloat(max(0.001, min(1, value))))
                    .stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
                Text(label).font(.system(size: 15, weight: .semibold)).monospacedDigit()
            }
            .frame(width: size, height: size)
            Text(caption).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}

struct SystemView: View {
    let entry: DIEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.snap
        let tint = AppleTint.color(s.accent)
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(symbol: "cpu", title: "Система", tint: tint)
            Spacer(minLength: 0)
            HStack(spacing: family == .systemSmall ? 16 : 36) {
                if let b = s.batteryPct {
                    RingGauge(value: Double(b) / 100, label: "\(b)%",
                              caption: s.batteryCharging ? "Заряжается" : "Батарея",
                              tint: s.batteryCharging ? .green : (b <= 20 ? .red : tint),
                              size: family == .systemSmall ? 56 : 68)
                }
                RingGauge(value: Double(s.cpu) / 100, label: "\(s.cpu)%", caption: "Процессор", tint: tint,
                          size: family == .systemSmall ? 56 : 68)
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
        }
        .containerBackground(.background, for: .widget)
        .widgetURL(URL(string: "dynamicisland://settings"))
    }
}

struct SystemWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DISystem", provider: DIProvider()) { entry in
            SystemView(entry: entry)
        }
        .configurationDisplayName("Система")
        .description("Заряд батареи и загрузка процессора.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Часы

struct ClockEntry: TimelineEntry {
    let date: Date
    let accent: String
}

struct ClockProvider: TimelineProvider {
    func placeholder(in context: Context) -> ClockEntry { ClockEntry(date: Date(), accent: ApplePalette.fallback) }
    func getSnapshot(in context: Context, completion: @escaping (ClockEntry) -> Void) {
        completion(ClockEntry(date: Date(), accent: DIShared.read().accent))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ClockEntry>) -> Void) {
        let accent = DIShared.read().accent
        let cal = Calendar.current
        let start = cal.date(bySetting: .second, value: 0, of: Date()) ?? Date()
        // по записи на каждую минуту на час вперёд — стрелки двигаются без обращения к приложению
        let entries = (0..<60).map { ClockEntry(date: start.addingTimeInterval(Double($0) * 60), accent: accent) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct AnalogClock: View {
    let date: Date
    let tint: Color

    var body: some View {
        let cal = Calendar.current
        let h = Double(cal.component(.hour, from: date) % 12)
        let m = Double(cal.component(.minute, from: date))
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().strokeBorder(.quaternary, lineWidth: 1.5)
                ForEach(0..<12, id: \.self) { i in
                    let major = i % 3 == 0
                    Capsule().fill(major ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                        .frame(width: major ? 2.5 : 1.5, height: d * (major ? 0.08 : 0.05))
                        .offset(y: -d * 0.40)
                        .rotationEffect(.degrees(Double(i) * 30))
                }
                Capsule().fill(.primary).frame(width: 4.5, height: d * 0.26).offset(y: -d * 0.13)
                    .rotationEffect(.degrees((h + m / 60) * 30))
                Capsule().fill(.primary).frame(width: 3, height: d * 0.37).offset(y: -d * 0.185)
                    .rotationEffect(.degrees(m * 6))
                Circle().fill(tint).frame(width: d * 0.075, height: d * 0.075).widgetAccentable()
            }
            .frame(width: d, height: d)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

struct ClockView: View {
    let entry: ClockEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let tint = AppleTint.color(entry.accent)
        Group {
            if family == .systemSmall {
                AnalogClock(date: entry.date, tint: tint)
            } else {
                HStack(spacing: 20) {
                    AnalogClock(date: entry.date, tint: tint).frame(width: 116)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.date.formatted(.dateTime.weekday(.wide)).capitalized)
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(tint).widgetAccentable()
                        Text(entry.date, style: .time)
                            .font(.system(size: 44, weight: .semibold)).monospacedDigit()
                        Text(entry.date.formatted(.dateTime.day().month(.wide)))
                            .font(.system(size: 15)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .containerBackground(.background, for: .widget)
        .widgetURL(URL(string: "dynamicisland://open?app=Clock"))
    }
}

struct ClockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DIClock", provider: ClockProvider()) { entry in
            ClockView(entry: entry)
        }
        .configurationDisplayName("Часы")
        .description("Аналоговые часы в системных цветах.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Заметки

struct NotesView: View {
    let entry: DIEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.snap
        let tint = AppleTint.color(s.accent)
        VStack(alignment: .leading, spacing: 8) {
            WidgetHeader(symbol: "note.text", title: "Заметки", tint: tint)
            if s.notes.isEmpty {
                Text("Включите страницу «Заметки» в острове — текст берётся из приложения «Заметки».")
                    .font(.system(size: 13)).foregroundStyle(.secondary)
            } else {
                let parts = s.notes.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
                Text(String(parts.first ?? "")).font(.system(size: 17, weight: .semibold)).lineLimit(2)
                if parts.count > 1 {
                    Text(String(parts[1]))
                        .font(.system(size: family == .systemSmall ? 13 : 15)).foregroundStyle(.secondary)
                        .lineLimit(family == .systemLarge ? 16 : (family == .systemMedium ? 4 : 4))
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.background, for: .widget)
        .widgetURL(URL(string: "dynamicisland://open?app=Notes"))
    }
}

struct NotesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DINotes", provider: DIProvider()) { entry in
            NotesView(entry: entry)
        }
        .configurationDisplayName("Заметки")
        .description("Последняя заметка из приложения «Заметки».")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Календарь

struct DayEntry: TimelineEntry {
    let date: Date
    let accent: String
    var events: [String] = []
}

struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { DayEntry(date: Date(), accent: ApplePalette.fallback) }
    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        let s = DIShared.read()
        completion(DayEntry(date: Date(), accent: s.accent, events: s.events))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let now = Date()
        let midnight = Calendar.current.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0),
                                                 matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
        let s = DIShared.read()
        let refresh = min(midnight, now.addingTimeInterval(15 * 60))
        completion(Timeline(entries: [DayEntry(date: now, accent: s.accent, events: s.events)], policy: .after(refresh)))
    }
}

struct CalendarView: View {
    let entry: DayEntry
    @Environment(\.widgetFamily) private var family

    private var cal: Calendar { var c = Calendar.current; c.firstWeekday = 2; return c }   // неделя с понедельника

    var body: some View {
        let tint = AppleTint.color(entry.accent)
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 0) {
                    Text(entry.date.formatted(.dateTime.weekday(.wide)).uppercased())
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(tint).widgetAccentable()
                    Text(entry.date.formatted(.dateTime.day()))
                        .font(.system(size: 56, weight: .semibold)).monospacedDigit()
                    Spacer(minLength: 0)
                    if let ev = entry.events.first {
                        eventLine(ev, tint)
                    } else {
                        Text(entry.date.formatted(.dateTime.month(.wide).year()).capitalized)
                            .font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(entry.date.formatted(.dateTime.weekday(.wide)).uppercased())
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(tint).widgetAccentable()
                        Text(entry.date.formatted(.dateTime.day()))
                            .font(.system(size: 52, weight: .semibold)).monospacedDigit()
                        Spacer(minLength: 6)
                        ForEach(Array(entry.events.prefix(2).enumerated()), id: \.offset) { _, ev in
                            eventLine(ev, tint).padding(.bottom, 4)
                        }
                    }
                    .frame(maxWidth: 136, maxHeight: .infinity, alignment: .leading)
                    monthGrid(tint)
                }
            }
        }
        .containerBackground(.background, for: .widget)
        .widgetURL(URL(string: "dynamicisland://open?app=Calendar"))
    }

    /// Событие: цветная полоска + название, как в приложении «Календарь».
    private func eventLine(_ title: String, _ tint: Color) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(tint).frame(width: 3).widgetAccentable()
            Text(title).font(.system(size: 13, weight: .medium)).lineLimit(2)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func monthGrid(_ tint: Color) -> some View {
        let c = cal
        let first = c.date(from: c.dateComponents([.year, .month], from: entry.date))!
        let days = c.range(of: .day, in: .month, for: first)!.count
        let lead = (c.component(.weekday, from: first) - c.firstWeekday + 7) % 7
        let today = c.component(.day, from: entry.date)
        let heads = c.veryShortStandaloneWeekdaySymbols
        let order = (0..<7).map { heads[($0 + c.firstWeekday - 1) % 7] }
        let cells: [Int?] = Array(repeating: nil, count: lead) + (1...days).map { Optional($0) }
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        return VStack(spacing: 2) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(order[i]).font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<rows.count, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        let d: Int? = i < rows[r].count ? rows[r][i] : nil
                        Text(d.map { String($0) } ?? "")
                            .font(.system(size: 10, weight: d == today ? .bold : .regular)).monospacedDigit()
                            .foregroundStyle(d == today ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                            .frame(maxWidth: .infinity, minHeight: 16)
                            .background(Circle().fill(d == today ? tint : .clear).frame(width: 18, height: 18))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DICalendar", provider: DayProvider()) { entry in
            CalendarView(entry: entry)
        }
        .configurationDisplayName("Календарь")
        .description("Дата, месяц и ближайшие события из приложения «Календарь».")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Bundle

@main
struct DynamicIslandWidgetBundle: WidgetBundle {
    var body: some Widget {
        NowPlayingWidget()
        TimerWidget()
        SystemWidget()
        ClockWidget()
        NotesWidget()
        CalendarWidget()
    }
}
