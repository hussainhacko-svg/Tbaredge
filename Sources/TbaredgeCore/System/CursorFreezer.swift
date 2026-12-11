import CoreGraphics
import Synchronization

/// Keeps the cursor still while an edge slide is active, and nowhere else.
///
/// macOS moves the cursor before any app sees the trackpad input, so detaching
/// the cursor (`CGAssociateMouseAndMouseCursorPosition`) or dropping mouse
/// events in an event tap both let it drift (measured: up to 294 pt and 93 pt).
/// What works (measured: 0 pt) is putting it back on every touch frame:
///
/// - `arm()`: finger landed in an edge strip, remember the cursor position.
/// - `freeze()`: slide activated, put the cursor back (undoing the drift before
///   activation) and start holding.
/// - `hold()`: called for every touch frame while frozen, puts it back again.
/// - `release()`: finger lifted, stop. Safe to call repeatedly from any thread.
///
/// Needs no permission. `arm`, `freeze` and `hold` run on the touch thread.
public final class CursorFreezer: @unchecked Sendable {
    private let frozen = Atomic<Bool>(false)
    /// Touch thread only.
    private var anchor: CGPoint?

    public init() {}

    public var isFrozen: Bool { frozen.load(ordering: .relaxed) }

    public func arm() {
        anchor = CGEvent(source: nil)?.location
    }

    public func freeze() {
        guard anchor != nil, !frozen.exchange(true, ordering: .acquiringAndReleasing) else { return }
        hold()
    }

    /// One CoreGraphics call, no allocation.
    public func hold() {
        guard isFrozen, let anchor else { return }
        CGWarpMouseCursorPosition(anchor)
    }

    public func release() {
        frozen.store(false, ordering: .releasing)
    }
}
