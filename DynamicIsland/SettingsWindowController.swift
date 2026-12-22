import AppKit
import WebKit

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    let webView: WKWebView

    init(controller: AppController) {
        webView = AppController.makeWebView(transparent: true, island: false)
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 740),
                           styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                           backing: .buffered, defer: false)
        win.title = "Dynamic Island"
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.minSize = NSSize(width: 860, height: 640)
        win.isReleasedWhenClosed = false
        // Sidebar vibrancy like System Settings: the web content is transparent over the sidebar column
        let fx = NSVisualEffectView()
        fx.material = .sidebar
        fx.blendingMode = .behindWindow
        fx.state = .followsWindowActiveState
        webView.frame = fx.bounds
        webView.autoresizingMask = [.width, .height]
        fx.addSubview(webView)
        win.contentView = fx
        win.center()
        super.init(window: win)
        win.delegate = self
        controller.register(webView)
        if let url = Bundle.main.url(forResource: "settings", withExtension: "html", subdirectory: "Web") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func windowWillClose(_ notification: Notification) {
        AppController.shared.settingsClosed()
    }
}
