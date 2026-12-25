import Synchronization
import Testing
@testable import TbaredgeCore

// Per-app edge assignment: the engine's enabled edges and the controller's
// edge → control routing. Frames are synthetic, as in GestureEngineTests.

private let widthMM = 121.9, heightMM = 74.1

private func frame(_ x: Float, _ y: Float) -> [MTTouch] {
    var t = MTTouch()
    t.pathIndex = 1
    t.state = MTTouchStateTouching
    t.normalized.position = MTPoint(x: x, y: y)
    t.zTotal = 0.5
    return [t]
}

/// A slide on one edge from 20% to 60% of the height, then lift-off.
private func slide(on edge: Edge) -> [[MTTouch]] {
    let x: Float = edge == .right ? 0.98 : 0.02
    return [0.2, 0.25, 0.4, 0.6].map { frame(x, Float($0)) } + [[]]
}

private func feed(_ controller: EdgeController, _ frames: [[MTTouch]]) {
    for f in frames {
        f.withUnsafeBufferPointer { controller.process($0, widthMM: widthMM, heightMM: heightMM) }
    }
}

private func makeController() -> (EdgeController, volume: FakeLevel, brightness: FakeLevel) {
    let volume = FakeLevel(0.5, name: "volume"), brightness = FakeLevel(0.5, name: "brightness")
    var tuning = EdgeController.Tuning()
    tuning.hapticsEnabled = false
    tuning.typingPause = 0
    return (EdgeController(volume: volume, brightness: brightness, tuning: tuning), volume, brightness)
}

@Test func disabledEdgeNeverArms() {
    var engine = GestureEngine()
    engine.enabledEdges = [.left]
    var events: [EdgeEvent] = []
    for f in slide(on: .right) {
        f.withUnsafeBufferPointer { engine.process($0, widthMM: widthMM, heightMM: heightMM) { events.append($0) } }
    }
    #expect(events.isEmpty)
}

@Test func standardAssignmentDrivesVolumeOnTheRight() {
    let (controller, volume, brightness) = makeController()
    feed(controller, slide(on: .right))
    #expect(abs(volume.value - 0.9) < 1e-6)   // 0.5 + (0.6 − 0.2)
    #expect(brightness.writes == 0)
}

@Test func swappedEdgesDriveTheOtherControl() {
    let (controller, volume, brightness) = makeController()
    controller.setAssignment(EdgeAssignment(left: .volume, right: .brightness))
    feed(controller, slide(on: .right))
    #expect(abs(brightness.value - 0.9) < 1e-6)
    #expect(volume.writes == 0)
}

@Test func offEdgeChangesNothing() {
    let (controller, volume, brightness) = makeController()
    controller.setAssignment(EdgeAssignment(left: .brightness, right: .off))
    feed(controller, slide(on: .right))
    #expect(volume.writes == 0 && brightness.writes == 0)
    feed(controller, slide(on: .left))           // the other edge still works
    #expect(brightness.writes > 0)
}

@Test func bothOffGivesNoLevels() {
    let (controller, volume, brightness) = makeController()
    let reports = Atomic<Int>(0)
    controller.onLevel = { _, _, _ in reports.add(1, ordering: .relaxed) }
    controller.setAssignment(EdgeAssignment(left: .off, right: .off))
    feed(controller, slide(on: .left) + slide(on: .right))
    #expect(reports.load(ordering: .relaxed) == 0 && volume.writes == 0 && brightness.writes == 0)
}

@Test func assignmentChangeDuringSlideWaitsForLiftOff() {
    let (controller, volume, _) = makeController()
    let frames = slide(on: .right)
    feed(controller, Array(frames.prefix(3)))    // slide is active on volume
    controller.setAssignment(EdgeAssignment(left: .brightness, right: .off))
    feed(controller, Array(frames.dropFirst(3))) // finishes on volume
    #expect(abs(volume.value - 0.9) < 1e-6)
    let writes = volume.writes
    feed(controller, slide(on: .right))          // next slide: right edge is off
    #expect(volume.writes == writes)
}

