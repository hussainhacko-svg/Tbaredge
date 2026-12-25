import CoreGraphics
import Foundation
import os
import Synchronization

/// Wires trackpad → GestureEngine → volume/brightness, cursor freezing and
/// haptics. No UI: the app gets level updates through `onLevel` / `onEnd`.
///
/// Threading: `start`/`stop`/`restart` on the main thread. Touch handling runs
/// on the MultitouchSupport thread; `engine`, `assignment`, `activeSlider` and
/// `lastPercent` are only touched there. Settings and the edge assignment cross
/// threads through locks and are applied at the start of the next touch frame.
/// A slide keeps the control it started with until the finger lifts.
public final class EdgeController: @unchecked Sendable {
    /// User settings that affect touch handling.
    public struct Tuning: Sendable, Equatable {
        /// Edge strip width, percent of trackpad width.
        public var edgePercent: Float = EdgeZones.defaultPercent
        /// Level change for one full-height slide (1 = 0→100%).
        public var sensitivity: Double = 1
        public var hapticsEnabled = true
        /// Haptic click spacing in percent (10, 20 or 25).
        public var clickPercent = 10
        /// Seconds after a key press during which new slides are ignored.
        public var typingPause: Double = 0.5
        public init() {}
    }

    /// Called on the touch thread, only when the displayed percentage changes.
    public typealias LevelHandler = @Sendable (_ edge: Edge, _ control: String, _ level: Double) -> Void
    public typealias EndHandler = @Sendable (_ edge: Edge) -> Void

    public var onLevel: LevelHandler?
    public var onEnd: EndHandler?

    private let freezer = CursorFreezer()
    private var bridge: MultitouchBridge?
    private var engine: GestureEngine
    private let sliders: [EdgeAction: LevelSlider]
    private var assignment = EdgeAssignment.standard
    /// The slider of the slide in progress (nil when idle or on an Off edge).
    private var activeSlider: LevelSlider?
    private var lastPercent = -1
    /// Set by start/stop: the next touch frame first forgets the previous session's slide.
    private let pendingReset = Atomic<Bool>(false)
    private let pendingTuning = Mutex<Tuning?>(nil)
    private let pendingAssignment = Mutex<EdgeAssignment?>(nil)
    // Touch thread only, copied from Tuning.
    private var typingPause = 0.5
    private var hapticsEnabled = true
    /// Direct Taptic Engine access; nil → NSHapticFeedbackManager fallback.
    private var actuator: TrackpadActuator?
    /// Clicks fired during the current slide (touch thread only, for the log).
    private var slideClicks = 0
    private let frames = Atomic<Int>(0)

    /// Actuation used for a haptic click: probe label "8b" (ID 8, unknown3 = 2,
    /// the actuate() default), picked by the user; ID 6 felt too weak.
    private static let clickActuationID: Int32 = 8

    /// Event-level log only (start/stop, first frame, slide begin/end, blocked slides);
    /// never per frame. View with: log stream --predicate 'subsystem == "app.tbaredge.Tbaredge"'
    public static let log = Logger(subsystem: "app.tbaredge.Tbaredge", category: "edge")

    public init(volume: LevelControl, brightness: LevelControl?, tuning: Tuning = Tuning()) {
        var sliders: [EdgeAction: LevelSlider] = [.volume: LevelSlider(control: volume)]
        if let brightness { sliders[.brightness] = LevelSlider(control: brightness) }
        self.sliders = sliders
        engine = GestureEngine()
        apply(tuning)
        apply(assignment)
        for slider in sliders.values {
            slider.onStep = { [unowned self] _ in self.click() }
        }
        engine.shouldSuppress = { [unowned self] in
            let since = Self.secondsSinceKeyPress
            guard since < self.typingPause else { return false }
            Self.log.notice("slide blocked: key pressed \(since, format: .fixed(precision: 2)) s ago")
            return true
        }
    }

    /// Seconds since the last key press anywhere (no permission needed).
    public static var secondsSinceKeyPress: Double {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
    }

    /// Touch frames received since launch (diagnostics).
    public var frameCount: Int { frames.load(ordering: .relaxed) }
    public var isRunning: Bool { bridge != nil }
    public var hasBrightness: Bool { sliders[.brightness] != nil }
    /// Width of the trackpad being listened to, in mm (nil when stopped).
    public var trackpadWidthMM: Double? {
        bridge.flatMap { b in (b.devices.first(where: \.isBuiltIn) ?? b.devices.first)?.widthMM }
    }

    public func start() throws {
        guard bridge == nil else { return }
        let bridge = try MultitouchBridge()
        // Also here: a frame still in flight during stop() may have used up its reset.
        pendingReset.store(true, ordering: .releasing)
        try bridge.start { [unowned self] device, touches, _ in
            self.handle(device, touches)
        }
        self.bridge = bridge
        if actuator == nil, let pad = bridge.devices.first(where: \.isBuiltIn) ?? bridge.devices.first {
            actuator = TrackpadActuator(device: pad)
        }
        Self.log.notice("haptics: \(self.actuator != nil ? "trackpad actuator" : "NSHapticFeedbackManager fallback", privacy: .public)")
        Self.log.notice("started: \(bridge.devices.count) device(s), brightness \(self.hasBrightness ? "available" : "unavailable", privacy: .public), last key \(Self.secondsSinceKeyPress, format: .fixed(precision: 1)) s ago")
    }

