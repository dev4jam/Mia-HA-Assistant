import Testing

@testable import MiaUI

struct DialRimTests {
  @Test func thePartsGoOnceAroundWithGaps() {
    let arcs = DialRim.arcs([25, 5, 25, 5], gap: 0.1)
    #expect(arcs.count == 4)
    #expect(abs(arcs[0].lowerBound - 0.05) < 1e-9 && abs(arcs[3].upperBound - (2 * .pi - 0.05)) < 1e-9)
    #expect(zip(arcs, arcs.dropFirst()).allSatisfy { abs($1.lowerBound - $0.upperBound - 0.1) < 1e-9 })
  }

  @Test func aPartThatIsTooShortBecomesADot() {
    let arcs = DialRim.arcs([1_000, 1], gap: 0.5)
    #expect(abs(arcs[1].upperBound - arcs[1].lowerBound) < 1e-9)
    #expect(DialRim.arcs([], gap: 0.1).isEmpty && DialRim.arcs([0, 0], gap: 0.1).isEmpty)
  }
}
