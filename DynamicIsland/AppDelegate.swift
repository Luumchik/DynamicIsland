import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // один экземпляр: если уже запущен — показываем его настройки и выходим
        if let bid = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bid)
                .filter { $0 != NSRunningApplication.current }
            if let other = others.first {
                DistributedNotificationCenter.default().postNotificationName(
                    Notification.Name("com.local.dynamicisland.openSettings"), object: nil, userInfo: nil, deliverImmediately: true)
                other.activate(options: [])
                NSApp.terminate(nil)
                return
            }
        }
        AppController.shared.start()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppController.shared.openSettings()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { AppController.shared.handleURL(url) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppController.shared.store.saveNow()
    }
}
