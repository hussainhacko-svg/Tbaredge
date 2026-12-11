import AppKit

/// Wraps `content` in real window glass: `NSGlassEffectView` (Liquid Glass) on
/// macOS 26+, a behind-window `NSVisualEffectView` before that. Both refract or
/// blur what is behind the window and follow the system's light/dark mode.
@MainActor
func makeGlassView(content: NSView, cornerRadius: CGFloat) -> NSView {
    if #available(macOS 26, *) {
        let glass = NSGlassEffectView()
        glass.style = .regular
        glass.cornerRadius = cornerRadius
        glass.contentView = content
        return glass
    }
    let effect = NSVisualEffectView()
    effect.material = .hudWindow
    effect.blendingMode = .behindWindow
    effect.state = .active
    effect.wantsLayer = true
    effect.layer?.cornerRadius = cornerRadius
    effect.layer?.masksToBounds = true
    content.frame = effect.bounds
    content.autoresizingMask = [.width, .height]
    effect.addSubview(content)
    return effect
}

/// Borderless, transparent panel that can take key status (for its controls)
/// without activating the app.
final class GlassPanel: NSPanel {
    var onCancel: (() -> Void)?

    init(size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        // No window shadow: on a transparent window it is traced from a stale
        // outline and shows as a dark frame. Liquid Glass draws its own edge and depth.
        hasShadow = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}
