import Testing
@testable import TbaredgeCore

private let widthMM = 121.9, heightMM = 74.1

private func touch(_ id: Int32, x: Float, y: Float, size: Float = 0.5,
                   state: MTTouchState = MTTouchStateTouching) -> MTTouch {
    var t = MTTouch()
    t.pathIndex = id
    t.state = state
    t.normalized.position = MTPoint(x: x, y: y)
    t.zTotal = size
    return t
}

/// Feeds frames through the engine and collects the events (`.armed` excluded unless asked).
private func run(_ engine: inout GestureEngine, _ frames: [[MTTouch]], includeArmed: Bool = false) -> [EdgeEvent] {
    var events: [EdgeEvent] = []
    for frame in frames {
        frame.withUnsafeBufferPointer { buf in
            engine.process(buf, widthMM: widthMM, heightMM: heightMM) { events.append($0) }
        }
    }
    if !includeArmed { events.removeAll { if case .armed = $0 { true } else { false } } }
    return events
}

/// Sum of all moved deltas.
private func total(_ events: [EdgeEvent]) -> Double {
    events.reduce(0) { if case .moved(_, let d) = $1 { return $0 + d } else { return $0 } }
}

@Test func rightEdgeSlideUpActivatesAndReportsFullTravel() {
    var engine = GestureEngine()
    let frames: [[MTTouch]] = [0.30, 0.32, 0.36, 0.50, 0.80].map { [touch(1, x: 0.97, y: Float($0))] } + [[]]
    let events = run(&engine, frames)
    #expect(events.first == .began(.right))
    #expect(events.last == .ended(.right))
    #expect(abs(total(events) - 0.5) < 0.0001)   // 0.30 → 0.80 = half the height = +50%
}

@Test func leftEdgeSlideDownIsNegative() {
    var engine = GestureEngine()
    let events = run(&engine, [[touch(1, x: 0.02, y: 0.9)], [touch(1, x: 0.02, y: 0.6)], []])
    #expect(events.first == .began(.left))
    #expect(total(events) < 0)
}

@Test func smallJitterDoesNotActivate() {
    var engine = GestureEngine()
    // 0.02 of 74.1 mm ≈ 1.5 mm, below the 3 mm threshold.
    let events = run(&engine, [[touch(1, x: 0.97, y: 0.50)], [touch(1, x: 0.97, y: 0.52)], []])
    #expect(events.isEmpty)
}

@Test func touchStartingInMiddleNeverActivates() {
    var engine = GestureEngine()
    let frames = [[touch(1, x: 0.5, y: 0.5)], [touch(1, x: 0.97, y: 0.5)], [touch(1, x: 0.97, y: 0.9)], []]
    #expect(run(&engine, frames).isEmpty)
}

@Test func twoFingersDoNotActivate() {
    var engine = GestureEngine()
    let frames = [[touch(1, x: 0.97, y: 0.3), touch(2, x: 0.5, y: 0.3)],
                  [touch(1, x: 0.97, y: 0.8), touch(2, x: 0.5, y: 0.8)], []]
    #expect(run(&engine, frames).isEmpty)
}

@Test func palmDoesNotActivate() {
    var engine = GestureEngine()
    let frames = [[touch(1, x: 0.97, y: 0.3, size: 1.8)], [touch(1, x: 0.97, y: 0.8, size: 1.8)], []]
    #expect(run(&engine, frames).isEmpty)
}

@Test func suppressedWhileTyping() {
    var engine = GestureEngine()
    engine.isSuppressed = true
    #expect(run(&engine, [[touch(1, x: 0.97, y: 0.3)], [touch(1, x: 0.97, y: 0.8)], []]).isEmpty)
}

@Test func sidewaysSwipeFromEdgeIsAbandoned() {
    var engine = GestureEngine()
    let frames = [[touch(1, x: 0.97, y: 0.5)], [touch(1, x: 0.85, y: 0.5)], [touch(1, x: 0.85, y: 0.9)], []]
    #expect(run(&engine, frames).isEmpty)
}

@Test func downAndBackUpStillActivates() {
    // The case the first probe run misjudged: net travel ≈ 0, but the slide happened.
    var engine = GestureEngine()
    let frames = [[touch(1, x: 0.99, y: 0.99)], [touch(1, x: 0.99, y: 0.5)], [touch(1, x: 0.99, y: 0.0)],
                  [touch(1, x: 0.99, y: 0.98)], []]
    let events = run(&engine, frames)
    #expect(events.first == .began(.right))
    #expect(events.last == .ended(.right))
}

final class FakeLevel: LevelControl, @unchecked Sendable {
    let name: String
    var value: Double
    var writes = 0
    init(_ v: Double, name: String = "fake") { value = v; self.name = name }
    func readLevel() -> Double? { value }
    func writeLevel(_ level: Double) { value = level; writes += 1 }
}

@Test func sliderClampsAndClicksOnSteps() {
    let fake = FakeLevel(0.5)
    let slider = LevelSlider(control: fake)
    var clicks = 0
    slider.onStep = { _ in clicks += 1 }
    slider.begin()
    for _ in 0..<25 { slider.move(by: 0.01) }   // gradual 0.5 → 0.75: crosses the 60% and 70% marks
    #expect(abs(fake.value - 0.75) < 1e-9)
    #expect(clicks == 2)
    for _ in 0..<10 { slider.move(by: -0.01) }  // 0.75 → 0.65: crosses 70% going down
    #expect(clicks == 3)
    slider.move(by: 5)               // clamps
    #expect(fake.value == 1)
    slider.move(by: 0.001)           // already at the limit: no extra write
    let writes = fake.writes
    slider.move(by: 0.001)
    #expect(fake.writes == writes)
}

@Test func armedFiresWhenFingerLandsInEdge() {
    var engine = GestureEngine()
    let events = run(&engine, [[touch(1, x: 0.99, y: 0.5)], [touch(1, x: 0.99, y: 0.9)], []], includeArmed: true)
    #expect(events.first == .armed(.right))
    #expect(events.dropFirst().first == .began(.right))
}

@Test func typingCheckBlocksNewSlides() {
    var engine = GestureEngine()
    engine.shouldSuppress = { true }
    #expect(run(&engine, [[touch(1, x: 0.99, y: 0.3)], [touch(1, x: 0.99, y: 0.9)], []], includeArmed: true).isEmpty)
}

@Test func quarterSpacingClicksAt25_50_75() {
    let fake = FakeLevel(0.1)
    let slider = LevelSlider(control: fake)
    slider.steps = 4                       // click every 25%
    var marks: [Int] = []
    slider.onStep = { marks.append($0) }
    slider.begin()
    for _ in 0..<70 { slider.move(by: 0.01) }    // 10% → 80%: crosses 25, 50, 75
    #expect(marks == [1, 2, 3])
    for _ in 0..<70 { slider.move(by: -0.01) }   // back to 10%: crosses 75, 50, 25 going down
    #expect(marks == [1, 2, 3, 2, 1, 0])
}
