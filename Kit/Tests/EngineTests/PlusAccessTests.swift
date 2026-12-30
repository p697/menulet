import Catalog
import Testing
@testable import Engine

struct PlusAccessTests {
    @Test func everyEarlierStyleAndTheMonthsWindowStayFree() {
        for style in ["dusk", "group", "swatch", "poem", "cut", "shape", "light", "window", "signature", "signatureList", "handwritten", "gilded", "cellar", "list"] {
            #expect(DrinkMenu.PosterStyle(rawValue: style).map(PlusAccess.needsPlus) == false, "\(style)")
        }
        #expect(!PlusAccess.needsPlus(MonthPage(year: 2026, month: 12).painting(in: .shared).selectedPosterStyle))
    }

    @Test func onlyAPlusPaintingWaitsForThePurchaseBeforeItLeaves() {
        var menu = DrinkMenu(title: "Tonight")
        for style in DrinkMenu.PosterStyle.allCases {
            menu.selectedPosterStyle = style
            #expect(PlusAccess.canHandOut(menu, purchased: true))
            #expect(PlusAccess.canHandOut(menu, purchased: false) == !PlusAccess.paintings.contains(style))
        }
    }
}
