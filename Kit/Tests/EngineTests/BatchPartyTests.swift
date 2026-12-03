import Catalog
import Foundation
import Testing
@testable import Engine

struct BatchPartyTests {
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

    @Test func servingsAreDistributedWithoutOvercountingAndZeroGuestsStaySeparate() {
        let picked = [recipe("negroni"), recipe("manhattan"), recipe("tom_collins"), recipe("shirley_temple")]
        let plan = PartyPrep.plan(recipes: picked, guests: 8, perGuest: 1, pantry: Pantry(), catalog: catalog, alcoholFreeGuests: 2)
        #expect(plan.drinks.map(\.servings) == [2, 2, 2, 2])
        let odd = PartyPrep.plan(recipes: Array(picked.prefix(3)), guests: 8, perGuest: 1, pantry: Pantry(), catalog: catalog)
        #expect(odd.drinks.map(\.servings) == [3, 3, 2])
        #expect(odd.drinks.reduce(0) { $0 + $1.servings } == 8)
        let limited = PartyPrep.plan(recipes: picked, guests: -4, perGuest: 99, pantry: Pantry(), catalog: catalog, alcoholFreeGuests: Int.max)
        #expect(limited.guests == 1 && limited.perGuest == 3)
        #expect(limited.drinks.count == 1 && limited.drinks[0].recipe.isNonAlcoholic)
        #expect(PartyPrep.plan(recipes: [], guests: 8, perGuest: 1, pantry: Pantry(), catalog: catalog).drinks.isEmpty)
    }

    @Test func fruitJuiceAndWholeFruitMergeAndOwnedConsumablesStillHaveQuantities() {
        var collins = recipe("tom_collins")
        collins.items.append(RecipeItem("lemon", Amount(1, .slice), optional: true))
        let pantry = Pantry(owned: ["gin", "lemon", "soda_water"])
        let plan = PartyPrep.plan(recipes: [collins], guests: 8, perGuest: 1, pantry: pantry, catalog: catalog, runningLow: ["gin"])
        let lemon = plan.ingredients.filter { $0.ingredient.id == "lemon" }
        #expect(lemon.count == 1)
        #expect(lemon[0].amount.unit == .piece && lemon[0].amount.value == 10)
        #expect(lemon[0].shouldBuy)
        #expect(!plan.ingredients.contains { $0.ingredient.id == "lemon_juice" })
        #expect(plan.shopping.contains { $0.ingredient.id == "gin" && $0.runningLow })
        #expect(plan.shopping.contains { $0.ingredient.id == "soda_water" })
        #expect(plan.syrupWaterML > 0)
        #expect(plan.ingredients.contains { $0.ingredient.id == "sugar" && $0.grams != nil })
        #expect(plan.icePounds >= Int(ceil(plan.iceKG * 2.20462)))
    }

    @Test func bottledJuiceAndCatalogSubstitutionsAreNotDoubleCounted() {
        let plan = PartyPrep.plan(recipes: [recipe("moscow_mule")], guests: 2, perGuest: 1,
                                 pantry: Pantry(owned: ["vodka", "lime_juice", "ginger_ale"]), catalog: catalog)
        #expect(plan.ingredients.contains { $0.ingredient.id == "lime_juice" && $0.amount.value == 20 })
        #expect(plan.ingredients.first { $0.ingredient.id == "lime" }?.amount.value == 1, "only the garnish fruit, not fruit for the owned juice")
        #expect(plan.ingredients.contains { $0.ingredient.id == "ginger_ale" && $0.substituted && $0.amount.value == 240 })
        let invalid = PartyPrep.plan(recipes: [recipe("negroni"), recipe("negroni")], guests: 4, perGuest: 1, pantry: Pantry(), catalog: catalog)
        #expect(invalid.drinks.count == 1)
    }

    @Test func localDraftRoundTripsAndRecoversFromInvalidData() throws {
        let draft = PartyDraft(guests: 8, recipeIDs: ["negroni"], alcoholFreeID: "shirley_temple", alcoholFreeGuests: 2, checked: ["ice"])
        #expect(PartyDraft.read(draft.data) == draft)
        #expect(PartyDraft.read(Data("invalid".utf8)).recipeIDs.isEmpty)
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
