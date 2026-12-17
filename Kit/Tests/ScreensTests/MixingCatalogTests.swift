import Catalog
import CoreGraphics
import Engine
import Foundation
import Ink
import Testing

@testable import Screens

struct MixingCatalogTests {
    private let catalog = Catalog.shared
    private func plan(_ id: String) throws -> MixingStoryboard {
        let recipe = try #require(catalog.recipe(id))
        return try #require(
            MixingPlan(
                recipe: recipe, lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines, catalog: catalog
            )
        ).storyboard
    }

    @Test func everyBundledRecipeHasAValidCurrentScoreAndCompleteIngredientLedger() throws {
        #expect(PreparationProgram.bundled.count == catalog.recipes.count)
        for recipe in catalog.recipes {
            let score = try #require(PreparationProgram.bundled[recipe.id])
            #expect(score.signature == PreparationProgram.signature(for: recipe), "Stale score: \(recipe.id)")
            let board = try plan(recipe.id)
            #expect(
                board.duration.isFinite && board.duration > 2 && board.duration < 90, "\(recipe.id): \(board.duration)")
            let finish = board.frame(at: board.duration)
            for i in board.ingredients.indices {
                let ingredient = board.ingredients[i]
                let liquid = finish.liquids[i]
                #expect(
                    abs(
                        liquid.source + liquid.measure + liquid.mixing + liquid.serving + liquid.sidecar
                            + liquid.discarded - ingredient.millilitres) < 0.000001, "\(recipe.id), \(i)")
                #expect(
                    liquid.source < 0.000001 && liquid.measure < 0.000001 && liquid.mixing < 0.000001,
                    "Ingredient not served: \(recipe.id), \(i)")
                #expect(finish.additions[i] > 0.999, "Solid/liquid omitted: \(recipe.id), \(i)")
            }
        }
    }

    @Test func carbonatedToppersAndSidecarAreNeverShaken() throws {
        for id in ["french_75", "gin_fizz", "tom_collins", "porn_star_martini", "pisco_sour", "penicillin"] {
            let board = try plan(id)
            let strain = try #require(board.beats.firstIndex { $0.action == .strain })
            let recipe = try #require(catalog.recipe(id))
            for (i, item) in recipe.items.enumerated()
            where ["soda_water", "sparkling_wine", "champagne", "islay_scotch"].contains(item.ingredient.rawValue) {
                let addition = try #require(board.beats.firstIndex { $0.action.ingredient == i })
                #expect(addition > strain, "\(id), \(item.ingredient)")
                #expect(board.target(for: board.beats[addition]) != .mixing)
            }
        }
        let side = try plan("porn_star_martini")
        #expect(side.hasSidecar && side.frame(at: side.duration).liquids.contains { $0.sidecar > 0 })
    }

    @Test func methodsUseDistinctEquipmentAndDryShakeHasNoIce() throws {
        #expect(try plan("manhattan").vessel == .mixingGlass)
        #expect(try plan("pina_colada").vessel == .blender)
        #expect(try plan("mulled_wine").vessel == .saucepan)
        #expect(try plan("dalgona_coffee").vessel == .bowl)
        #expect(try plan("b52").vessel == .serving)
        let pisco = try plan("pisco_sour")
        let firstShake = try #require(pisco.beats.firstIndex { $0.action == .shake })
        #expect(pisco.frame(at: pisco.start(of: firstShake) + 1).mixingIce == 0)
        let shakes = pisco.beats.filter { $0.action == .shake }
        #expect(shakes.count == 2)
        let lastShake = try #require(pisco.beats.lastIndex { $0.action == .shake })
        #expect(pisco.frame(at: pisco.start(of: lastShake) + 1).mixingIce > 0)
    }

    @Test func cookedMilkChangesVessels() throws {
        let board = try plan("coquito")
        let transfer = try #require(board.beats.firstIndex { $0.action == .decant(.blender) })
        #expect(board.vessel(at: 0) == .saucepan)
        #expect(board.vessel(at: board.start(of: transfer) + board.beats[transfer].duration) == .blender)
    }

    @Test func foamBittersAreDiscreteDropsAndSidecarsKeepSeparateVolumes() throws {
        let sour = try plan("pisco_sour")
        let dose = try #require(
            sour.beats.firstIndex {
                if case .dose = $0.action { return true }
                return false
            })
        let ingredient = try #require(sour.beats[dose].action.ingredient)
        #expect(sour.beats[dose].action == .dose(ingredient, count: 3))
        #expect(
            !sour.beats.contains {
                if case .float = $0.action { return true }
                return false
            })
        let pickle = try plan("pickleback")
        #expect(pickle.frame(at: pickle.duration).liquids.contains { $0.sidecar > 0 })
    }
}
