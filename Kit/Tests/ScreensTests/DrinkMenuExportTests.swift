import Catalog
import Ink
import SwiftUI
import Testing
@testable import Screens

@MainActor @Suite struct DrinkMenuExportTests {
    private let catalog = Catalog.shared

    private func menu(_ count: Int, template: DrinkMenu.PosterStyle) -> DrinkMenu {
        var menu = DrinkMenu(title: "An evening with friends and a very long menu title")
        menu.selectedPosterStyle = template; menu.showsMeasures = true
        menu.subtitle = "A gathering of familiar classics and our own house drinks."
        for recipe in catalog.drinks.prefix(count) { menu.add(recipe, catalog: catalog) }
        return menu
    }

    @Test func everyDecorationIsDrawnByHand() {
        for asset in MenuStickerAsset.allCases {
            #expect(ProduceIllustration.Kind(rawValue: asset.rawValue) != nil, "\(asset)")
        }
    }

    @Test(arguments: DrinkMenu.PosterStyle.allCases.filter(\.isPaged))
    func everyPageKeepsItsContentsAndExportBudget(_ template: DrinkMenu.PosterStyle) throws {
        var menu = menu(template.capacity + 1, template: template)
        // Verbose copy affects the partition but never creates an extra, unrequested page.
        menu.designOptions.text[menu.drinks[0].id.uuidString] = .init(note: String(repeating: "A long story of this drink. ", count: 12))
        let pages = menu.artworkPages(in: catalog)
        #expect(pages.count >= 2)
        #expect(pages.flatMap { $0 }.map(\.id) == menu.drinks.map(\.id))
        // Every page on the template's own paper, and the first on each of the others.
        for paper in DrinkMenu.Paper.allCases {
            menu.selectedPaper = paper
            for page in paper == template.paper ? Array(pages.indices) : [0] {
                let image = try #require(renderShareImage(DrinkMenuArtPage(menu: menu, catalog: catalog, page: page),
                                                          theme: paper.theme, maximumPixels: 4_000_000))
                #expect(image.width >= 1_000 && image.height > 0)
                #expect(image.width * image.height <= 4_010_000)
            }
        }
    }

    @Test func theListKeepsLongCopyAndLongMenusWithinExportBudget() throws {
        let short = try #require(renderShareImage(DrinkMenuPoster(menu: menu(2, template: .list), catalog: catalog),
                                                  theme: .day, maximumPixels: 16_000_000))
        let long = try #require(renderShareImage(DrinkMenuPoster(menu: menu(14, template: .list), catalog: catalog),
                                                 theme: .night, maximumPixels: 16_000_000))
        #expect(long.height > short.height * 3)
        #expect(long.width * long.height <= 16_010_000)
        #expect(max(long.width, long.height) <= 16_000)
    }

    @Test func maximumSizedMenuStillExports() throws {
        let list = menu(100, template: .list)
        let image = try #require(renderShareImage(DrinkMenuPoster(menu: list, catalog: catalog), theme: .day, maximumPixels: 16_000_000))
        #expect(list.drinks.count == 100)
        #expect(image.width * image.height <= 16_010_000)
        #expect(max(image.width, image.height) <= 16_000)
        var paged = list
        paged.selectedPosterStyle = .signature
        let pages = paged.artworkPages(in: catalog)
        #expect(pages.flatMap { $0 }.count == 100 && pages.count == 20)
        for page in [0, pages.count - 1] {
            #expect(renderShareImage(DrinkMenuArtPage(menu: paged, catalog: catalog, page: page), theme: .day, maximumPixels: 4_000_000) != nil)
        }
    }
}
