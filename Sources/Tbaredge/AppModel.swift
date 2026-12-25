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
    /// Always shows what macOS has registered, not just what was asked for.
    var launchAtLogin: Bool {
        get { loginItemEnabled }
        set { setLaunchAtLogin(newValue) }
    }
    /// What the edges do in apps without a rule.
    var defaultAssignment: EdgeAssignment {
        didSet { RuleStore.save(defaultAssignment, defaults); pushAssignment() }
    }
    /// Per-app rules, sorted by app name.
    var appRules: [AppRule] {
        didSet { RuleStore.save(appRules, defaults); pushAssignment() }
    }

    // MARK: Live state

    private(set) var volumeLevel: Double?
    private(set) var brightnessLevel: Double?
    private(set) var pausedUntil: Date?
    private(set) var problem: String?
    /// Why launch at login could not be changed (nil: no problem).
    private(set) var loginProblem: String?
    private var loginItemEnabled: Bool
    private(set) var trackpadStatus = "–"
    /// The app in front (never Tbaredge); nil when unknown or without a bundle ID.
    private(set) var frontApp: FrontApp?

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
        let rules = appRules.count
        let tail = rules == 0 ? "Haptics \(hapticsEnabled ? "every \(clickPercent)%" : "off")"
                              : "\(rules) app rule\(rules == 1 ? "" : "s")"
        return "Edge width \(edgePercent)% · \(tail)"
    }

    /// What the edges do in the app in front right now.
    var currentAssignment: EdgeAssignment {
        frontApp.flatMap { rule(for: $0.bundleID)?.assignment } ?? defaultAssignment
    }

    /// The panel's switch for the app in front. Off saves a rule with both edges
    /// off, remembering any custom rule it replaces; on puts that rule back, or
    /// removes the Off rule so the app follows the default again.
    var isOnInFrontApp: Bool {
        get { !currentAssignment.isOff }
        set {
            guard let app = frontApp, newValue == currentAssignment.isOff else { return }
            let existing = rule(for: app.bundleID)
            if !newValue {
                setRule(EdgeAssignment(left: .off, right: .off), for: app.bundleID, name: app.name)
                if let index = appRules.firstIndex(where: { $0.bundleID == app.bundleID }) {
                    appRules[index].beforeOff = existing?.assignment
                }
            } else if let previous = existing?.beforeOff {
                setRule(previous, for: app.bundleID, name: app.name)
            } else if existing != nil, !defaultAssignment.isOff {
                removeRule(app.bundleID)
            } else {
                let fallback = brightnessAvailable ? EdgeAssignment.standard : EdgeAssignment(left: .off, right: .volume)
                setRule(fallback, for: app.bundleID, name: app.name)
            }
        }
    }

    // MARK: Internals

    /// Called when on/off/paused changes (updates the menu-bar icon).
    @ObservationIgnored var onStateChange: (() -> Void)?
    @ObservationIgnored let controller: EdgeController
    @ObservationIgnored let updater = Updater()
    @ObservationIgnored private let hud = HUDController()
    @ObservationIgnored private let defaults = UserDefaults.standard
    /// Separate instances for reading levels on the main thread, so the touch
    /// thread's controls are never shared.
    @ObservationIgnored private let volumeReader = SystemVolume()
    @ObservationIgnored private let brightnessReader = DisplayBrightness()
    @ObservationIgnored private var resumeWork: DispatchWorkItem?
    @ObservationIgnored private var trackpadWidthMM = 121.9
    @ObservationIgnored private var frontAppObserver: FrontmostAppObserver?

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
        loginItemEnabled = SMAppService.mainApp.status == .enabled
        defaultAssignment = RuleStore.loadDefault(defaults)
        appRules = RuleStore.loadRules(defaults)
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
        frontAppObserver = FrontmostAppObserver { [weak self] app in
            self?.frontApp = app
            self?.pushAssignment()
        }
        pushAssignment()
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
        loginItemEnabled = SMAppService.mainApp.status == .enabled   // may change in System Settings
        if loginItemEnabled { loginProblem = nil }
        trackpadStatus = controller.isRunning ? "Listening (\(controller.frameCount) touch frames)" : (isActive ? "Not available" : "Stopped")
        if let width = controller.trackpadWidthMM { trackpadWidthMM = width }
    }

    private func levelChanged(edge: TbaredgeCore.Edge, control: String, level: Double) {
        if control == "brightness" { brightnessLevel = level } else { volumeLevel = level }
        // A level still queued when listening stopped must not bring the
        // indicator back: no lift-off would follow to hide it.
        guard controller.isRunning else { return }
        hud.show(edge: edge, control: control, level: level)
    }

    // MARK: Per-app rules

    func rule(for bundleID: String) -> AppRule? {
        appRules.first { $0.bundleID == bundleID }
    }

    /// Adds or replaces the rule for an app.
    func setRule(_ assignment: EdgeAssignment, for bundleID: String, name: String) {
        if let index = appRules.firstIndex(where: { $0.bundleID == bundleID }) {
            appRules[index].assignment = assignment
            appRules[index].beforeOff = nil
        } else {
            appRules.append(AppRule(bundleID: bundleID, name: name, assignment: assignment))
            appRules.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    func removeRule(_ bundleID: String) {
        appRules.removeAll { $0.bundleID == bundleID }
    }

    // MARK: Settings side effects

    private func pushAssignment() {
        controller.setAssignment(currentAssignment)
    }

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

    private func setLaunchAtLogin(_ on: Bool) {
        let service = SMAppService.mainApp
        loginItemEnabled = on   // so the switch redraws even if it has to go back
        loginProblem = nil
        do {
            if on, service.status != .enabled { try service.register() }
            if !on, service.status == .enabled { try service.unregister() }
        } catch {
            loginProblem = "Launch at login: \(error.localizedDescription)"
        }
        loginItemEnabled = service.status == .enabled
        if on, service.status == .requiresApproval {
            loginProblem = "Launch at login: allow Tbaredge in System Settings › General › Login Items"
        }
    }
}
