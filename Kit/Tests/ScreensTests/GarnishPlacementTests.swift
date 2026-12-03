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

    @Test func surfaceFruitAndCrustDoNotCrowdTheTwoSlitFruitSlots() {
        let glass = GlassGeometry.make(.rocks)
        let garnish: [Garnish] = [.cherry, .saltRim, .passionFruit, .grapefruitSlice]
        let points = garnish.enumerated().map {
            MixingGarnishGeometry.placement($0.element, index: $0.offset, garnishes: garnish,
                                            geometry: glass, surface: 70)
        }
        #expect(points[0].x > 50 && points[3].x < 50)
        #expect(points[2] == CGPoint(x: 50, y: 70))
        #expect(abs(points[0].x - points[3].x) > glass.rim.rx)
    }

    @Test func movingGarnishesFinishAtTheSameSupportAsTheStillIllustration() throws {
        let catalog = Catalog.shared
        let fixtures: [(String, Garnish)] = [("porn_star_martini_iba", .passionFruit), ("gibson", .onion),
            ("margarita", .saltRim), ("blue_hawaii", .umbrella), ("penicillin", .candiedGinger),
            ("mojito", .mint), ("mint_julep", .mint)]
        for (id, expectedGarnish) in fixtures {
            let recipe = try #require(catalog.recipe(id))
            let board = try #require(MixingPlan(recipe: recipe,
                lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines, catalog: catalog)).storyboard
            #expect(board.drink.garnish.contains(expectedGarnish), "\(id) must exercise \(expectedGarnish)")
            let frame = MixingMotion.sample(board, at: board.duration)
            let glassPose = try #require(frame.poses["glass"])
            let glass = GlassGeometry.make(recipe.glass)
            let surface = glass.liquidBottom - (glass.liquidBottom - glass.liquidTop) * board.drink.look.fill
            for (i, garnish) in board.drink.garnish.enumerated() {
                let point = MixingGarnishGeometry.placement(garnish, index: i, garnishes: board.drink.garnish,
                                                            geometry: glass, surface: surface)
                let expected = glassPose.point(CGPoint(x: point.x - 50, y: point.y - 134))
                let actual = try #require(frame.poses["garnish.\(i)"])
                #expect(hypot(expected.x - actual.x, expected.y - actual.y) < 0.1, "\(id) \(garnish)")
            }
        }
    }
}
