import Catalog
import Ink
import SwiftUI
import Testing
@testable import Screens

@MainActor @Suite struct ShareCardTests {
    @Test func namesBreakIntoTwoEvenLines() {
        #expect(ShareName.balanced("长岛冰茶加强版") == "长岛冰茶\n加强版")
        #expect(ShareName.balanced("Long Island Iced Tea") == "Long Island\nIced Tea")
        #expect(ShareName.balanced("Espresso Martini") == "Espresso\nMartini")
        // A single word in a script written with spaces is never split.
        #expect(ShareName.balanced("Margarita") == "Margarita")
    }

    /// Few things and many, a stemmed glass, a hot drink: each recipe card exports whole at the share size, in a
    /// Latin script, in Chinese and right to left.
    @Test(arguments: ["zh-Hans", "en", "ar"])
    func recipeCardsExportAtTheShareSize(_ language: String) throws {
        try L10n.$override.withValue(language) {
            for id in ["margarita", "zombie", "mulled_wine", "b52"] {
                let recipe = try #require(Catalog.shared.recipe(id))
                for theme in [InkTheme.day, .night] {
                    let image = try #require(renderShareImage(RecipeShareCard(recipe: recipe, catalog: .shared), theme: theme))
                    #expect(image.width == 1080 && image.height == 1440, "\(id) in \(language)")
                }
            }
        }
    }
}
