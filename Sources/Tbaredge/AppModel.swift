import AppKit
import Observation
import ServiceManagement
import TbaredgeCore

/// App state and settings. Settings persist in UserDefaults and reach the
/// touch thread as one `EdgeController.Tuning` snapshot.
@MainActor
@Observable
final class AppModel {
    // MARK: Settings

    var enabled: Bool {
        didSet { defaults.set(enabled, forKey: Keys.enabled); updateRunning() }
    }
    var edgePercent: Int {
        didSet { defaults.set(edgePercent, forKey: Keys.edgePercent); pushTuning() }
    }
    var sensitivity: Double {
        didSet { defaults.set(sensitivity, forKey: Keys.sensitivity); pushTuning() }
    }
    var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.haptics); pushTuning() }
    }
    var clickPercent: Int {
        didSet { defaults.set(clickPercent, forKey: Keys.clickPercent); pushTuning() }
    }
    var typingPause: Double {
        didSet { defaults.set(typingPause, forKey: Keys.typingPause); pushTuning() }
    }
    var launchAtLogin: Bool {
        didSet { applyLaunchAtLogin() }
    }

    // MARK: Live state

    private(set) var volumeLevel: Double?
    private(set) var brightnessLevel: Double?
    private(set) var pausedUntil: Date?
    private(set) var problem: String?
    private(set) var trackpadStatus = "–"

    var isPaused: Bool { pausedUntil != nil }
    var isActive: Bool { enabled && !isPaused }
    var brightnessAvailable: Bool { controller.hasBrightness }
    /// Edge width in mm on this trackpad (121.9 mm wide on the 13" MacBook Air).
    var edgeMillimetres: Double { Double(edgePercent) / 100 * trackpadWidthMM }

    var statusLine: String {
        if !enabled { return "Off" }
        if let pausedUntil { return "Paused until \(pausedUntil.formatted(date: .omitted, time: .shortened))" }
        return "Edges active"
    }
    var summaryLine: String {
        "Edge width \(edgePercent)% · Haptics \(hapticsEnabled ? "every \(clickPercent)%" : "off")"
    }

    // MARK: Internals

    /// Called when on/off/paused changes (updates the menu-bar icon).
    @ObservationIgnored var onStateChange: (() -> Void)?
    @ObservationIgnored let controller: EdgeController
    @ObservationIgnored private let hud = HUDController()
    @ObservationIgnored private let defaults = UserDefaults.standard
    /// Separate instances for reading levels on the main thread, so the touch
    /// thread's controls are never shared.
    @ObservationIgnored private let volumeReader = SystemVolume()
    @ObservationIgnored private let brightnessReader = DisplayBrightness()
    @ObservationIgnored private var resumeWork: DispatchWorkItem?
    @ObservationIgnored private var trackpadWidthMM = 121.9

    private enum Keys {
        static let enabled = "enabled", edgePercent = "edgePercent", sensitivity = "sensitivity"
        static let haptics = "hapticsEnabled", clickPercent = "clickPercent", typingPause = "typingPause"
        static let welcomeShown = "welcomeShown"
    }

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [Keys.enabled: true,
                                     Keys.edgePercent: Int(EdgeZones.defaultPercent),
                                     Keys.sensitivity: 1.0,
                                     Keys.haptics: true,
                                     Keys.clickPercent: 10,
                                     Keys.typingPause: 0.5])
        enabled = defaults.bool(forKey: Keys.enabled)
        edgePercent = defaults.integer(forKey: Keys.edgePercent)
        sensitivity = defaults.double(forKey: Keys.sensitivity)
        hapticsEnabled = defaults.bool(forKey: Keys.haptics)
        clickPercent = defaults.integer(forKey: Keys.clickPercent)
        typingPause = defaults.double(forKey: Keys.typingPause)
        launchAtLogin = SMAppService.mainApp.status == .enabled
        controller = EdgeController(volume: SystemVolume(), brightness: DisplayBrightness())
        controller.setTuning(tuning)   // applied before the first touch frame is handled

        // Called on the touch thread, at most once per whole-percent change.
        controller.onLevel = { [weak self] edge, name, level in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.levelChanged(edge: edge, control: name, level: level) }
            }
        }
        controller.onEnd = { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.hud.fadeOut() } }
        }
    }

    func launch() {
        updateRunning()
        if !controller.hasBrightness { problem = "Brightness control unavailable on this macOS version" }
        refreshLevels()
        if !defaults.bool(forKey: Keys.welcomeShown) {
            defaults.set(true, forKey: Keys.welcomeShown)
            WelcomeWindow.show(model: self)
        }
    }

    // MARK: Running state

    /// Starts or stops listening to match `enabled` and pause.
    func updateRunning() {
        defer { onStateChange?() }
        guard isActive else { suspend(); return }
        do {
            try controller.restart()
            if problem?.hasPrefix("Trackpad") == true { problem = nil }
        } catch {
            problem = "Trackpad unavailable: \(error)"
        }
    }

    /// Stops listening (sleep, quit, off, paused). Always releases the cursor.
    func suspend() {
        controller.stop()
        hud.fadeOut()
    }

    /// Resumes after wake if Tbaredge should be running.
    func resume() {
        if let pausedUntil, pausedUntil <= .now { self.pausedUntil = nil }
        updateRunning()
    }

    func togglePause() {
        resumeWork?.cancel()
        if isPaused {
            pausedUntil = nil
        } else {
            pausedUntil = .now.addingTimeInterval(3600)
            // One-shot wake-up to end the pause (not a repeating timer). Wall
            // clock, so time asleep counts and it ends at the time shown.
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    self?.pausedUntil = nil
                    self?.updateRunning()
                }
            }
            resumeWork = work
            DispatchQueue.main.asyncAfter(wallDeadline: .now() + 3600, execute: work)
        }
        updateRunning()
    }

    func openSettings() {
        SettingsWindow.show(model: self)
    }

    // MARK: Levels & status

    func refreshLevels() {
        volumeLevel = volumeReader.readLevel()
        brightnessLevel = brightnessReader?.readLevel()
    }

    func refreshStatus() {
        trackpadStatus = controller.isRunning ? "Listening (\(controller.frameCount) touch frames)" : (isActive ? "Not available" : "Stopped")
        if let width = controller.trackpadWidthMM { trackpadWidthMM = width }
    }

    private func levelChanged(edge: TbaredgeCore.Edge, control: String, level: Double) {
        if control == "brightness" { brightnessLevel = level } else { volumeLevel = level }
        hud.show(edge: edge, control: control, level: level)
    }

    // MARK: Settings side effects

    private var tuning: EdgeController.Tuning {
        var tuning = EdgeController.Tuning()
        tuning.edgePercent = Float(edgePercent)
        tuning.sensitivity = sensitivity
        tuning.hapticsEnabled = hapticsEnabled
        tuning.clickPercent = clickPercent
        tuning.typingPause = typingPause
        return tuning
    }

    private func pushTuning() {
        controller.setTuning(tuning)
    }

    private func applyLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if launchAtLogin, service.status != .enabled { try service.register() }
            if !launchAtLogin, service.status == .enabled { try service.unregister() }
        } catch {
            problem = "Launch at login: \(error.localizedDescription)"
        }
    }
}