    /// Stops listening and always gives the cursor back.
    public func stop() {
        if bridge != nil { Self.log.notice("stopped") }
        bridge?.stop()
        bridge = nil
        // No lift-off frame will arrive for a slide in progress.
        pendingReset.store(true, ordering: .releasing)
        freezer.release()
    }

    /// Re-enumerates devices (callbacks often stop after sleep/wake).
    public func restart() throws {
        stop()
        try start()
    }

    /// Queues new settings; they take effect on the next touch frame.
    public func setTuning(_ tuning: Tuning) {
        pendingTuning.withLock { $0 = tuning }
    }

    /// Queues what each edge controls (the app in front's profile). It takes
    /// effect on the next touch frame; a slide in progress keeps its control.
    public func setAssignment(_ assignment: EdgeAssignment) {
        pendingAssignment.withLock { $0 = assignment }
    }

    /// One haptic click (touch thread). The actuator call allocates nothing.
    private func click() {
        guard hapticsEnabled else { return }
        slideClicks += 1
        if let actuator, actuator.actuate(Self.clickActuationID) == 0 { return }
        Haptics.tick()
    }

    /// Touch thread (or init) only.
    private func apply(_ tuning: Tuning) {
        engine.zones = EdgeZones(widthFraction: tuning.edgePercent / 100)
        engine.rangePerFullHeight = tuning.sensitivity
        typingPause = tuning.typingPause
        hapticsEnabled = tuning.hapticsEnabled
        let steps = max(1, 100 / max(tuning.clickPercent, 1))
        for slider in sliders.values { slider.steps = steps }
    }

    /// Touch thread (or init) only. Edges set to Off, or to a control this Mac
    /// lacks, never arm, so they hold no cursor and show no indicator.
    private func apply(_ assignment: EdgeAssignment) {
        self.assignment = assignment
        engine.enabledEdges = Set(Edge.allCases.filter { sliders[assignment[$0]] != nil })
    }

    // MARK: - Touch thread

    private func handle(_ device: MultitouchDevice, _ touches: UnsafeBufferPointer<MTTouch>) {
        if frames.add(1, ordering: .relaxed).oldValue == 0 {
            Self.log.notice("first touch frame received")
        }
        process(touches, widthMM: device.widthMM, heightMM: device.heightMM)
    }

    /// One touch frame (internal so tests can feed synthetic frames).
    func process(_ touches: UnsafeBufferPointer<MTTouch>, widthMM: Double, heightMM: Double) {
        if pendingReset.exchange(false, ordering: .acquiringAndReleasing) {
            engine.reset()
            activeSlider = nil
            freezer.release()
        }
        if let tuning = pendingTuning.withLock({ pending -> Tuning? in
            defer { pending = nil }
            return pending
        }) {
            apply(tuning)
        }
        if let assignment = pendingAssignment.withLock({ pending -> EdgeAssignment? in
            defer { pending = nil }
            return pending
        }) {
            apply(assignment)
        }
        defer { freezer.hold() }
        engine.process(touches, widthMM: widthMM, heightMM: heightMM) { event in
            switch event {
            case .armed:
                freezer.arm()
            case .began(let edge):
                // A candidate on an edge that was just turned off never starts.
                guard let slider = sliders[assignment[edge]] else { return }
                guard slider.begin() else {
                    Self.log.notice("slide ignored: \(slider.control.name, privacy: .public) can't be read")
                    return
                }
                activeSlider = slider
                freezer.freeze()
                lastPercent = -1
                slideClicks = 0
                Self.log.notice("slide began: \(edge.rawValue, privacy: .public) edge, \(slider.control.name, privacy: .public) \(Int(slider.level * 100))%")
                report(edge, slider)
            case .moved(let edge, let delta):
                guard let slider = activeSlider else { return }
                slider.move(by: delta)
                report(edge, slider)
            case .ended(let edge):
                freezer.hold()   // undo the last frame's movement before letting go
                freezer.release()
                guard let slider = activeSlider else { return }
                activeSlider = nil
                Self.log.notice("slide ended: \(edge.rawValue, privacy: .public) edge at \(Int((slider.level * 100).rounded()))%, \(self.slideClicks) haptic clicks")
                onEnd?(edge)
            }
        }
    }

    private func report(_ edge: Edge, _ slider: LevelSlider) {
        let percent = Int((slider.level * 100).rounded())
        guard percent != lastPercent else { return }
        lastPercent = percent
        onLevel?(edge, slider.control.name, slider.level)
    }
}
