import CoreGraphics
import Testing

@testable import FeatureProjects

@Suite("A sideways chip row fades only the ends with more past them")
struct ChipRowEdgesTests {
    @Test("a row that fits fades neither end")
    func fits() {
        #expect(ChipRowEdges.of(offset: 0, viewport: 300, content: 280) == .none)
    }

    @Test("a row at its start fades only its trailing end")
    func atStart() {
        #expect(ChipRowEdges.of(offset: 0, viewport: 300, content: 500) == ChipRowEdges(leading: false, trailing: true))
    }

    @Test("a row scrolled part way fades both ends")
    func midway() {
        #expect(ChipRowEdges.of(offset: 80, viewport: 300, content: 500) == ChipRowEdges(leading: true, trailing: true))
    }

    @Test("a row scrolled to its end fades only its leading end, so the last chip reads whole")
    func atEnd() {
        let edges = ChipRowEdges.of(offset: 200, viewport: 300, content: 500)
        #expect(edges == ChipRowEdges(leading: true, trailing: false))
    }

    @Test("a bounce of less than half a point past either end counts as at it")
    func bounce() {
        #expect(ChipRowEdges.of(offset: -4, viewport: 300, content: 500).leading == false)
        #expect(ChipRowEdges.of(offset: 0.4, viewport: 300, content: 500).leading == false)
        #expect(ChipRowEdges.of(offset: 199.7, viewport: 300, content: 500).trailing == false)
    }

    @Test("a row not yet measured fades nothing")
    func unmeasured() {
        #expect(ChipRowEdges.of(offset: 0, viewport: 0, content: 500) == .none)
    }
}
