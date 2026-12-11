// Renders Resources/AppIcon.icns: white brackets on a black rounded tile
// (design C, black background), with a thin glass rim and a soft highlight.
//   swift scripts/make-icon.swift
import AppKit

func render(_ size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let k = CGFloat(size) / 1024
    // Flip so the drawing uses top-left coordinates like the design file.
    ctx.translateBy(x: 0, y: CGFloat(size)); ctx.scaleBy(x: 1, y: -1)

    // macOS icon grid: 824 pt body centred on a 1024 canvas.
    let body = CGRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
    let tile = NSBezierPath(roundedRect: body, xRadius: 185 * k, yRadius: 185 * k)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 24 * k
    shadow.shadowOffset = NSSize(width: 0, height: -10 * k)
    shadow.set()
    NSColor.black.setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Black glass: a faint lift at the top, deep black at the bottom.
    NSGradient(starting: NSColor(white: 0.17, alpha: 1), ending: NSColor(white: 0.02, alpha: 1))!
        .draw(in: tile, angle: 90)
    // Glass rim: a thin light edge, plus a soft highlight.
    NSGraphicsContext.saveGraphicsState()
    tile.addClip()
    let rim = NSBezierPath(roundedRect: body.insetBy(dx: 2 * k, dy: 2 * k), xRadius: 183 * k, yRadius: 183 * k)
    rim.lineWidth = 4 * k
    NSColor(white: 1, alpha: 0.16).setStroke()
    rim.stroke()
    // Soft, edge-less highlight from the top-left, fading out by the middle.
    NSGradient(colors: [NSColor(white: 1, alpha: 0.10), NSColor(white: 1, alpha: 0.0)])!
        .draw(fromCenter: NSPoint(x: body.minX + body.width * 0.3, y: body.minY + body.height * 0.05), radius: 0,
              toCenter: NSPoint(x: body.minX + body.width * 0.3, y: body.minY + body.height * 0.05), radius: body.width * 0.75,
              options: [])
    NSGraphicsContext.restoreGraphicsState()

    // Brackets, from the design's 168-unit tile.
    let s = 824 * k / 168
    func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: body.minX + x * s, y: body.minY + y * s) }
    let brackets = NSBezierPath()
    brackets.lineWidth = 11 * s
    brackets.lineCapStyle = .round
    brackets.lineJoinStyle = .round
    brackets.move(to: p(56, 40)); brackets.line(to: p(40, 40)); brackets.line(to: p(40, 128)); brackets.line(to: p(56, 128))
    brackets.move(to: p(112, 40)); brackets.line(to: p(128, 40)); brackets.line(to: p(128, 128)); brackets.line(to: p(112, 128))
    NSColor.white.setStroke()
    brackets.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let out = root.appendingPathComponent("Resources/AppIcon.icns")
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try task.run(); task.waitUntilExit()
print(task.terminationStatus == 0 ? "wrote \(out.path)" : "iconutil failed")
