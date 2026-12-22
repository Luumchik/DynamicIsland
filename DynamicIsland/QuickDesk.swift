import AppKit
import SwiftUI
import Carbon

struct AppleDeskApp: Identifiable {
    let name: String
    let ru: String
    let bundle: String
    let symbol: String
    let category: String
    var id: String { bundle }

    static let all: [AppleDeskApp] = [
        .init(name: "Notes", ru: "Заметки", bundle: "com.apple.Notes", symbol: "note.text", category: "work"),
        .init(name: "Reminders", ru: "Напоминания", bundle: "com.apple.reminders", symbol: "checklist", category: "work"),
        .init(name: "Calendar", ru: "Календарь", bundle: "com.apple.iCal", symbol: "calendar", category: "work"),
        .init(name: "Shortcuts", ru: "Команды", bundle: "com.apple.shortcuts", symbol: "square.stack.3d.up", category: "work"),
        .init(name: "TextEdit", ru: "TextEdit", bundle: "com.apple.TextEdit", symbol: "doc.text", category: "work"),
        .init(name: "Calculator", ru: "Калькулятор", bundle: "com.apple.calculator", symbol: "plus.forwardslash.minus", category: "tools"),
        .init(name: "Clock", ru: "Часы", bundle: "com.apple.clock", symbol: "clock", category: "tools"),
        .init(name: "Finder", ru: "Finder", bundle: "com.apple.finder", symbol: "folder", category: "tools"),
        .init(name: "Preview", ru: "Просмотр", bundle: "com.apple.Preview", symbol: "photo", category: "tools"),
        .init(name: "System Settings", ru: "Системные настройки", bundle: "com.apple.systempreferences", symbol: "gearshape", category: "tools"),
        .init(name: "Music", ru: "Музыка", bundle: "com.apple.Music", symbol: "music.note", category: "media"),
        .init(name: "Photos", ru: "Фото", bundle: "com.apple.Photos", symbol: "photo.on.rectangle", category: "media"),
        .init(name: "Safari", ru: "Safari", bundle: "com.apple.Safari", symbol: "safari", category: "media"),
        .init(name: "Maps", ru: "Карты", bundle: "com.apple.Maps", symbol: "map", category: "media"),
        .init(name: "Weather", ru: "Погода", bundle: "com.apple.weather", symbol: "cloud.sun", category: "media"),
        .init(name: "Mail", ru: "Почта", bundle: "com.apple.mail", symbol: "envelope", category: "contact"),
        .init(name: "Messages", ru: "Сообщения", bundle: "com.apple.iChat", symbol: "bubble.left.and.bubble.right", category: "contact"),
        .init(name: "FaceTime", ru: "FaceTime", bundle: "com.apple.FaceTime", symbol: "video", category: "contact")
    ]

    var installedURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) }
    func open() {
        guard let url = installedURL else { NSSound.beep(); return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }
    static func openNamed(_ name: String) {
        guard let app = all.first(where: { $0.name == name }) else { return }
        app.open()
    }
}

private final class AppleDeskStore: ObservableObject {
    @Published var favorites: [String] {
        didSet { UserDefaults.standard.set(favorites, forKey: "appleDesk.favorites") }
    }
    @Published var recent: [String] {
        didSet { UserDefaults.standard.set(recent, forKey: "appleDesk.recent") }
    }
    init() {
        favorites = UserDefaults.standard.stringArray(forKey: "appleDesk.favorites")
            ?? ["com.apple.Notes", "com.apple.reminders", "com.apple.calculator", "com.apple.clock"]
        recent = UserDefaults.standard.stringArray(forKey: "appleDesk.recent") ?? []
    }
    func toggle(_ app: AppleDeskApp) {
        if favorites.contains(app.id) { favorites.removeAll { $0 == app.id } }
        else { favorites.append(app.id) }
    }
    func open(_ app: AppleDeskApp) {
        guard app.installedURL != nil else { NSSound.beep(); return }
        recent.removeAll { $0 == app.id }
        recent.insert(app.id, at: 0)
        recent = Array(recent.prefix(6))
        app.open()
    }
}

private struct AppleDeskView: View {
    @ObservedObject var store: AppleDeskStore
    let ru: Bool
    @State private var query = ""
    private func tr(_ r: String, _ e: String) -> String { ru ? r : e }
    private var filtered: [AppleDeskApp] {
        AppleDeskApp.all.filter {
            $0.installedURL != nil && (query.isEmpty || ($0.name + " " + $0.ru).localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "square.grid.2x2.fill").font(.title2).foregroundStyle(Color.accentColor)
                Text(tr("Приложения Apple", "Apple Apps")).font(.largeTitle.bold())
            }
            TextField(tr("Поиск приложений…", "Search apps…"), text: $query)
                .textFieldStyle(.roundedBorder)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if query.isEmpty {
                        section(tr("Избранное", "Favorites"), apps: store.favorites.compactMap { id in filtered.first { $0.id == id } })
                        section(tr("Недавние", "Recent"), apps: store.recent.compactMap { id in filtered.first { $0.id == id } })
                    }
                    ForEach(["work", "tools", "media", "contact"], id: \.self) { category in
                        section(title(category), apps: filtered.filter { $0.category == category })
                    }
                    if filtered.isEmpty { Text(tr("Приложения не найдены", "No apps found")).foregroundStyle(.secondary) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(24).frame(minWidth: 560, minHeight: 420)
    }
    private func title(_ category: String) -> String {
        switch category {
        case "work": return tr("Работа", "Work")
        case "tools": return tr("Инструменты", "Tools")
        case "media": return tr("Медиа и путешествия", "Media and travel")
        default: return tr("Связь", "Communication")
        }
    }
    @ViewBuilder private func section(_ title: String, apps: [AppleDeskApp]) -> some View {
        if !apps.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(apps) { app in
                        HStack(spacing: 8) {
                            Button { store.open(app) } label: {
                                Label(ru ? app.ru : app.name, systemImage: app.symbol)
                                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain)
                            Button { store.toggle(app) } label: {
                                Image(systemName: store.favorites.contains(app.id) ? "star.fill" : "star")
                                    .foregroundStyle(store.favorites.contains(app.id) ? Color.yellow : Color.secondary)
                            }.buttonStyle(.plain)
                        }.padding(12)
                            .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }
}

final class QuickDeskController: NSObject {
    private let store = AppleDeskStore()
    private var window: NSWindow?
    private var hotKey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?

    func installShortcut() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let ptr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let userData = userData, let event = event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == 0x4445534B, id.id == 1 else { return OSStatus(eventNotHandledErr) }
            let controller = Unmanaged<QuickDeskController>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { controller.show() }
            return noErr
        }, 1, &spec, ptr, &eventHandler)
        let id = EventHotKeyID(signature: 0x4445534B, id: 1)
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKey)
    }
    deinit {
        if let hotKey = hotKey { UnregisterEventHotKey(hotKey) }
        if let eventHandler = eventHandler { RemoveEventHandler(eventHandler) }
    }
    func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: AppleDeskView(store: store, ru: AppController.shared.lang() == "ru")))
            w.title = "Apple Apps"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.setContentSize(NSSize(width: 720, height: 500))
            w.minSize = NSSize(width: 670, height: 450)
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

