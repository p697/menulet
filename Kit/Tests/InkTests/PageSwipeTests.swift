import CoreGraphics
import Testing
@testable import Ink

struct PageSwipeTests {
    @Test func onlyWanderingIsHeldBack() {
        #expect(PageSwipe.hold(at: CGSize(width: -9, height: 2)) == CGSize(width: -9, height: 2))
        let flick = PageSwipe.hold(at: CGSize(width: -200, height: 0))
        #expect(abs(flick.width + 10) < 0.001 && flick.height == 0, "A flick that arrives all at once still counts")
    }
}
