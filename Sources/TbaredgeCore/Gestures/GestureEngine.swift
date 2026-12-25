/// What the engine reports to the action layer.
public enum EdgeEvent: Equatable, Sendable {
    /// A new finger landed in an edge strip; a slide may follow (used to remember the cursor position).
    case armed(Edge)
    case began(Edge)
    /// Level change as a fraction of the full range; positive = finger moved up.
    case moved(Edge, delta: Double)
    case ended(Edge)
}

/// Turns raw trackpad frames into edge-slide events.
///
/// States: idle → candidate (one new finger landed inside an edge strip)
/// → active (it moved far enough, mostly vertically) → ended (finger lifted).
/// A touch that did not *start* in an edge strip can never activate, so
/// fingers dragged in from the middle and leftover fingers after a multi-finger
/// gesture are ignored. Allocation-free per frame after warm-up.
public struct GestureEngine: Sendable {
    public var zones: EdgeZones
    public var rule: EdgeSlideRule
    /// Level change for a slide over the full trackpad height (1 = 0→100%).
    public var rangePerFullHeight: Double = 1
    /// Abandon a candidate that moves this far sideways first.
    public var maxHorizontalMM: Double = 6
    /// Set when the frontmost app's profile disables Tbaredge.
    public var isSuppressed = false
    /// Edges that may start a slide; a finger landing on any other edge is ignored.
    public var enabledEdges: Set<Edge> = Set(Edge.allCases)
    /// Asked only when a new finger lands in an edge strip (e.g. "was a key pressed in the last 0.5 s?").
    public var shouldSuppress: (@Sendable () -> Bool)?

    private enum State: Sendable {
        case idle
        case candidate(id: Int32, edge: Edge, startX: Float, startY: Float)
        case active(id: Int32, edge: Edge, lastY: Float)
    }
    private var state: State = .idle
    private var previousTouching: [Int32] = []

    public init(zones: EdgeZones = EdgeZones(), rule: EdgeSlideRule = EdgeSlideRule()) {
        self.zones = zones
        self.rule = rule
        previousTouching.reserveCapacity(16)
    }

    public var isActive: Bool {
        if case .active = state { return true }
        return false
    }

    /// Forgets any touch or slide in progress without reporting an end.
    public mutating func reset() {
        state = .idle
        previousTouching.removeAll(keepingCapacity: true)
    }

    public mutating func process(_ touches: UnsafeBufferPointer<MTTouch>,
                                 widthMM: Double, heightMM: Double,
                                 emit: (EdgeEvent) -> Void) {
        defer {
            previousTouching.removeAll(keepingCapacity: true)
            for t in touches where t.isTouching { previousTouching.append(t.pathIndex) }
        }
        let fingers = touches.reduce(0) { $0 + ($1.isTouching ? 1 : 0) }

        switch state {
        case .idle:
            guard fingers == 1, !isSuppressed,
                  let t = touches.first(where: { $0.isTouching }),
                  !previousTouching.contains(t.pathIndex),
                  !rule.isPalm(size: t.zTotal),
                  let edge = zones.edge(atX: t.normalized.position.x),
                  enabledEdges.contains(edge),
                  !(shouldSuppress?() ?? false) else { return }
            state = .candidate(id: t.pathIndex, edge: edge,
                               startX: t.normalized.position.x, startY: t.normalized.position.y)
            emit(.armed(edge))

        case let .candidate(id, edge, startX, startY):
            guard let t = touches.first(where: { $0.pathIndex == id && $0.isTouching }),
                  fingers == 1, !isSuppressed, !rule.isPalm(size: t.zTotal) else {
                state = .idle; return
            }
            let x = t.normalized.position.x, y = t.normalized.position.y
            let dx = Double(x - startX) * widthMM
            let dy = Double(y - startY) * heightMM
            if rule.isVerticalSlide(dxMM: dx, dyMM: dy) {
                state = .active(id: id, edge: edge, lastY: y)
                emit(.began(edge))
                emit(.moved(edge, delta: Double(y - startY) * rangePerFullHeight))
            } else if abs(dx) > maxHorizontalMM {
                state = .idle
            }

        case let .active(id, edge, lastY):
            // Extra fingers (e.g. a resting thumb) don't interrupt an active slide.
            guard let t = touches.first(where: { $0.pathIndex == id && $0.isTouching }) else {
                state = .idle
                emit(.ended(edge))
                return
            }
            let y = t.normalized.position.y
            if y != lastY {
                emit(.moved(edge, delta: Double(y - lastY) * rangePerFullHeight))
                state = .active(id: id, edge: edge, lastY: y)
            }
        }
    }
}
