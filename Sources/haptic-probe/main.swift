// haptic-probe: fires trackpad clicks one by one so you can feel which one is a
// light, clean click. Rest a finger on the trackpad while it runs.
//
//   haptic-probe              every actuation ID 1–16 with two argument sets, then AppKit
//   haptic-probe 3 4 6        only these IDs
//   haptic-probe --appkit     only NSHapticFeedbackManager (the app's fallback)
import AppKit
import TbaredgeCore

setvbuf(stdout, nil, _IOLBF, 0)
let args = Array(CommandLine.arguments.dropFirst())
let appKitOnly = args.contains("--appkit")
var ids: [Int32] = args.compactMap { Int32($0) }
if ids.isEmpty { ids = Array(1...16) }

let bridge: MultitouchBridge
do { bridge = try MultitouchBridge() } catch { print("haptic-probe: \(error)"); exit(1) }
guard let pad = bridge.devices.first(where: \.isBuiltIn) ?? bridge.devices.first else { print("no trackpad"); exit(1) }
let actuator = TrackpadActuator(device: pad)
print(actuator.map { "actuator open (Multitouch ID \($0.deviceID))" } ?? "actuator unavailable")
print("Rest one finger on the trackpad. Note the label of each click you feel.\n")

func wait() { Thread.sleep(forTimeInterval: 1.6) }
wait()

if !appKitOnly, let actuator {
    for id in ids {
        for (label, u3) in [("a", Float(0)), ("b", Float(2))] {
            let result = actuator.actuate(id, 0, 0, u3)
            print("\(id)\(label): \(result == 0 ? "sent" : "error \(result)")")
            wait()
        }
    }
}

// NSHapticFeedbackManager needs a running app and a finger on the trackpad.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let patterns: [(String, NSHapticFeedbackManager.FeedbackPattern)] = [("generic", .generic), ("alignment", .alignment), ("levelChange", .levelChange)]
var index = 0
@MainActor func next() {
    guard index < patterns.count else { print("\ndone"); exit(0) }
    let (name, pattern) = patterns[index]
    index += 1
    NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    print("appkit-\(name): sent")
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { next() }
}
DispatchQueue.main.async { next() }
app.run()
