/// A system setting with a 0...1 level (volume, brightness, …).
public protocol LevelControl: AnyObject, Sendable {
    var name: String { get }
    func readLevel() -> Double?
    func writeLevel(_ level: Double)
}

/// Applies slide deltas to a LevelControl: reads the real level when a slide
/// begins, skips writes smaller than `minWriteDelta`, and reports every
/// crossing of a 1/`steps` mark (for haptic clicks): with the default 10 steps
/// a click lands exactly on 10%, 20%, … 100%, in either direction.
public final class LevelSlider: @unchecked Sendable {
    public let control: LevelControl
    public var steps = 10
    public var minWriteDelta = 0.004
    /// Called with the new step index whenever a step boundary is crossed.
    public var onStep: ((Int) -> Void)?

    public private(set) var level: Double = 0
    private var lastWritten: Double = 0
    private var lastStep = 0
    /// False when the level could not be read, so moves are ignored.
    private var isReadable = false

    public init(control: LevelControl) { self.control = control }

    /// Reads the current level. Returns false when it can't be read (e.g. an
    /// output without software volume); moves then do nothing, never a guess.
    @discardableResult
    public func begin() -> Bool {
        guard let current = control.readLevel() else { isReadable = false; return false }
        isReadable = true
        level = current
        lastWritten = level
        lastStep = step(of: level)
        return true
    }

    public func move(by delta: Double) {
        guard isReadable else { return }
        level = min(max(level + delta, 0), 1)
        let atLimit = level == 0 || level == 1
        if abs(level - lastWritten) >= minWriteDelta || (atLimit && level != lastWritten) {
            control.writeLevel(level)
            lastWritten = level
        }
        let s = step(of: level)
        if s != lastStep {
            lastStep = s
            onStep?(s)
        }
    }

    /// Index of the last mark at or below `value`; the epsilon keeps 0.3 from
    /// landing just under its own mark due to floating-point error.
    private func step(of value: Double) -> Int { Int((value * Double(steps) + 1e-9).rounded(.down)) }
}