@Test func swappedAssignmentDuringSlideKeepsControlUntilLiftOff() {
    let (controller, volume, brightness) = makeController()
    let controls = Mutex<[String]>([])
    controller.onLevel = { _, control, _ in controls.withLock { $0.append(control) } }
    let frames = slide(on: .right)
    feed(controller, Array(frames.prefix(3)))    // active on volume
    controller.setAssignment(EdgeAssignment(left: .volume, right: .brightness))
    feed(controller, Array(frames.dropFirst(3))) // finishes on volume
    #expect(abs(volume.value - 0.9) < 1e-6)
    #expect(brightness.writes == 0)
    #expect(controls.withLock { $0 }.allSatisfy { $0 == "volume" })
    feed(controller, slide(on: .right))          // next slide drives brightness
    #expect(abs(brightness.value - 0.9) < 1e-6)
    #expect(controls.withLock { $0.last } == "brightness")
}

@Test func candidateOnEdgeTurnedOffNeverStarts() {
    let (controller, volume, brightness) = makeController()
    let reports = Atomic<Int>(0)
    let ends = Atomic<Int>(0)
    controller.onLevel = { _, _, _ in reports.add(1, ordering: .relaxed) }
    controller.onEnd = { _ in ends.add(1, ordering: .relaxed) }
    let frames = slide(on: .right)
    feed(controller, Array(frames.prefix(1)))    // finger landed (armed, not yet active)
    controller.setAssignment(EdgeAssignment(left: .brightness, right: .off))
    feed(controller, Array(frames.dropFirst(1))) // moves past activation threshold, then lifts
    #expect(volume.writes == 0 && brightness.writes == 0)
    #expect(reports.load(ordering: .relaxed) == 0 && ends.load(ordering: .relaxed) == 0)
}

@Test func stopDuringSlideForgetsIt() {
    let (controller, volume, _) = makeController()
    feed(controller, Array(slide(on: .right).prefix(3)))   // active on volume
    let value = volume.value, writes = volume.writes
    controller.stop()                                      // sleep, pause or off: no lift-off frame arrives
    feed(controller, [frame(0.5, 0.9), frame(0.5, 0.2), []])   // new touch mid-trackpad reusing the path ID
    #expect(volume.value == value && volume.writes == writes)
    feed(controller, slide(on: .right))                    // the next real slide still works
    #expect(volume.writes > writes)
}

@Test func stopBeforeActivationForgetsTheCandidate() {
    let (controller, volume, _) = makeController()
    feed(controller, [frame(0.98, 0.2)])                   // armed, not yet active
    controller.stop()
    feed(controller, [frame(0.94, 0.9), frame(0.94, 0.95), []])   // lands outside the strip
    #expect(volume.writes == 0)
}

/// An output without software volume: its level can't be read.
private final class UnreadableLevel: LevelControl, @unchecked Sendable {
    let name = "volume"
    var writes = 0
    func readLevel() -> Double? { nil }
    func writeLevel(_ level: Double) { writes += 1 }
}

@Test func unreadableLevelIsNeverGuessed() {
    let volume = UnreadableLevel()
    var tuning = EdgeController.Tuning()
    tuning.hapticsEnabled = false
    tuning.typingPause = 0
    let controller = EdgeController(volume: volume, brightness: nil, tuning: tuning)
    let calls = Atomic<Int>(0)
    controller.onLevel = { _, _, _ in calls.add(1, ordering: .relaxed) }
    controller.onEnd = { _ in calls.add(1, ordering: .relaxed) }
    feed(controller, slide(on: .right))
    #expect(volume.writes == 0 && calls.load(ordering: .relaxed) == 0)
}

@Test func sliderIgnoresMovesWhenLevelIsUnreadable() {
    let control = UnreadableLevel()
    let slider = LevelSlider(control: control)
    slider.begin()
    slider.move(by: 0.3)
    #expect(control.writes == 0)
}
