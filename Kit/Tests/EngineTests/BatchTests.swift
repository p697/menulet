import Catalog
import Foundation
import Testing
@testable import Engine

struct BatchTests {
    let catalog = Catalog.shared
    private func recipe(_ id: String) -> Recipe { catalog.recipe(id)! }

    @Test func stirredBatchPreservesRatiosAndFitsItsContainer() {
        for id in ["negroni", "manhattan", "dry_martini"] {
            let recipe = recipe(id), batch = Batch.plan(recipe: recipe, container: .millilitres(750), catalog: catalog)
            #expect(batch.canBatch)
            #expect(batch.totalML <= 750 * 0.95)
            #expect(batch.waterML > 0)
            #expect(abs(batch.totalML - batch.perGlassML * Double(batch.servings)) < 0.001)
            #expect(abs(batch.lines.reduce(0) { $0 + $1.amount.value } + batch.waterML - batch.totalML) < 0.001)
            #expect(batch.lines.allSatisfy { $0.cumulativeML <= batch.totalML })
        }
        let negroni = Batch.plan(recipe: recipe("negroni"), container: .servings(6), catalog: catalog)
        #expect(negroni.servings == 6)
        #expect(negroni.lines.map { $0.amount.value } == [180, 180, 180])
        #expect(abs(negroni.waterML - (StrengthEstimator(catalog: catalog).estimate(recipe("negroni")).volume - 90) * 3) < 0.001)
    }

    @Test func sparklingAndShakenDrinksAreFinishedFresh() {
        let paloma = Batch.plan(recipe: recipe("paloma"), container: .servings(8), catalog: catalog)
        #expect(paloma.canBatch)
        #expect(!paloma.lines.contains { $0.ingredient == "grapefruit_soda" || $0.ingredient == "salt" })
        #expect(paloma.addAtServing.contains { $0.ingredient == "grapefruit_soda" && $0.amount.value == 100 })
        #expect(paloma.waterML == 0)
        let collins = Batch.plan(recipe: recipe("tom_collins"), container: .servings(6), catalog: catalog)
        #expect(collins.canBatch && collins.shakeAtServing && collins.hasFreshJuice)
        #expect(collins.waterML == 0)
        #expect(collins.addAtServing.contains { $0.ingredient == "soda_water" })
        #expect(Batch.plan(recipe: recipe("whiskey_sour"), container: .servings(6), catalog: catalog).unavailable == .dairy)
    }

    @Test func dangerousOrIncompleteInputsNeverProduceOverflowingBatches() {
        #expect(!Batch.plan(recipe: recipe("negroni"), container: .millilitres(1), catalog: catalog).canBatch)
        #expect(!Batch.plan(recipe: recipe("negroni"), container: .servings(-1), catalog: catalog).canBatch)
        let large = Batch.plan(recipe: recipe("negroni"), container: .millilitres(Int.max), catalog: catalog)
        #expect(large.capacityML == 2_000 && large.totalML <= 1_900)
        var broken = recipe("negroni")
        broken.items = [RecipeItem("gin", Amount(.nan, .ml))]
        #expect(!Batch.plan(recipe: broken, container: .millilitres(750), catalog: catalog).canBatch)
        broken.items = [RecipeItem("gin", Amount(Double.leastNormalMagnitude, .ml))]
        let tiny = Batch.plan(recipe: broken, container: .millilitres(750), catalog: catalog)
        #expect(tiny.servings <= 200)
        broken.method = .blend
        #expect(Batch.plan(recipe: broken, container: .millilitres(750), catalog: catalog).unavailable == .technique)
    }

    @Test func everyBundledRecipeEitherExplainsItsLimitOrHasFiniteVolumes() {
        for recipe in catalog.recipes {
            let batch = Batch.plan(recipe: recipe, container: .millilitres(2_000), catalog: catalog)
            if batch.canBatch {
                #expect(batch.totalML.isFinite && batch.totalML > 0 && batch.totalML <= 1_900.001, "\(recipe.id)")
                #expect(batch.waterML.isFinite && batch.waterML >= 0, "\(recipe.id)")
                #expect(batch.lines.allSatisfy { $0.amount.value.isFinite && $0.amount.value > 0 }, "\(recipe.id)")
            } else { #expect(batch.unavailable != nil) }
        }
    }

    @Test func fruitYieldsSurviveCatalogsWrittenBeforeThem() throws {
        #expect(catalog.ingredients.values.filter { $0.yieldML != nil }.count == 4)
        #expect(catalog.ingredients.values.filter { $0.yieldML != nil }.allSatisfy { $0.kind == .fruit })
        let fruit = catalog["lemon"]!
        let encoded = try JSONEncoder().encode(fruit)
        #expect(try JSONDecoder().decode(Ingredient.self, from: encoded).yieldML == 30)
        var old = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        old.removeValue(forKey: "yieldML")
        let previous = try JSONDecoder().decode(Ingredient.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(previous.yieldML == nil)
    }
}
