import Catalog
import Engine
import SwiftUI
import Testing
@testable import Ink
@testable import Screens

struct GarnishPlacementTests {
    @Test func posterHeadroomRespectsTallGarnishAndSteam() throws {
        var recipe = try #require(Catalog.shared.recipe("daiquiri"))
        recipe.garnish = []
        let bare = DrinkIllustration.topHeadroom(for: recipe)
        #expect(bare > 15)
        recipe.garnish = [.umbrella]
        #expect(DrinkIllustration.topHeadroom(for: recipe) == 0)
        recipe.garnish = [.mint]
        #expect(DrinkIllustration.topHeadroom(for: recipe) < bare)
        recipe.garnish = []
        recipe.ice = .hot
        #expect(DrinkIllustration.topHeadroom(for: recipe) < bare)
        for drink in Catalog.shared.recipes {
            let inset = DrinkIllustration.topHeadroom(for: drink)
            #expect(inset.isFinite && inset >= 0 && inset <= 30)
        }
    }

    @Test func aStrawOrUmbrellaAlwaysReservesTheWholePortrait() throws {
        var recipe = try #require(Catalog.shared.recipe("daiquiri"))
        for glass in Glassware.allCases {
            recipe.glass = glass
            recipe.garnish = [.limeWheel, .umbrella]
            #expect(DrinkIllustration.topHeadroom(for: recipe) == 0)
            recipe.garnish = []
            recipe.look = DrinkLook(colors: recipe.look.colors, straw: true)
            #expect(DrinkIllustration.topHeadroom(for: recipe) == 0)
            recipe.look = DrinkLook(colors: recipe.look.colors)
        }
    }
}
