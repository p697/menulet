import CoreGraphics
import Testing
@testable import Screens

struct StageRowTests {
    @Test func eachNameStandsWhereItsChapterBegins() {
        #expect(StageRow.places(starts: [0, 0.5, 0.75], widths: [30, 30, 30], in: 300, gap: 10) == [0, 150, 225])
    }

    @Test func namesMoveAlongRatherThanTouchAndStayOnTheLine() {
        #expect(StageRow.places(starts: [0, 0.05, 0.95], widths: [30, 30, 40], in: 300, gap: 10) == [0, 40, 260])
        #expect(StageRow.places(starts: [0, 0.8, 0.9], widths: [30, 60, 60], in: 300, gap: 10) == [0, 170, 240])
    }

    @Test func aLineTooShortForThemAllIsShared() {
        #expect(StageRow.places(starts: [0, 0.5], widths: [100, 100], in: 150, gap: 10) == nil)
    }
}
