import CoreGraphics
import Testing
@testable import Ink

/// iPhone Duo's inner display, sideways and upright, with the crease where the simulator reports it.
struct FoldTests {
    private let sideways = CGSize(width: 867, height: 669)
    private let crease = CGRect(x: 466, y: 0, width: 19, height: 669)
    private let upright = CGSize(width: 669, height: 951)
    private let level = CGRect(x: 0, y: 466, width: 669, height: 19)

    @Test func pagesMeetAtTheCrease() {
        #expect(Fold.span(across: [crease], size: sideways, leaving: 320, direction: .leftToRight) == 466...485)
    }

    @Test func rightToLeftMeasuresFromTheOtherEdge() {
        #expect(Fold.span(across: [crease], size: sideways, leaving: 320, direction: .rightToLeft) == 382...401)
    }

    @Test func aPageTooNarrowToReadIsNotOpened() {
        #expect(Fold.span(across: [crease], size: sideways, leaving: 400, direction: .leftToRight) == nil)
        let sheet = CGRect(x: 30, y: 0, width: 19, height: 600)
        #expect(Fold.span(across: [sheet], size: CGSize(width: 430, height: 600), leaving: 320, direction: .leftToRight) == nil)
    }

    @Test func aLevelCreaseBendsRatherThanSpans() {
        #expect(Fold.span(across: [level], size: upright, leaving: 200, direction: .leftToRight) == nil)
        #expect(Fold.bend(across: [level], size: upright, leaving: 200) == 466...485)
        #expect(Fold.bend(across: [crease], size: sideways, leaving: 200) == nil)
    }

    @Test func otherDevicesHaveNoFold() {
        #expect(Fold.span(across: [], size: sideways, leaving: 0, direction: .leftToRight) == nil)
        #expect(Fold.bend(across: [], size: upright, leaving: 0) == nil)
    }

    @Test func insetFollowsTheContentMargin() {
        #expect(PaperFold(span: 466...485).inset(by: 24) == 442...461)
        #expect(PaperFold().inset(by: 24) == nil)
    }
}
