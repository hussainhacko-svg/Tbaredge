import AppKit
import SwiftUI

@main
struct TbaredgeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Tbaredge", systemImage: "rectangle.split.3x1") {
            MenuView(model: delegate.model)
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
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
