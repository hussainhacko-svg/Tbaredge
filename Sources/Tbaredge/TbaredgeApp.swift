import AppKit

/// AppKit entry point: a menu-bar-only app (LSUIElement) whose panel,
/// indicator and windows are AppKit windows hosting SwiftUI views, so they can
/// sit on real window glass.
@main
enum TbaredgeMain {
    static func main() {
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            let delegate = AppDelegate()
            AppDelegate.shared = delegate
            app.delegate = delegate
            app.setActivationPolicy(.accessory)
            app.run()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Strong reference: `NSApplication.delegate` is weak.
    static var shared: AppDelegate?
    let model = AppModel()
    private var status: StatusController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = StatusController(model: model)
        model.launch()
        let center = NSWorkspace.shared.notificationCenter
        // The cursor must never stay frozen, and MultitouchSupport callbacks
        // often stop after sleep, so stop before sleep and rebuild after wake.
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [model] _ in
            MainActor.assumeIsolated { model.suspend() }
        }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [model] _ in
            MainActor.assumeIsolated { model.resume() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.suspend()
    }
}
