// mt-probe: Phase 0 tool for Tbaredge.
// Prints live trackpad contacts and, for every finished touch, whether it would
// have counted as a left/right edge slide. Use it to tune edge width and the
// palm-size threshold. Ctrl-C prints a session summary.

import Foundation
import TbaredgeCore

// MARK: - Options

struct Options {
    var edgeWidth: Float = EdgeZones.defaultPercent / 100
    var palmSize: Float = 1.2
    var raw = false
    var recordPath: String?
}

func parseOptions() -> Options {
    var opts = Options()
    var args = CommandLine.arguments.dropFirst().makeIterator()
    while let arg = args.next() {
        switch arg {
        case "--edge":
            guard let zones = EdgeZones(percentString: args.next() ?? "") else {
                FileHandle.standardError.write(Data("--edge needs a percentage, e.g. --edge 5\n".utf8)); exit(2)
            }
            opts.edgeWidth = zones.widthFraction
        case "--palm": opts.palmSize = Float(args.next() ?? "") ?? opts.palmSize
        case "--raw": opts.raw = true
        case "--record": opts.recordPath = args.next()
        case "-h", "--help":
            print("""
            usage: mt-probe [--edge 6] [--palm 1.2] [--raw] [--record touches.csv]
              --edge    edge strip width in percent of trackpad width (2–25, default 4)
              --palm    contact size (zTotal) above which a touch counts as a palm
              --raw     print every contact of every frame
              --record  write all contacts to a CSV for replay tests
            """)
            exit(0)
        default:
            FileHandle.standardError.write(Data("unknown option \(arg)\n".utf8)); exit(2)
        }
    }
    return opts
}

// MARK: - Per-touch tracking

struct Track {
    let startTime: Double
    let startX: Float, startY: Float
    var lastX: Float, lastY: Float
    var maxSize: Float = 0
    var maxMajor: Float = 0
    var peakFingers = 1
    var lastPrint: Double = 0
    var activation: String?          // set the moment the touch would start a slide
    var pathMM: Double = 0           // total vertical distance travelled, both ways
}

struct Result {
    let edge: Edge?
    let maxSize: Float
    let wouldTrigger: Bool
}

final class Probe: @unchecked Sendable {
    let opts: Options
    let zones: EdgeZones
    var rule = EdgeSlideRule()
    private var tracks: [Int32: Track] = [:]
    private var results: [Result] = []
    private let lock = NSLock()
    private let csv: UnsafeMutablePointer<FILE>?

    init(opts: Options) {
        self.opts = opts
        zones = EdgeZones(widthFraction: opts.edgeWidth)
        rule.palmSizeThreshold = opts.palmSize
        if let path = opts.recordPath {
            csv = fopen(path, "w")
            if let csv { fputs("timestamp,frame,id,state,x,y,vx,vy,size,angle,major,minor\n", csv) }
        } else { csv = nil }
    }

    func handle(device: MultitouchDevice, touches: UnsafeBufferPointer<MTTouch>, timestamp: Double) {
        lock.lock(); defer { lock.unlock() }
        let fingersDown = touches.reduce(0) { $0 + ($1.isTouching ? 1 : 0) }

        for t in touches {
            let x = t.normalized.position.x, y = t.normalized.position.y
            if let csv {
                fputs(String(format: "%.4f,%d,%d,%d,%.4f,%.4f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f\n",
                             timestamp, t.frame, t.pathIndex, t.state.rawValue, x, y,
                             t.normalized.velocity.x, t.normalized.velocity.y,
                             t.zTotal, t.angle, t.majorAxis, t.minorAxis), csv)
            }
            if opts.raw {
                print(String(format: "  id=%2d state=%d x=%.3f y=%.3f size=%.2f major=%.2f minor=%.2f",
                             t.pathIndex, t.state.rawValue, x, y, t.zTotal, t.majorAxis, t.minorAxis))
            }

            if t.isTouching {
                if var track = tracks[t.pathIndex] {
                    track.pathMM += Double(abs(y - track.lastY)) * device.heightMM
                    track.lastX = x; track.lastY = y
                    track.maxSize = max(track.maxSize, t.zTotal)
                    track.maxMajor = max(track.maxMajor, t.majorAxis)
                    track.peakFingers = max(track.peakFingers, fingersDown)
                    // Live decision, like the real GestureEngine: activate as soon as the
                    // finger has moved far enough vertically, not by start→end displacement.
                    if track.activation == nil, let edge = zones.edge(atX: track.startX),
                       track.peakFingers == 1, !rule.isPalm(size: track.maxSize) {
                        let dx = Double(x - track.startX) * device.widthMM
                        let dy = Double(y - track.startY) * device.heightMM
                        if rule.isVerticalSlide(dxMM: dx, dyMM: dy) {
                            let action = "\(edge == .right ? "volume" : "brightness") \(dy > 0 ? "▲" : "▼")"
                            track.activation = action
                            print(String(format: "  #%d ★ ACTIVATED %@ after %.2fs", t.pathIndex, action, timestamp - track.startTime))
                        }
                    }
                    if !opts.raw, zones.edge(atX: track.startX) != nil, timestamp - track.lastPrint > 0.1 {
                        let dy = Double(y - track.startY) * device.heightMM
                        print(String(format: "  #%d  y=%.3f  dy=%+6.1fmm  size=%.2f", t.pathIndex, y, dy, t.zTotal))
                        track.lastPrint = timestamp
                    }
                    tracks[t.pathIndex] = track
                } else {
                    tracks[t.pathIndex] = Track(startTime: timestamp, startX: x, startY: y, lastX: x, lastY: y,
                                                maxSize: t.zTotal, maxMajor: t.majorAxis,
                                                peakFingers: fingersDown, lastPrint: timestamp)
                    if !opts.raw {
                        let zone = zones.edge(atX: x).map { $0.rawValue.uppercased() } ?? "middle"
                        print(String(format: "#%d BEGIN  zone=%@  at (%.3f, %.3f)  size=%.2f  fingers=%d",
                                     t.pathIndex, zone, x, y, t.zTotal, fingersDown))
                    }
                }
            } else if t.isEnding, let track = tracks.removeValue(forKey: t.pathIndex) {
                finish(id: t.pathIndex, track: track, device: device, timestamp: timestamp)
            }
        }
    }

