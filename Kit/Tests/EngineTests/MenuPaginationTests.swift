import Catalog
import Foundation
import Testing
@testable import Engine

struct MenuPaginationTests {
    @Test func everySmallCombinationIsAnOrderedPartition() {
        for count in 1...20 {
            let weights = (0..<count).map { Double(5 + ($0 * 7) % 17) }
            for pages in 1...count {
                let cuts = MenuPagination.boundaries(weights: weights, pages: pages)
                #expect(cuts.count == pages + 1)
                #expect(cuts.first == 0 && cuts.last == count)
                #expect(zip(cuts, cuts.dropFirst()).allSatisfy { $0 < $1 })
                #expect(zip(cuts, cuts.dropFirst()).flatMap { Array($0..<$1) } == Array(0..<count))
            }
        }
    }

    @Test func equalWeightKeepsExtraDrinksOnEarlierPagesAndWeightedPagesBalance() {
        #expect(MenuPagination.boundaries(weights: [10, 10, 10, 10, 10], pages: 2) == [0, 3, 5])
        #expect(MenuPagination.boundaries(weights: [40, 10, 10, 10, 10], pages: 2) == [0, 1, 5])
        #expect(MenuPagination.boundaries(weights: [], pages: 3) == [0])
        #expect(MenuPagination.boundaries(weights: [1, 1], pages: 100) == [0, 1, 2])
        #expect(MenuPagination.boundaries(weights: [.nan, .infinity, -1], pages: 1) == [0, 3])
    }

    @Test func fiveDrinksDefaultToOnePosterAndEveryTemplateHonorsExplicitCount() throws {
        let catalog = Catalog.shared
        var menu = DrinkMenu(title: "Signature Cocktails")
        for id in ["tequila_sunrise", "french_75", "old_fashioned", "clover_club", "mojito"] {
            menu.add(try #require(catalog.recipe(id)), catalog: catalog)
        }
        #expect(menu.artworkPages(in: catalog).map(\.count) == [5])
        #expect(MenuComposition.signatureRows(count: 5) == [2, 1, 2])
        for count in 1...100 {
            let rows = MenuComposition.signatureRows(count: count)
            #expect(rows.reduce(0, +) == count && rows.allSatisfy { (1...2).contains($0) })
        }
        for style in DrinkMenu.PosterStyle.allCases {
            menu.selectedPosterStyle = style
            for pages in 1...5 {
                menu.designOptions.pageCount = pages
                let result = menu.artworkPages(in: catalog)
                #expect(result.count == pages)
                #expect(result.flatMap { $0 }.map(\.id) == menu.drinks.map(\.id))
            }
            menu.designOptions.longImage = true
            #expect(menu.artworkPages(in: catalog).map(\.count) == [5])
            menu.designOptions.longImage = false
        }
    }

    @Test func savedSettingsRoundTripAndOldMenusDecode() throws {
        var design = MenuDesign()
        design.artStyle = .watercolor; design.pageCount = 3
        design.textScale = 1.15; design.spacing = 1.2; design.showsStrength = true
        #expect(try JSONDecoder().decode(MenuDesign.self, from: JSONEncoder().encode(design)) == design)
        let old = try JSONDecoder().decode(MenuDesign.self, from: Data(#"{"showsTitle":false,"caption":"saved"}"#.utf8))
        #expect(!old.showsTitle && old.caption == "saved" && old.artStyle == nil && old.pageCount == nil)
        design.pageCount = 0; #expect(!design.isValid)
        design.pageCount = 2; design.spacing = .nan; #expect(!design.isValid)
    }
}
