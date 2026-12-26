import Catalog
import Foundation
import Ink
import Testing
@testable import Screens

@MainActor struct MenuReadingTests {
    @Test func opensNotesOnlyBesideAFullHeightPrint() {
        let upright = MenuFacing(size: CGSize(width: 768, height: 1024), fold: PaperFold())
        #expect(!upright.divided)
        #expect(upright.artWidth == nil)
        let wide = MenuFacing(size: CGSize(width: 1024, height: 768), fold: PaperFold())
        #expect(wide.divided)
        #expect(wide.artWidth != nil)
    }

    @Test func theCreaseAlwaysComesBeforeTheWidthOfThePrint() {
        let frame = CGSize(width: 1024, height: 768)
        let spread = MenuFacing(size: frame, fold: PaperFold(span: 498...526))
        #expect(spread.artWidth == 498)
        let bent = MenuFacing(size: frame, fold: PaperFold(bend: 375...393))
        #expect(bent.divided)
        #expect(bent.artWidth == nil)
    }

    @Test func longOrHiddenTitlesNeverEnterACompactCell() throws {
        var menu = DrinkMenu(title: "海边的午后")
        let signature = try #require(MenuCredit(menu))
        #expect(signature.compact && signature.vertical)
        menu.subtitle = String(repeating: "around the table ", count: 6)
        #expect(MenuCredit(menu)?.compact == false)
        menu.designOptions.showsTitle = false
        #expect(MenuCredit(menu) == nil)
    }
}
