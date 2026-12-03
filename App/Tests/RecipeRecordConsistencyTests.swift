import Catalog
import Foundation
import Screens
import SwiftData
import Testing
@testable import Xiaojiudan

@MainActor
@Suite struct RecipeRecordConsistencyTests {
    private enum SaveFailure: Error { case diskUnavailable }

    @Test func aQuickLogNeedsNoPhotoRatingOrNoteAndKeepsTheExactSnapshot() throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        let recipe = try #require(model.catalog.recipe("daiquiri"))
        let snapshot = model.snapshot(of: recipe, servings: 3)
        let result = model.saveLog(recipe, title: recipe.name, draft: .init(snapshot: snapshot))
        #expect(result.saved)
        let entry = try #require(model.logs.first)
        #expect(entry.photo == nil && entry.rating == 0 && entry.note.isEmpty && entry.tags.isEmpty)
        #expect(entry.snapshot == snapshot)
        let reloaded = AppModel(container: container, publishesWidgetSnapshot: false)
        #expect(reloaded.logs.first?.snapshot == snapshot)
    }

    @Test func journalAndGoToVersionSaveTogetherAndRetryWithoutDuplicates() throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        let recipe = try #require(model.catalog.recipe("daiquiri"))
        var snapshot = model.snapshot(of: recipe, servings: 2)
        snapshot.recipe.items[0] = RecipeItem(snapshot.recipe.items[0].ingredient, Amount(45, .ml))
        let version = snapshot.recipe.personalVersion(basedOn: recipe.versionName)
        let draft = LogDraft(snapshot: snapshot, keepsTweaks: true)
        container.mainContext.insert(StoredShoppingItem(ingredientID: "gin", reason: "Unrelated pending work"))

        let failed = model.saveLog(recipe, title: recipe.name, draft: draft, keeping: version,
                                   persist: { throw SaveFailure.diskUnavailable })
        #expect(!failed.saved && model.logs.isEmpty)
        #expect(model.catalog.recipe(version.id) == nil)
        try container.mainContext.save()
        #expect(try container.mainContext.fetch(FetchDescriptor<StoredLog>()).isEmpty)
        #expect(try container.mainContext.fetch(FetchDescriptor<StoredRecipe>()).isEmpty)
        #expect(try container.mainContext.fetch(FetchDescriptor<StoredRecipePreference>()).isEmpty)
        #expect(try container.mainContext.fetch(FetchDescriptor<StoredShoppingItem>()).count == 1)

        let retried = model.saveLog(recipe, title: recipe.name, draft: draft, keeping: version)
        #expect(retried.saved)
        #expect(model.logs.count == 1 && model.logs.first?.snapshot == snapshot)
        #expect(model.catalog.recipe(version.id)?.items == snapshot.recipe.items)
        #expect(model.preferredRecipe(for: recipe.id)?.id == version.id)
        #expect(try container.mainContext.fetch(FetchDescriptor<StoredRecipe>()).count == 1)
        let reopened = AppModel(container: container, publishesWidgetSnapshot: false)
        #expect(reopened.logs.first?.snapshot == snapshot)
        #expect(reopened.preferredRecipe(for: recipe.id)?.id == version.id)
    }

    @Test func failedPersonalEditRestoresExistingRecipeAndPreferenceWithoutDiscardingOtherWork() throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        let recipe = try #require(model.catalog.recipe("negroni"))
        let version = recipe.personalVersion(basedOn: recipe.versionName)
        try model.savePersonalRecipe(version)
        model.selectVersion(recipe)
        let saved = try #require(try container.mainContext.fetch(FetchDescriptor<StoredRecipe>()).first)
        let preference = try #require(try container.mainContext.fetch(FetchDescriptor<StoredRecipePreference>()).first)
        let payload = saved.payload, modifiedAt = saved.modifiedAt, preferenceDate = preference.modifiedAt
        var changed = version
        changed.items[0] = RecipeItem("gin", Amount(42.5, .ml))
        container.mainContext.insert(StoredFavorite(recipeID: "mojito"))
        #expect(throws: SaveFailure.self) {
            try model.savePersonalRecipe(changed, persist: { throw SaveFailure.diskUnavailable })
        }
        #expect(saved.payload == payload && saved.modifiedAt == modifiedAt)
        #expect(preference.recipeID == recipe.id && preference.modifiedAt == preferenceDate)
        try container.mainContext.save()
        let reopened = AppModel(container: container, publishesWidgetSnapshot: false)
        #expect(reopened.catalog.recipe(version.id)?.items == version.items)
        #expect(reopened.preferredRecipe(for: recipe.id)?.id == recipe.id)
        #expect(reopened.favorites.contains("mojito"))
    }

    @Test func replayKeepsDeletedPersonalRecipesIngredientsAndHistoricalMeasures() throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        let custom = model.addCustomIngredient(name: "Garden cordial", kind: .syrup, parent: nil)
        let recipe = try #require(model.catalog.recipe("daiquiri"))
        var version = recipe.personalVersion(basedOn: recipe.versionName)
        version.items.append(RecipeItem(custom, Amount(2.5, .ml)))
        try model.savePersonalRecipe(version)
        let snapshot = model.snapshot(of: version, servings: 3)
        #expect(model.saveLog(version, title: version.name, draft: .init(snapshot: snapshot)).saved)
        model.deletePersonalRecipe(version)
        let entry = try #require(model.logs.first)
        let replay = try #require(entry.snapshot)
        #expect(model.catalog.recipe(version.id) == nil)
        #expect(replay == snapshot)
        #expect(replay.catalog(merging: Catalog.shared)[custom]?.name == "Garden cordial")
        #expect(replay.servings == 3 && replay.recipe.items.last?.amount == Amount(2.5, .ml))
    }
}
