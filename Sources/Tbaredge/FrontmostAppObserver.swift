import AppKit

/// Reports the app in front, from NSWorkspace's activation notification (one
/// event per app switch: no polling, no permission). Tbaredge itself is
/// skipped, so while its Settings window is open "the app in front" stays the
/// app you were using. An app without a bundle ID can't have a rule and is
/// reported as nil, so the default applies.
@MainActor
final class FrontmostAppObserver {
    private var token: NSObjectProtocol?

    /// Calls `onChange` now with the current app and again after every switch.
    init(onChange: @escaping @MainActor (FrontApp?) -> Void) {
        Self.report(NSWorkspace.shared.frontmostApplication, to: onChange)
        token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let running = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { Self.report(running, to: onChange) }
        }
    }

    private static func report(_ app: NSRunningApplication?, to onChange: (FrontApp?) -> Void) {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        onChange(app.bundleIdentifier.map { FrontApp(bundleID: $0, name: app.localizedName ?? $0) })
    }
}