    private func finish(id: Int32, track: Track, device: MultitouchDevice, timestamp: Double) {
        let dx = Double(track.lastX - track.startX) * device.widthMM
        let dy = Double(track.lastY - track.startY) * device.heightMM
        let edge = zones.edge(atX: track.startX)
        let palm = rule.isPalm(size: track.maxSize)
        let vertical = track.activation != nil || rule.isVerticalSlide(dxMM: dx, dyMM: dy)
        let oneFinger = track.peakFingers == 1

        var verdict: String
        if let action = track.activation {
            verdict = String(format: "→ slide (%@ first), %.0fmm travelled", action, track.pathMM)
        } else {
            var why: [String] = []
            if edge == nil { why.append("not in edge") }
            if !vertical { why.append("not a vertical slide") }
            if palm { why.append("palm-sized") }
            if !oneFinger { why.append("\(track.peakFingers) fingers") }
            verdict = "→ ignored (\(why.joined(separator: ", ")))"
        }
        results.append(Result(edge: edge, maxSize: track.maxSize, wouldTrigger: track.activation != nil))

        print(String(format: "#%d END    dx=%+6.1fmm dy=%+6.1fmm  %.2fs  maxSize=%.2f maxMajor=%.2f  ",
                     id, dx, dy, timestamp - track.startTime, track.maxSize, track.maxMajor) + verdict)
    }

    func summary() {
        lock.lock(); defer { lock.unlock() }
        if let csv { fclose(csv) }
        print("\n── Session summary ──")
        print("touches: \(results.count), edge slides that would trigger: \(results.filter(\.wouldTrigger).count)")
        let sizes = results.map(\.maxSize).sorted()
        if !sizes.isEmpty {
            func pct(_ p: Double) -> Float { sizes[min(sizes.count - 1, Int(Double(sizes.count - 1) * p))] }
            print(String(format: "max contact size  min=%.2f  median=%.2f  p90=%.2f  max=%.2f  (palm threshold %.2f)",
                         sizes.first!, pct(0.5), pct(0.9), sizes.last!, opts.palmSize))
        }
        if let path = opts.recordPath { print("recorded contacts to \(path)") }
    }
}

// MARK: - Main

setvbuf(stdout, nil, _IOLBF, 0)
let opts = parseOptions()

let bridge: MultitouchBridge
do { bridge = try MultitouchBridge() } catch {
    FileHandle.standardError.write(Data("mt-probe: \(error)\n".utf8)); exit(1)
}

print("Multitouch devices:")
for d in bridge.devices {
    print(String(format: "  %@  %.1f × %.1f mm", d.isBuiltIn ? "built-in" : "external", d.widthMM, d.heightMM))
}
print(String(format: "Edge strips: %.0f%% of width each. Palm threshold: size > %.2f",
             opts.edgeWidth * 100, opts.palmSize))
print("Slide one finger up/down along the left or right edge of the trackpad. Ctrl-C to finish.\n")

let probe = Probe(opts: opts)
do {
    try bridge.start { device, touches, timestamp in
        probe.handle(device: device, touches: touches, timestamp: timestamp)
    }
} catch {
    FileHandle.standardError.write(Data("mt-probe: \(error)\n".utf8)); exit(1)
}

signal(SIGINT, SIG_IGN)
let sigint = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sigint.setEventHandler {
    bridge.stop()
    probe.summary()
    exit(0)
}
sigint.resume()
RunLoop.main.run()   // keeps the main queue on the main thread (dispatchMain does not)
