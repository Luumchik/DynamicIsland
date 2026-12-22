import AppKit
import WebKit

/// Прозрачная панель над вырезом: не берёт фокус, лежит поверх всего, пропускает клики мимо острова.
final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // не даём macOS сдвигать окно вниз из-за строки меню
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class PassthroughWebView: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
    var isBuiltIn: Bool { CGDisplayIsBuiltin(displayID) != 0 }
}

struct NotchMetrics {
    var w: Double
    var h: Double
    var detected: Bool
    var autoW: Double
    var autoH: Double
}

final class IslandController: NSObject {
    static let padX: Double = 56
    static let padY: Double = 56

    unowned let app: AppController
    let panel: IslandPanel
    let webView: WKWebView

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var wasFar = false

    init(app: AppController) {
        self.app = app
        panel = IslandPanel(contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        webView = AppController.makeWebView(transparent: true, island: true)
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = webView
        webView.autoresizingMask = [.width, .height]

        if let url = Bundle.main.url(forResource: "island", withExtension: "html", subdirectory: "Web") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        app.register(webView)
        startMouseTracking()
    }

    deinit {
        if let g = globalMonitor { NSEvent.removeMonitor(g) }
        if let l = localMonitor { NSEvent.removeMonitor(l) }
    }

    // MARK: геометрия

    func pickScreen() -> NSScreen {
        let screens = NSScreen.screens
        let want = app.store.string("display")
        if want != "auto", let s = screens.first(where: { String($0.displayID) == want }) { return s }
        return screens.first(where: { $0.safeAreaInsets.top > 0 })
            ?? screens.first(where: { $0.isBuiltIn })
            ?? NSScreen.main ?? screens[0]
    }

    func notchMetrics(for screen: NSScreen) -> NotchMetrics {
        let inset = Double(screen.safeAreaInsets.top)
        let detected = inset > 0
        let autoH = detected ? max(28, inset - 5) : 32
        let autoW = 186.0
        let st = app.store
        if st.bool("notchAuto") { return NotchMetrics(w: autoW, h: autoH, detected: detected, autoW: autoW, autoH: autoH) }
        return NotchMetrics(w: st.double("notchWidth"), h: st.double("notchHeight"), detected: detected, autoW: autoW, autoH: autoH)
    }

    func islandFrame() -> NSRect {
        let screen = pickScreen()
        let n = notchMetrics(for: screen)
        let st = app.store
        let w = max(st.double("expandedWidth"), n.w + st.double("compactExtra")) + IslandController.padX * 2
        let h = n.h + st.double("expandedHeight") + IslandController.padY
        let width = (w / 2).rounded() * 2
        let height = h.rounded()
        let f = screen.frame
        return NSRect(x: (f.midX - width / 2).rounded(), y: f.maxY - height, width: width, height: height)
    }

    func updateBounds() {
        panel.setFrame(islandFrame(), display: true)
    }

    func show() {
        updateBounds()
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }

    func setIgnoreMouse(_ ignore: Bool) { panel.ignoresMouseEvents = ignore }

    // MARK: мышь (глобальный монитор — окно «прозрачно» для событий, но координаты нужны JS)

    private func startMouseTracking() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.pushMouse()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] e in
            self?.pushMouse()
            return e
        }
    }

    private func pushMouse() {
        guard panel.isVisible else { return }
        let loc = NSEvent.mouseLocation
        let f = panel.frame
        let far = !f.insetBy(dx: -60, dy: -60).contains(loc)
        if far {
            if wasFar { return }
            wasFar = true
        } else {
            wasFar = false
        }
        let x = loc.x - f.minX
        let y = f.maxY - loc.y
        webView.evaluateJavaScript("window.__diMouse&&window.__diMouse(\(x),\(y))", completionHandler: nil)
    }

    // MARK: контекстное меню

    func showContextMenu() {
        let menu = NSMenu()
        let d = NSMenuItem(title: "Apple Apps", action: #selector(AppController.openDeskAction), keyEquivalent: "")
        d.target = app
        menu.addItem(d)
        let s = NSMenuItem(title: app.T("settings"), action: #selector(AppController.openSettingsAction), keyEquivalent: "")
        s.target = app
        menu.addItem(s)
        menu.addItem(.separator())
        let h = NSMenuItem(title: app.T("hideIsland"), action: #selector(AppController.hideIslandAction), keyEquivalent: "")
        h.target = app
        menu.addItem(h)
        let q = NSMenuItem(title: app.T("quit"), action: #selector(AppController.quitAction), keyEquivalent: "")
        q.target = app
        menu.addItem(q)
        let p = webView.convert(panel.mouseLocationOutsideOfEventStream, from: nil)
        menu.popUp(positioning: nil, at: p, in: webView)
    }
}
