import Catalog
import Testing
@testable import Screens

struct PlusPaywallTests {
    /// The page behind the purchase lists as many drinks as the paywall says.
    @Test func theCountIsWhatThePageLists() {
        let catalog = Catalog.shared
        let page = HomeMenuTests.page().offMenu.filter { MenuCollection.alcoholFree.contains($0, in: catalog) }
        #expect(!page.isEmpty && PlusPaywallScreen.alcoholFreeCount == page.count)
    }
}
