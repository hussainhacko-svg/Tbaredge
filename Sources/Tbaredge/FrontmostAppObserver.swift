import AppKit

/// Reports the app in front, from NSWorkspace's activation notification (one
/// event per app switch: no polling, no permission). Tbaredge itself is
/// skipped, so while its Settings window is open "the app in front" stays the
/// app you were using.
@MainActor
final class FrontmostAppObserver {
    private var token: NSObjectProtocol?

    /// Calls `onChange` now with the current app and again after every switch.
    init(onChange: @escaping @MainActor (FrontApp) -> Void) {
        if let app = Self.frontApp(NSWorkspace.shared.frontmostApplication) { onChange(app) }
        token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let running = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                if let app = Self.frontApp(running) { onChange(app) }
            }
        }
    }

    private static func frontApp(_ app: NSRunningApplication?) -> FrontApp? {
        guard let app, let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier else { return nil }
        return FrontApp(bundleID: id, name: app.localizedName ?? id)
    }
}
