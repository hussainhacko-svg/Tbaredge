import AppKit
import IOKit.hid
import Observation
import ServiceManagement
import TbaredgeCore

/// App state and settings. Settings persist in UserDefaults.
@MainActor
@Observable
final class AppModel {
    static let edgeChoices = [2, 3, 4, 5, 6, 8, 10]

    var enabled: Bool {
        didSet { defaults.set(enabled, forKey: Keys.enabled); enabled ? resume() : suspend() }
    }
    var edgePercent: Int {
        didSet {
            defaults.set(edgePercent, forKey: Keys.edgePercent)
            controller.setZones(EdgeZones(widthFraction: Float(edgePercent) / 100))
        }
    }
    var launchAtLogin: Bool {
        didSet { applyLaunchAtLogin() }
    }
    private(set) var problem: String?

    @ObservationIgnored let controller: EdgeController
    @ObservationIgnored private let hud = HUDController()
    @ObservationIgnored private let defaults = UserDefaults.standard

    private enum Keys {
        static let enabled = "enabled"
        static let edgePercent = "edgePercent"
    }

    init() {
        defaults.register(defaults: [Keys.enabled: true,
                                     Keys.edgePercent: Int(EdgeZones.defaultPercent)])
        let savedEdge = defaults.integer(forKey: Keys.edgePercent)
        enabled = defaults.bool(forKey: Keys.enabled)
        edgePercent = savedEdge
        launchAtLogin = SMAppService.mainApp.status == .enabled

        controller = EdgeController(volume: SystemVolume(), brightness: DisplayBrightness(),
                                    zones: EdgeZones(widthFraction: Float(savedEdge) / 100))
        let hud = self.hud
        // Called on the touch thread, at most once per whole-percent change.
        controller.onLevel = { edge, name, level in
            DispatchQueue.main.async { MainActor.assumeIsolated { hud.show(control: name, level: level) } }
        }
        controller.onEnd = { _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { hud.fadeOut() } }
        }
    }

    func launch() {
        defaults.removeObject(forKey: "freezeMethod")   // setting removed in 0.1.0
        if enabled { resume() }
        if !controller.hasBrightness { problem = "Brightness control unavailable on this macOS version" }
    }

    func resume() {
        guard enabled else { return }
        do {
            try controller.restart()
            if problem?.hasPrefix("Trackpad") == true { problem = nil }
        } catch {
            problem = "Trackpad unavailable: \(error)"
        }
    }

    func suspend() {
        controller.stop()
        hud.fadeOut()
    }

    // MARK: - Settings side effects

    private func applyLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if launchAtLogin, service.status != .enabled { try service.register() }
            if !launchAtLogin, service.status == .enabled { try service.unregister() }
        } catch {
            problem = "Launch at login: \(error.localizedDescription)"
        }
    }

    // MARK: - Status

    func showStatus() {
        let since = EdgeController.secondsSinceKeyPress
        let lines = [
            "Trackpad: \(controller.isRunning ? "listening" : "stopped"), \(controller.frameCount) touch frames received",
            "Brightness control: \(controller.hasBrightness ? "available" : "unavailable")",
            "Input Monitoring: \(Self.inputMonitoringStatus)",
            "Last key press: \(since > 1e6 ? "unknown" : String(format: "%.1f s ago", since))",
        ]
        let alert = NSAlert()
        alert.messageText = "Tbaredge status"
        alert.informativeText = lines.joined(separator: "\n")
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Open Privacy Settings…")
        NSApp.activate()
        // Tbaredge needs no permission today; if touch frames never arrive on
        // some macOS version, Input Monitoring is the likely cause.
        let pane = "Privacy_ListenEvent"
        if alert.runModal() == .alertSecondButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    private static var inputMonitoringStatus: String {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
        case kIOHIDAccessTypeGranted: "granted"
        case kIOHIDAccessTypeDenied: "denied"
        default: "not asked"
        }
    }
}
