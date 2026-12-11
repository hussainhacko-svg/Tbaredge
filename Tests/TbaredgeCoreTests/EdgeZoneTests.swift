import Testing
@testable import TbaredgeCore

@Test func classifiesEdges() {
    let zones = EdgeZones(widthFraction: 0.1)
    #expect(zones.edge(atX: 0.02) == .left)
    #expect(zones.edge(atX: 0.1) == .left)
    #expect(zones.edge(atX: 0.5) == nil)
    #expect(zones.edge(atX: 0.95) == .right)
}

@Test func clampsWidth() {
    #expect(EdgeZones(widthFraction: 2).widthFraction == 0.5)
    #expect(EdgeZones(widthFraction: -1).widthFraction == 0)
}

@Test func verticalSlideNeedsTravelAndDominance() {
    let rule = EdgeSlideRule()
    #expect(rule.isVerticalSlide(dxMM: 0.5, dyMM: 5))
    #expect(!rule.isVerticalSlide(dxMM: 0, dyMM: 2))      // too short
    #expect(!rule.isVerticalSlide(dxMM: 4, dyMM: 5))      // too diagonal
    #expect(rule.isVerticalSlide(dxMM: 1, dyMM: -6))      // downward counts
}

@Test func mtTouchLayoutMatchesFramework() {
    #expect(MemoryLayout<MTTouch>.size == 96)
}

@Test func parsesUserPercent() {
    #expect(EdgeZones(percentString: "5")?.widthFraction == 0.05)
    #expect(EdgeZones(percentString: "4%")?.widthFraction == 0.04)
    #expect(EdgeZones(percentString: "90")?.percent == 25)    // clamped
    #expect(EdgeZones(percentString: "abc") == nil)
    #expect(EdgeZones().percent == 4)
}
