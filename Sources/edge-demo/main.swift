// edge-demo: try Tbaredge from the terminal before the menu-bar app exists.
// Right edge = volume, left edge = brightness, slide up/down with one finger.
// Not yet included: cursor freezing, typing suppression, on-screen indicator.
//
//   edge-demo          run (Ctrl-C to quit)
//   edge-demo --edge 5 edge strip width in percent of trackpad width (2–25, default 4)
//   edge-demo --read   print current volume and brightness, change nothing

import AppKit
import TbaredgeCore

setvbuf(stdout, nil, _IOLBF, 0)

let volume = SystemVolume()
guard let brightness = DisplayBrightness() else {
    print("edge-demo: DisplayServices brightness API not available"); exit(1)
}

func percent(_ v: Double?) -> String { v.map { String(format: "%3.0f%%", $0 * 100) } ?? "n/a" }

var zones = EdgeZones()
if let i = CommandLine.arguments.firstIndex(of: "--edge") {
    let value = CommandLine.arguments.dropFirst(i + 1).first ?? ""
    guard let chosen = EdgeZones(percentString: value) else {
        print("edge-demo: --edge needs a percentage, e.g. --edge 5"); exit(2)
    }
    zones = chosen
}

if CommandLine.arguments.contains("--read") {
    print("volume:     \(percent(volume.readLevel()))")
    print("brightness: \(percent(brightness.readLevel()))")
    exit(0)
}

final class Demo: @unchecked Sendable {
    var engine: GestureEngine
    let sliders: [Edge: LevelSlider]

    init(volume: LevelControl, brightness: LevelControl, zones: EdgeZones) {
        engine = GestureEngine(zones: zones)
        let right = LevelSlider(control: volume)
        let left = LevelSlider(control: brightness)
        for slider in [right, left] { slider.onStep = { _ in Haptics.tick() } }
        sliders = [.right: right, .left: left]
    }

    func handle(_ device: MultitouchDevice, _ touches: UnsafeBufferPointer<MTTouch>) {
        engine.process(touches, widthMM: device.widthMM, heightMM: device.heightMM) { event in
            switch event {
            case .armed:
                break
            case .began(let edge):
                guard let slider = sliders[edge] else { return }
                guard slider.begin() else {
                    print("\(slider.control.name): level can't be read, slide ignored"); return
                }
                print("\(slider.control.name): start at \(percent(slider.level))")
            case .moved(let edge, let delta):
                sliders[edge]?.move(by: delta)
            case .ended(let edge):
                guard let slider = sliders[edge] else { return }
                print("\(slider.control.name): \(percent(slider.level))")
            }
        }
    }
}

let demo = Demo(volume: volume, brightness: brightness, zones: zones)
let bridge: MultitouchBridge
do {
    bridge = try MultitouchBridge()
    try bridge.start { device, touches, _ in demo.handle(device, touches) }
} catch {
    print("edge-demo: \(error)"); exit(1)
}

print("volume \(percent(volume.readLevel())), brightness \(percent(brightness.readLevel()))")
if let pad = bridge.devices.first(where: \.isBuiltIn) ?? bridge.devices.first {
    print(String(format: "Edge strips: %.0f%% of width (%.1f mm) each. Change with --edge <percent>.",
                 zones.percent, Double(zones.widthFraction) * pad.widthMM))
}
print("Slide one finger up/down on the RIGHT edge for volume, LEFT edge for brightness. Ctrl-C to quit.")

signal(SIGINT, SIG_IGN)
let sigint = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sigint.setEventHandler { bridge.stop(); exit(0) }
sigint.resume()
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()
