import Catalog
import Foundation
import Testing
@testable import Engine

struct SpecDiffTests {
    let catalog = Catalog.shared

    @Test func estimatedDashAndDropVolumesDoNotHideAChangedMeasuringInstruction() throws {
        var recipe = try #require(catalog.recipe("old_fashioned"))
        recipe.items = [RecipeItem("angostura_bitters", Amount(2, .dash))]
        var actual = recipe
        actual.items = [RecipeItem("angostura_bitters", Amount(1.6, .ml))]
        #expect(SpecDiff.diff(base: .init(recipe: recipe), actual: .init(recipe: actual)).changes.count == 1)
        recipe.items = [RecipeItem("angostura_bitters", Amount(2, .drop))]
        actual.items = [RecipeItem("angostura_bitters", Amount(0.1, .ml))]
        #expect(SpecDiff.diff(base: .init(recipe: recipe), actual: .init(recipe: actual)).changes.count == 1)
    }

    @Test func differencesArePerGlassAndIgnoreUnrelatedBottles() throws {
        let recipe = try #require(catalog.recipe("negroni"))
        let base = RecipeBaseline(recipe: recipe, brands: ["gin": "A", "vodka": "Unrelated"])
        let actual = RecipeSnapshot(recipe: recipe, servings: 8, brands: ["gin": "A", "vodka": "Changed"])
        #expect(SpecDiff.diff(base: base, actual: actual).isEmpty)
    }

    @Test func detectsAmountsAdditionsRemovalsBrandsMethodAndIce() throws {
        let recipe = try #require(catalog.recipe("negroni"))
        var changed = recipe
        changed.items = [RecipeItem("gin", Amount(45, .ml)), recipe.items[1], RecipeItem("lemon_juice", Amount(5, .ml))]
        changed.method = .shake
        changed.ice = .none
        let report = SpecDiff.diff(base: RecipeBaseline(recipe: recipe, brands: ["gin": "A"]),
                                   actual: RecipeSnapshot(recipe: changed, servings: 3, brands: ["gin": "B"]))
        #expect(report.changes.contains(.amount("gin", before: recipe.items[0].amount, after: Amount(45, .ml))))
        #expect(report.changes.contains(.amount("lemon_juice", before: nil, after: Amount(5, .ml))))
        #expect(report.changes.contains(.amount(recipe.items[2].ingredient, before: recipe.items[2].amount, after: nil)))
        #expect(report.changes.contains(.brand("gin", before: "A", after: "B")))
        #expect(report.changes.contains(.method(before: recipe.method, after: .shake)))
        #expect(report.changes.contains(.ice(before: recipe.ice, after: .none)))
        #expect(report.unchangedIngredients == 1)
    }

    @Test func equivalentMeasuresAndRepeatedLinesDoNotInventChanges() throws {
        var recipe = try #require(catalog.recipe("negroni"))
        recipe.items = [RecipeItem("gin", Amount(15, .ml)), RecipeItem("gin", Amount(30, .ml)), RecipeItem("simple_syrup", Amount(1, .tsp))]
        var actual = recipe
        actual.items = [recipe.items[1], recipe.items[0], RecipeItem("simple_syrup", Amount(5, .ml))]
        #expect(SpecDiff.diff(base: .init(recipe: recipe), actual: .init(recipe: actual)).isEmpty)
        actual.items[2] = RecipeItem("simple_syrup", Amount(5, .topUp))
        #expect(!SpecDiff.diff(base: .init(recipe: recipe), actual: .init(recipe: actual)).isEmpty)
    }

    @Test func frozenBaselineSurvivesCatalogChangesAndTasting() throws {
        let recipe = try #require(catalog.recipe("negroni"))
        let base = RecipeBaseline(recipe: recipe, brands: ["gin": "A"], ingredients: recipe.items.compactMap { catalog[$0.ingredient] })
        let snapshot = RecipeSnapshot(recipe: recipe, brands: ["gin": "A"], baseline: base)
        let tasted = snapshot.tasted([.add("simple_syrup", perGlass: 5)], catalog: catalog)
        #expect(tasted.baseline == base)
        #expect(SpecDiff.diff(base: base, actual: tasted).changes == [.amount("simple_syrup", before: nil, after: Amount(5, .ml))])
        let encoded = try JSONEncoder().encode(tasted)
        #expect(try JSONDecoder().decode(RecipeSnapshot.self, from: encoded) == tasted)
    }

    @Test func oldSnapshotWithoutBaselineStillDecodes() throws {
        let recipe = try #require(catalog.recipe("negroni"))
        let data = try JSONEncoder().encode(RecipeSnapshot(recipe: recipe))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["baseline"] == nil)
        #expect(try JSONDecoder().decode(RecipeSnapshot.self, from: data).baseline == nil)
        #expect(try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(recipe)).sourceRecipeID == nil)
    }

    @Test func personalVersionComparesWithItsSpecificSource() throws {
        let source = try #require(catalog.recipes.first { !$0.isPersonal && $0.id != $0.cocktailID })
        var personal = source
        personal.id = "personal_test"
        personal.sourceRecipeID = source.id
        #expect(SpecDiff.reference(for: personal, in: catalog)?.id == source.id)
        personal.sourceRecipeID = "deleted_source"
        #expect(SpecDiff.reference(for: personal, in: catalog) == nil)
    }
}
