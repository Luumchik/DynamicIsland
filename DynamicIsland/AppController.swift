import AppKit
import WebKit
import ServiceManagement

/// Мост JS → Swift. Один обработчик на все веб-вью (остров и настройки).
final class BridgeHandler: NSObject, WKScriptMessageHandlerWithReply {
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else {
            replyHandler(nil, nil)
            return
        }
        let ctl = AppController.shared
        let fromIsland = (message.webView != nil) && (message.webView === ctl.island?.webView)
        replyHandler(ctl.handle(type: type, payload: body["payload"], fromIsland: fromIsland), nil)
    }
}

final class AppController: NSObject {
    static let shared = AppController()
    static let bridge = BridgeHandler()

    let store = SettingsStore()
    let music = MusicService()
    let system = SystemService()
    let widgets = WidgetSync()
    let pods = AirPodsService()
    let apple = AppleAppsService()
    let desk = QuickDeskController()

    var island: IslandController?
    private var settingsWC: SettingsWindowController?
    private var statusItem: NSStatusItem?
    private let webViews = NSHashTable<WKWebView>.weakObjects()

    private var lastMusicPayload: [String: Any] { music.last }

    // MARK: WebView factory

    static func makeWebView(transparent: Bool, island: Bool) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.userContentController.addScriptMessageHandler(bridge, contentWorld: .page, name: "di")
        let wv: WKWebView = island
            ? PassthroughWebView(frame: .zero, configuration: cfg)
            : WKWebView(frame: .zero, configuration: cfg)
        if transparent {
            wv.setValue(false, forKey: "drawsBackground")
            wv.underPageBackgroundColor = .clear
        }
        if #available(macOS 13.3, *) { wv.isInspectable = true }   // ПКМ → Inspect Element при отладке
        return wv
    }

    func register(_ wv: WKWebView) { webViews.add(wv) }

    func broadcast(_ channel: String, _ payload: Any) {
        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        let js = "window.__diEmit&&window.__diEmit('\(channel)',\(json))"
        for wv in webViews.allObjects { wv.evaluateJavaScript(js, completionHandler: nil) }
    }

    // MARK: старт

    func start() {
        store.load()
        NSApp.setActivationPolicy(store.bool("showInDock") ? .regular : .accessory)
        buildMainMenu()
        buildStatusItem()
        desk.installShortcut()

        island = IslandController(app: self)
        if store.bool("islandEnabled") { island?.show() } else { island?.updateBounds() }

        widgets.enabled = store.bool("widgetsSync")
        widgets.updateAccent(store.string("accent"))

        apple.onUpdate = { [weak self] payload in
            self?.broadcast("apple", payload)
            self?.widgets.updateApple(payload)
        }
        pods.onUpdate = { [weak self] payload in self?.broadcast("pods", payload) }

        music.onUpdate = { [weak self] payload, info in
            guard let self = self else { return }
            self.broadcast("music", payload)
            self.widgets.updateMusic(info)
        }
        system.onUpdate = { [weak self] info in
            guard let self = self else { return }
            self.broadcast("system", info.payload)
            self.widgets.updateSystem(info)
        }
        restartPolling()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            self?.island?.updateBounds()
            self?.pushState()
        }

        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.local.dynamicisland.openSettings"),
                                                            object: nil, queue: .main) { [weak self] _ in
            self?.openSettings()
        }

        if store.isFirstRun || !launchedAtLogin() { openSettings() }
    }

    private func launchedAtLogin() -> Bool {
        guard let e = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return e.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    // MARK: состояние для JS

    func lang() -> String {
        let l = store.string("language")
        if l != "auto" { return l }
        return (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("ru") ? "ru" : "en"
    }

    func envDict() -> [String: Any] {
        var notch: [String: Any] = ["w": 186, "h": 32, "detected": false, "autoW": 186, "autoH": 32]
        if let isl = island {
            let n = isl.notchMetrics(for: isl.pickScreen())
            notch = ["w": n.w, "h": n.h, "detected": n.detected, "autoW": n.autoW, "autoH": n.autoH]
        }
        let displays: [[String: Any]] = NSScreen.screens.enumerated().map { (i, s) in
            let label = (s.isBuiltIn ? "Built-in" : "Display \(i + 1)") + " (\(Int(s.frame.width))×\(Int(s.frame.height)))"
            return ["id": String(s.displayID), "label": label, "internal": s.isBuiltIn]
        }
        return [
            "platform": "darwin",
            "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.0.0",
            "lang": lang(),
            "notch": notch,
            "displays": displays,
        ]
    }

    func stateDict() -> [String: Any] {
        ["settings": store.values, "env": envDict(), "music": music.last, "system": system.info.payload, "pods": pods.last, "apple": apple.last]
    }

    func pushState() {
        broadcast("state", ["settings": store.values, "env": envDict()])
    }

    // MARK: сообщения от JS

    func handle(type: String, payload: Any?, fromIsland: Bool) -> Any? {
        switch type {
        case "state:get":
            return stateDict()
        case "settings:set":
            if let patch = payload as? [String: Any] { applyPatch(patch) }
        case "settings:reset":
            var p = SettingsStore.defaults
            p["launchAtLogin"] = store.bool("launchAtLogin")
            applyPatch(p)
        case "island:ignore-mouse":
            if fromIsland, let v = (payload as? NSNumber)?.boolValue { island?.setIgnoreMouse(v) }
        case "island:context-menu":
            island?.showContextMenu()
        case "desk:open":
            desk.show()
        case "app:open-settings":
            openSettings()
        case "music:cmd":
            if let d = payload as? [String: Any], let cmd = d["cmd"] as? String { music.command(cmd, value: d["value"]) }
        case "app:open":
            if let n = payload as? String { openApp(n) }
        case "sound:play":
            playSound(payload as? String ?? "glass")
        case "timer:state":
            if let d = payload as? [String: Any] {
                widgets.updateTimer(running: (d["running"] as? NSNumber)?.boolValue ?? false,
                                    remaining: (d["remaining"] as? NSNumber)?.intValue ?? 0,
                                    total: (d["total"] as? NSNumber)?.intValue ?? 0,
                                    label: d["label"] as? String ?? "")
            }
        default:
            break
        }
        return nil
    }

    /// Открыть приложение из каталога Apple.
    func openApp(_ name: String) {
        AppleDeskApp.openNamed(name)
    }

    func playSound(_ name: String) {
        let map = ["glass": "Glass", "ping": "Ping", "hero": "Hero", "submarine": "Submarine"]
        let file = map[name] ?? "Glass"
        NSSound(contentsOfFile: "/System/Library/Sounds/\(file).aiff", byReference: true)?.play()
    }

    // MARK: настройки

    func applyPatch(_ patch: [String: Any]) {
        let (prev, next) = store.apply(patch)
        applySideEffects(prev, next)
        pushState()
    }

    private func applySideEffects(_ prev: [String: Any], _ next: [String: Any]) {
        let changed = SettingsStore.changed
        if changed(prev, next, ["launchAtLogin"]) {
            do {
                if store.bool("launchAtLogin") { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch { NSLog("DynamicIsland: launch at login failed: \(error.localizedDescription)") }
        }
        if changed(prev, next, ["showInDock"]) {
            NSApp.setActivationPolicy(store.bool("showInDock") ? .regular : .accessory)
        }
        if changed(prev, next, ["expandedWidth", "expandedHeight", "compactExtra", "notchAuto", "notchWidth", "notchHeight", "display"]) {
            island?.updateBounds()
        }
        if changed(prev, next, ["islandEnabled"]) {
            if store.bool("islandEnabled") { island?.show() } else { island?.hide() }
            buildStatusItem()
        }
        if changed(prev, next, ["musicSource", "widgetEnabled", "islandEnabled", "systemCpu", "systemBattery", "widgetsSync"]) {
            restartPolling()
        }
        if changed(prev, next, ["systemPollSeconds", "podsEnabled", "podsPollSeconds", "appleRefreshSeconds", "calendarDays"]) { restartPollingSoon() }
        if changed(prev, next, ["widgetsSync"]) { widgets.enabled = store.bool("widgetsSync") }
        if changed(prev, next, ["accent"]) { widgets.updateAccent(store.string("accent")) }
        if changed(prev, next, ["language"]) { buildMainMenu(); buildStatusItem() }
    }

    private var restartWork: DispatchWorkItem?

    /// Для слайдеров: не перезапускать опросы на каждый шаг.
    func restartPollingSoon() {
        restartWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.restartPolling() }
        restartWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }

    func restartPolling() {
        music.stop()
        system.stop()
        pods.stop()
        apple.stop()
        guard store.bool("islandEnabled") else { return }
        let src = "music"
        let sync = store.bool("widgetsSync")
        if (store.widgetEnabled("music") || sync) && src != "demo" {
            music.start(source: src)
        } else {
            music.last = ["status": "none"]
            broadcast("music", music.last)
            widgets.updateMusic(nil)
        }
        system.cpuInterval = store.double("systemPollSeconds")
        if store.widgetEnabled("system") || sync { system.start() }
        apple.start(notes: store.widgetEnabled("notes"), calendar: store.widgetEnabled("calendar"),
                    reminders: store.widgetEnabled("reminders"),
                    interval: store.double("appleRefreshSeconds"), days: Int(store.double("calendarDays")))
        if store.bool("podsEnabled") { pods.start(interval: store.double("podsPollSeconds")) } else { pods.stop() }
    }

    // MARK: окна

    @objc func openDeskAction() { desk.show() }

    @objc func openSettingsAction() { openSettings() }

    func openSettings() {
        if settingsWC == nil { settingsWC = SettingsWindowController(controller: self) }
        settingsWC?.showWindow(nil)
        settingsWC?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func settingsClosed() {
        DispatchQueue.main.async { [weak self] in self?.settingsWC = nil }
    }

    @objc func hideIslandAction() { applyPatch(["islandEnabled": false]) }
    @objc func toggleIslandAction() { applyPatch(["islandEnabled": !store.bool("islandEnabled")]) }
    @objc func quitAction() { NSApp.terminate(nil) }

    // MARK: URL-схема dynamicisland:// (нажатия в виджетах)

    func handleURL(_ url: URL) {
        guard url.scheme == "dynamicisland" else { return }
        switch url.host ?? "" {
        case "playpause": music.command("playpause", value: nil)
        case "next": music.command("next", value: nil)
        case "prev": music.command("prev", value: nil)
        case "settings": openSettings()
        case "open":
            if let n = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "app" })?.value { openApp(n) }
        default: break
        }
    }

    // MARK: меню

    private static let menuText: [String: [String: String]] = [
        "ru": ["settings": "Настройки…", "showIsland": "Показывать остров", "hideIsland": "Скрыть остров", "quit": "Выйти из Dynamic Island",
               "edit": "Правка", "window": "Окно", "undo": "Отменить", "redo": "Повторить", "cut": "Вырезать", "copy": "Копировать",
               "paste": "Вставить", "selectAll": "Выбрать всё", "minimize": "Свернуть", "close": "Закрыть", "hide": "Скрыть Dynamic Island"],
        "en": ["settings": "Settings…", "showIsland": "Show island", "hideIsland": "Hide island", "quit": "Quit Dynamic Island",
               "edit": "Edit", "window": "Window", "undo": "Undo", "redo": "Redo", "cut": "Cut", "copy": "Copy",
               "paste": "Paste", "selectAll": "Select All", "minimize": "Minimize", "close": "Close", "hide": "Hide Dynamic Island"],
    ]

    func T(_ key: String) -> String { AppController.menuText[lang()]?[key] ?? key }

    func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu(title: "Dynamic Island")
        let settingsItem = appMenu.addItem(withTitle: T("settings"), action: #selector(openSettingsAction), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: T("hide"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        let quitItem = appMenu.addItem(withTitle: T("quit"), action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: T("edit"))
        edit.addItem(withTitle: T("undo"), action: #selector(UndoManager.undo), keyEquivalent: "z")
        edit.addItem(withTitle: T("redo"), action: #selector(UndoManager.redo), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: T("cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: T("copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: T("paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: T("selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit

        let winItem = NSMenuItem()
        main.addItem(winItem)
        let win = NSMenu(title: T("window"))
        win.addItem(withTitle: T("minimize"), action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
        win.addItem(withTitle: T("close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = win

        NSApp.mainMenu = main
        NSApp.windowsMenu = win
    }

    func buildStatusItem() {
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let img = Bundle.main.image(forResource: NSImage.Name("trayTemplate")) {
                img.isTemplate = true
                img.size = NSSize(width: 18, height: 18)
                statusItem?.button?.image = img
            } else {
                statusItem?.button?.title = "◖◗"
            }
            statusItem?.button?.toolTip = "Dynamic Island"
        }
        let menu = NSMenu()
        let d = menu.addItem(withTitle: "Apple Apps  ⌃⌥Space", action: #selector(openDeskAction), keyEquivalent: "")
        d.target = self
        let s = menu.addItem(withTitle: T("settings"), action: #selector(openSettingsAction), keyEquivalent: "")
        s.target = self
        let show = menu.addItem(withTitle: T("showIsland"), action: #selector(toggleIslandAction), keyEquivalent: "")
        show.target = self
        show.state = store.bool("islandEnabled") ? .on : .off
        menu.addItem(.separator())
        let q = menu.addItem(withTitle: T("quit"), action: #selector(quitAction), keyEquivalent: "")
        q.target = self
        statusItem?.menu = menu
    }
}
