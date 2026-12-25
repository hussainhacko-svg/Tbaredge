import AppKit

/// The bracket symbol in the menu bar (template image: macOS tints it for
/// light/dark menu bars). Drawn dimmed while Tbaredge is off or paused, with a
/// dot between the brackets while an update is waiting.
enum MenuBarSymbol {
    static func image(active: Bool, updateWaiting: Bool) -> NSImage {
        let alpha: CGFloat = active ? 1 : 0.4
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
            if updateWaiting {
                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: 6.75, y: 4.75, width: 4.5, height: 4.5)).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = updateWaiting ? "Tbaredge, update available" : "Tbaredge"
        return image
    }
}
