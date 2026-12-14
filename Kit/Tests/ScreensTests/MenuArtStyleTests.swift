import Catalog
import Ink
import SwiftUI
import Testing
@testable import Screens

@MainActor struct MenuArtStyleTests {
    @Test func menuCanFollowOrOverrideTheAppWithoutChangingPaper() {
        var app = InkTheme.night; app.artStyle = .watercolor
        var menu = DrinkMenu(title: "Test"); menu.selectedPaper = .kraft
        #expect(menu.artworkTheme(following: app).artStyle == .watercolor)
        #expect(!menu.artworkTheme(following: app).isNight)
        menu.designOptions.artStyle = .riso
        #expect(menu.artworkTheme(following: app).artStyle == .riso)
        menu.selectedPaper = .chalkboard
        #expect(menu.artworkTheme(following: app).isNight)
    }

    @Test func bothMediaDrawInLightAndDarkAndPreserveCanvasSize() throws {
        let recipe = try #require(Catalog.shared.recipe("tequila_sunrise"))
        InkFonts.register()
        for night in [false, true] {
            var hashes: [Data] = []
            for style in ArtStyle.allCases {
                var theme = night ? InkTheme.night : .day; theme.artStyle = style
                let image = try #require(renderShareImage(DrinkIllustration(recipe).frame(width: 180, height: 252), theme: theme, scale: 1))
                #expect(image.width == 180 && image.height == 252)
                hashes.append(try #require(image.dataProvider?.data) as Data)
            }
            #expect(hashes[0] != hashes[1])
        }
    }

    @Test func classicFiveFitsAPhonePortraitWithoutReducingBodyType() throws {
        InkFonts.register()
        try L10n.$override.withValue("zh-Hans") {
            // Keep the original five-drink export fixture independent of the editable starter menus.
            var menu = DrinkMenu(title: L10n.tr("酒吧经典五杯"))
            menu.subtitle = L10n.tr("从清爽酸甜到醇厚微苦，把经典带回家。")
            menu.style = .paper
            for id in ["margarita", "negroni", "daiquiri", "whiskey_sour", "espresso_martini"] {
                let recipe = try #require(Catalog.shared.recipe(id))
                menu.add(recipe, catalog: .shared)
            }
            for style in ArtStyle.allCases {
                var theme = InkTheme.day; theme.artStyle = style
                let renderer = ImageRenderer(content: DrinkMenuArtPage(menu: menu, catalog: .shared, page: 0)
                    .environment(\.inkTheme, theme).environment(\.locale, L10n.locale))
                var size = CGSize.zero
                InkFont.$artwork.withValue(true) { renderer.render { measured, _ in size = measured } }
                #expect(size.width == 440)
                // Keep the full five-drink composition within a modern phone's portrait ratio,
                // while retaining generous illustration space. Long user copy is tested separately.
                #expect(size.height / size.width < 2.17)
                #expect(size.height / size.width > 1.9)
                #expect(menu.designOptions.textScale == 1)
            }
        }
    }

    @Test func exportRejectsBlurredLongImagesBeforeAllocatingTheirPixels() {
        #expect(renderShareImage(Color.clear.frame(width: 440, height: 20_000), theme: .day,
                                 maximumPixels: 32_000_000, minimumScale: 2) == nil)
    }
    @Test(arguments: DrinkMenu.PosterStyle.allCases)
    func everyTemplateGrowsForLongEditableText(_ style: DrinkMenu.PosterStyle) throws {
        var menu = DrinkMenu(title: "Menu")
        menu.selectedPosterStyle = style
        for recipe in Catalog.shared.drinks.prefix(5) { menu.add(recipe, catalog: .shared) }
        menu.designOptions.longImage = true
        func height(_ menu: DrinkMenu) -> CGFloat {
            let renderer = ImageRenderer(content: DrinkMenuArtPage(menu: menu, catalog: .shared, page: 0))
            var result: CGFloat = 0
            renderer.render { size, _ in result = size.height }
            return result
        }
        let short = height(menu)
        for drink in menu.drinks {
            menu.designOptions.text[drink.id.uuidString] = .init(name: String(repeating: "酒名", count: 30),
                note: String(repeating: "A generous description with ingredients and a story. ", count: 9))
        }
        menu.designOptions.textScale = 1.2
        #expect(height(menu) > short, "Long copy must grow the \(style) page, including labels below the cellar shelf")
    }

}
