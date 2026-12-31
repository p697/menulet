import Testing
@testable import Screens

@MainActor @Suite struct PagePullTests {
    @Test func aPagePulledFarFromItsTopFoldsAndItsWordsStayAway() {
        let pull = PagePull()
        pull.begin(at: 0)
        pull.moved(to: -PagePull.reach / 2)
        #expect(pull.amount == 0.5 && !pull.isFar)
        pull.moved(to: -PagePull.reach - 4)
        #expect(pull.amount == 1 && pull.isFar)
        #expect(pull.letGo())
        // The scroll view springs back under a page that is already leaving.
        pull.moved(to: 0)
        #expect(pull.amount == 1)
    }

    @Test func aShortPullLetsTheWordsComeBack() {
        let pull = PagePull()
        pull.begin(at: 0)
        pull.moved(to: -40)
        #expect(!pull.letGo())
        pull.moved(to: 0)
        #expect(pull.amount == 0)
    }

    /// Read back up and past the top in one go, that is only the end of the page.
    @Test func scrollingUpFromTheMiddleNeverFolds() {
        let pull = PagePull()
        pull.begin(at: 300)
        pull.moved(to: -PagePull.reach - 30)
        #expect(pull.amount == 0 && !pull.letGo())
        // Nor does the scroll view's own bounce.
        pull.moved(to: -PagePull.reach - 30)
        #expect(!pull.isFar)
    }
}
