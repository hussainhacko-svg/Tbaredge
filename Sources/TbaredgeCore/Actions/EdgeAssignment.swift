/// What a trackpad edge controls.
public enum EdgeAction: String, Sendable, CaseIterable, Codable {
    /// Main volume of the current output device.
    case volume
    /// Built-in display brightness.
    case brightness
    /// The edge does nothing: slides there are ignored.
    case off
}

/// What each edge controls, for one app or as the default for all others.
public struct EdgeAssignment: Sendable, Equatable, Codable {
    /// Action of the left edge.
    public var left: EdgeAction
    /// Action of the right edge.
    public var right: EdgeAction

    /// Left = brightness, right = volume.
    public static let standard = EdgeAssignment(left: .brightness, right: .volume)

    /// An assignment with the given action on each edge.
    public init(left: EdgeAction, right: EdgeAction) {
        self.left = left
        self.right = right
    }

    /// The action of one edge.
    public subscript(edge: Edge) -> EdgeAction {
        get { edge == .left ? left : right }
        set { if edge == .left { left = newValue } else { right = newValue } }
    }

    /// True when both edges are off (Tbaredge is off in that app).
    public var isOff: Bool { left == .off && right == .off }
}
