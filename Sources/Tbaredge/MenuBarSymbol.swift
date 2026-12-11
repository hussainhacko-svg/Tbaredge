import AppKit

/// The bracket symbol in the menu bar (template image: macOS tints it for
/// light/dark menu bars). Drawn dimmed while Tbaredge is off or paused.
enum MenuBarSymbol {
    static let active = make(alpha: 1)
    static let inactive = make(alpha: 0.4)

    private static func make(alpha: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 14), flipped: true) { _ in
            let path = NSBezierPath()
            path.lineWidth = 1.6
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.move(to: NSPoint(x: 5, y: 1.5)); path.line(to: NSPoint(x: 2, y: 1.5))
            path.line(to: NSPoint(x: 2, y: 12.5)); path.line(to: NSPoint(x: 5, y: 12.5))
            path.move(to: NSPoint(x: 13, y: 1.5)); path.line(to: NSPoint(x: 16, y: 1.5))
            path.line(to: NSPoint(x: 16, y: 12.5)); path.line(to: NSPoint(x: 13, y: 12.5))
            NSColor.black.withAlphaComponent(alpha).setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Tbaredge"
        return image
    }
}
