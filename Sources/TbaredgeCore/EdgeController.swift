import CoreGraphics
import Foundation
import os
import Synchronization

/// Wires trackpad → GestureEngine → volume/brightness, cursor freezing and
/// haptics. No UI: the app gets level updates through `onLevel` / `onEnd`.
///
/// Threading: `start`/`stop`/`restart` on the main thread. Touch handling runs
/// on the MultitouchSupport thread; `engine`, `sliders` and `lastPercent` are
/// only touched there. Settings cross threads through `pendingZones` (a lock).
public final class EdgeController: @unchecked Sendable {
    /// Called on the touch thread, only when the displayed percentage changes.
    public typealias LevelHandler = @Sendable (_ edge: Edge, _ control: String, _ level: Double) -> Void
    public typealias EndHandler = @Sendable (_ edge: Edge) -> Void

    public let freezer = CursorFreezer()
    public var onLevel: LevelHandler?
    public var onEnd: EndHandler?

    private var bridge: MultitouchBridge?
    private var engine: GestureEngine
    private let sliders: [Edge: LevelSlider]
    private var lastPercent = -1
    private let pendingZones = Mutex<EdgeZones?>(nil)
    private let frames = Atomic<Int>(0)
    /// Cursor position right after a slide began (touch thread only), to log drift.
    private var slideStartCursor: CGPoint?

    /// Event-level log only (start/stop, first frame, slide begin/end, blocked slides);
    /// never per frame. View with: log stream --predicate 'subsystem == "app.tbaredge.Tbaredge"'
    public static let log = Logger(subsystem: "app.tbaredge.Tbaredge", category: "edge")

    /// Seconds after a key press during which new slides are ignored.
    public static let typingPause: Double = 0.5

    public init(volume: LevelControl, brightness: LevelControl?, zones: EdgeZones) {
        var sliders: [Edge: LevelSlider] = [.right: LevelSlider(control: volume)]
        if let brightness { sliders[.left] = LevelSlider(control: brightness) }
        for slider in sliders.values { slider.onStep = { _ in Haptics.tick() } }
        self.sliders = sliders
        engine = GestureEngine(zones: zones)
        engine.shouldSuppress = {
            let since = Self.secondsSinceKeyPress
            guard since < Self.typingPause else { return false }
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
    public var hasBrightness: Bool { sliders[.left] != nil }

    public func start() throws {
        guard bridge == nil else { return }
        let bridge = try MultitouchBridge()
        try bridge.start { [unowned self] device, touches, _ in
            self.handle(device, touches)
        }
        self.bridge = bridge
        Self.log.notice("started: \(bridge.devices.count) device(s), brightness \(self.hasBrightness ? "available" : "unavailable", privacy: .public), last key \(Self.secondsSinceKeyPress, format: .fixed(precision: 1)) s ago")
    }

    /// Stops listening and always gives the cursor back.
    public func stop() {
        if bridge != nil { Self.log.notice("stopped") }
        bridge?.stop()
        bridge = nil
        freezer.release()
    }

    /// Re-enumerates devices (callbacks often stop after sleep/wake).
    public func restart() throws {
        stop()
        try start()
    }

    public func setZones(_ zones: EdgeZones) {
        pendingZones.withLock { $0 = zones }
    }

    // MARK: - Touch thread

    private func handle(_ device: MultitouchDevice, _ touches: UnsafeBufferPointer<MTTouch>) {
        if frames.add(1, ordering: .relaxed).oldValue == 0 {
            Self.log.notice("first touch frame received")
        }
        if let zones = pendingZones.withLock({ pending -> EdgeZones? in
            defer { pending = nil }
            return pending
        }) {
            engine.zones = zones
        }
        defer { freezer.hold() }
        engine.process(touches, widthMM: device.widthMM, heightMM: device.heightMM) { event in
            switch event {
            case .armed:
                freezer.arm()
            case .began(let edge):
                freezer.freeze()
                slideStartCursor = CGEvent(source: nil)?.location
                guard let slider = sliders[edge] else { return }
                slider.begin()
                lastPercent = -1
                Self.log.notice("slide began: \(edge.rawValue, privacy: .public) edge, \(slider.control.name, privacy: .public) \(Int(slider.level * 100))%")
                report(edge, slider)
            case .moved(let edge, let delta):
                guard let slider = sliders[edge] else { return }
                slider.move(by: delta)
                report(edge, slider)
            case .ended(let edge):
                freezer.hold()   // last frame's movement, before measuring
                var drift = -1.0
                if let start = slideStartCursor, let end = CGEvent(source: nil)?.location {
                    drift = hypot(end.x - start.x, end.y - start.y)
                }
                slideStartCursor = nil
                freezer.release()
                let level = sliders[edge].map { Int(($0.level * 100).rounded()) } ?? -1
                Self.log.notice("slide ended: \(edge.rawValue, privacy: .public) edge at \(level)%, cursor drift \(drift, format: .fixed(precision: 1)) pt")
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
