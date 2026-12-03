import Catalog
import Engine
import Foundation
import Testing
@testable import Screens

struct RecipeTweakTests {
    let catalog = Catalog.shared

    @Test func oldLogsSayCurrentComparisonAndNeverInventBrandChanges() throws {
        let recipe = try #require(catalog.recipe("negroni"))
        let snapshot = RecipeSnapshot(recipe: recipe, brands: ["gin": "My bottle"])
        let entry = LogEntry(recipeID: recipe.id, title: recipe.name, date: .now, snapshot: snapshot)
        let tweak = try #require(RecipeTweak(entry: entry, catalog: catalog))
        #expect(tweak.usesCurrentRecipe)
        #expect(tweak.report?.isEmpty == true)
        #expect(RecipeTweak(entry: LogEntry(recipeID: recipe.id, title: recipe.name, date: .now), catalog: catalog) == nil)
    }

    @Test func newerCatalogCannotChangeFrozenHistory() throws {
        let recipe = try #require(catalog.recipe("negroni"))
        let snapshot = RecipeSnapshot(recipe: recipe, baseline: .init(recipe: recipe))
        var revised = recipe
        revised.items = [RecipeItem("gin", Amount(100, .ml))]
        let latest = Catalog(ingredients: Array(catalog.ingredients.values), products: [], recipes: [revised])
        let entry = LogEntry(recipeID: recipe.id, title: recipe.name, date: .now, snapshot: snapshot)
        let tweak = try #require(RecipeTweak(entry: entry, catalog: latest))
        #expect(!tweak.usesCurrentRecipe)
        #expect(tweak.report?.isEmpty == true)
        var legacy = entry
        legacy.snapshot?.baseline = nil
        #expect(RecipeTweak(entry: legacy, catalog: latest)?.report?.isEmpty == false)
    }

    @Test func historyGroupsVersionsAndChoosesOneBestRatedAttempt() throws {
        let recipe = try #require(catalog.recipe("negroni"))
        var personal = recipe
        personal.id = "personal_test"
        let older = LogEntry(recipeID: recipe.id, title: recipe.name, date: Date(timeIntervalSince1970: 1), rating: 5, snapshot: .init(recipe: recipe))
        let newer = LogEntry(recipeID: personal.id, title: recipe.name, date: Date(timeIntervalSince1970: 2), rating: 5, snapshot: .init(recipe: personal))
        let low = LogEntry(recipeID: recipe.id, title: recipe.name, date: Date(timeIntervalSince1970: 3), rating: 2, snapshot: .init(recipe: recipe))
        let history = RecipeTweak.history(for: recipe, entries: [older, low, newer], catalog: catalog)
        #expect(history.map(\.id) == [low.id, newer.id, older.id])
        #expect(RecipeTweak.best(in: history) == newer.id)
        #expect(history[1].snapshot.recipe.id == personal.id)
    }

    @Test func measureEditingAndPersonalVersionsPreserveReference() throws {
        let recipe = try #require(catalog.recipe("negroni"))
        let baseline = RecipeBaseline(recipe: recipe)
        var draft = MeasureDraft(RecipeSnapshot(recipe: recipe, baseline: baseline))
        draft.items[0].amount = "2"
        draft.items[0].brand = "New bottle"
        let made = try #require(draft.snapshot(catalog: catalog))
        #expect(made.baseline == baseline)
        #expect(made.brands[recipe.items[0].ingredient.rawValue] == "New bottle")
        let personal = recipe.personalVersion(basedOn: recipe.versionName)
        #expect(personal.sourceRecipeID == recipe.id)
        let written = RecipeDraft(recipe, editing: false, catalog: catalog)
        #expect(written.recipe(catalog: catalog)?.sourceRecipeID == recipe.id)
    }
}
