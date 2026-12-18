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

    @Test func printRowsPreserveOrderAndGiveLongCopyRoom() {
        let short = MenuComposition.Caption(name: "酒", detail: "青柠", scale: 1, color: "#73A489")
        let long = MenuComposition.Caption(name: "酒", detail: String(repeating: "橙", count: 300), scale: 1.2, color: "#9A3022")
        for count in 1...100 {
            let sample = (0..<count).map { $0 % 7 == 3 ? long : short }
            for columns in 2...3 {
                let rows = MenuComposition.rows(sample, columns: columns)
                #expect(rows.flatMap { $0 } == Array(0..<count))
                #expect(rows.allSatisfy { (1...columns).contains($0.count) })
            }
        }
        let seven = MenuComposition.rows(Array(repeating: short, count: 7), columns: 3)
        #expect(seven.map(\.count).sorted() == [2, 2, 3])
        #expect(MenuComposition.rows([short, short, long, short, short], columns: 3) == [0..<2, 2..<3, 3..<5])
        #expect(!long.fitsSideNotes && short.fitsSideNotes)
        #expect(MenuComposition.landscape([short], paper: .ivory) == "menu-cove")
        #expect(MenuComposition.landscape([long], paper: .ivory) == "menu-dusk")
        #expect(MenuComposition.landscape([long], paper: .chalkboard) == "menu-moon")
    }

    @Test func viewerMarginsProtectCopyAndCapScrollingSheets() {
        for (coast, cellar) in [(true, false), (false, false), (false, true)] {
            for content in stride(from: 200.0, through: 900, by: 5) {
                let margins = MenuComposition.Margins(content: content, coast: coast, cellar: cellar)
                let height = margins.top + content + margins.bottom
                #expect(margins.top + 1 >= height * 0.14)
                #expect(margins.bottom + 1 >= height * 0.17)
                if coast { #expect(margins.top >= 144 && margins.bottom >= 128) }
            }
            let long = MenuComposition.Margins(content: 16_000, coast: coast, cellar: cellar)
            #expect(long.top <= 183 && long.bottom <= 222)
        }
    }

    @Test func savedSettingsRoundTripAndOldMenusDecode() throws {
        var design = MenuDesign()
        design.pageCount = 3
        design.textScale = 1.15; design.spacing = 1.2; design.showsStrength = true
        #expect(try JSONDecoder().decode(MenuDesign.self, from: JSONEncoder().encode(design)) == design)
        let old = try JSONDecoder().decode(MenuDesign.self, from: Data(#"{"showsTitle":false,"caption":"saved"}"#.utf8))
        #expect(!old.showsTitle && old.caption == "saved" && old.pageCount == nil)
        design.pageCount = 0; #expect(!design.isValid)
        design.pageCount = 2; design.spacing = .nan; #expect(!design.isValid)
    }
}
