import Foundation

/// Which side of the trackpad a contact belongs to.
public enum Edge: String, Sendable, CaseIterable {
    case left, right
}

/// Left/right edge strips of the trackpad, sized as a fraction of its width.
public struct EdgeZones: Sendable, Equatable {
    /// Width of each edge strip as a fraction of the trackpad width (0...0.5).
    public var widthFraction: Float

    /// Default: 4% of the width (≈4.9 mm on a 13" MacBook Air trackpad).
    public static let defaultPercent: Float = 4
    /// Allowed range for the user setting, in percent of the trackpad width.
    public static let percentRange: ClosedRange<Float> = 2...25

    public init(widthFraction: Float = EdgeZones.defaultPercent / 100) {
        self.widthFraction = min(max(widthFraction, 0), 0.5)
    }

    /// Edge width from a user-facing percentage ("5" or "5%"), clamped to `percentRange`.
    public init?(percentString: String) {
        let trimmed = percentString.trimmingCharacters(in: .whitespaces)
        let number = trimmed.hasSuffix("%") ? String(trimmed.dropLast()) : trimmed
        guard let percent = Float(number), percent.isFinite else { return nil }
        let clamped = min(max(percent, Self.percentRange.lowerBound), Self.percentRange.upperBound)
        self.init(widthFraction: clamped / 100)
    }

    public var percent: Float { widthFraction * 100 }

    /// The edge containing normalized x (0 = left, 1 = right), or nil for the middle.
    public func edge(atX x: Float) -> Edge? {
        if x <= widthFraction { return .left }
        if x >= 1 - widthFraction { return .right }
        return nil
    }
}

/// Decides whether a finished (or ongoing) contact counts as a deliberate
/// vertical edge slide. Thresholds are in millimetres so they feel the same
/// on any trackpad size.
public struct EdgeSlideRule: Sendable, Equatable {
    /// Minimum vertical travel before a slide activates.
    public var minVerticalMM: Double = 3
    /// Vertical travel must exceed horizontal travel by this factor.
    public var verticalDominance: Double = 2
    /// Contacts with zTotal above this are treated as palms.
    public var palmSizeThreshold: Float = 1.2

    public init() {}

    public func isVerticalSlide(dxMM: Double, dyMM: Double) -> Bool {
        abs(dyMM) >= minVerticalMM && abs(dyMM) >= abs(dxMM) * verticalDominance
    }

    public func isPalm(size: Float) -> Bool { size > palmSizeThreshold }
}
