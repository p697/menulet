import Catalog
import Engine
import Foundation
import Observation
import os
import Screens
import SwiftData
import Testing
@testable import Xiaojiudan

/// A write re-reads only what it touched. These check that screens still see exactly what a model reading
/// the whole store from scratch would show, and that a write leaves what it did not touch alone.
@MainActor
@Suite struct WriteConsistencyTests {
    /// What screens read from the model that differs between the two, by name.
    static func differences(_ a: AppModel, _ b: AppModel) -> [String] {
        var names: [String] = []
        func compare<Value: Equatable>(_ name: String, _ value: (AppModel) -> Value) { if value(a) != value(b) { names.append(name) } }
        compare("recipes") { $0.catalog.recipes }
        compare("ingredients") { $0.catalog.ingredients }
        compare("pantry", \.pantry)
        compare("cabinet", \.cabinet)
        compare("unknownCabinetIDs", \.unknownCabinetIDs)
        compare("shopping", \.shopping)
        compare("preferredVersions", \.preferredVersions)
        compare("favorites", \.favorites)
        compare("logs", \.logs)
        compare("menu.ready", \.menu.ready)
        compare("menu.almost", \.menu.almost)
        compare("menu.all", \.menu.all)
        compare("menuPage", \.menuPage.drinks)
        compare("suggestions", \.suggestions)
        return names
    }

    @Test func everyWriteShowsWhatTheStoreHolds() async throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        func expectFresh(after write: Comment, sourceLocation: SourceLocation = #_sourceLocation) async {
            await model.ranking?.value
            let fresh = AppModel(container: container, publishesWidgetSnapshot: false)
            #expect(Self.differences(model, fresh) == [], write, sourceLocation: sourceLocation)
        }

        model.add(UITestSeed.cabinet)
        await expectFresh(after: "filling the cabinet")
        model.addBottle("gin", brand: "Test Gin")
        model.addBottle("gin", brand: "Other Gin")
        model.setBottle(model.bottles(for: "gin")[0], state: 1)
        await expectFresh(after: "a second brand, one running low")
        model.toggleRunningLow("gin")
        model.setRunningLow(["vodka", "cola"], true)
        await expectFresh(after: "marking bottles running low")
        model.addToShoppingList("sweet_vermouth", reason: "为了尼格罗尼")
        model.addToShoppingList("angostura_bitters")
        model.addToShoppingList("vodka", allowOwned: true)
        model.removeFromShoppingList("angostura_bitters")
        await expectFresh(after: "editing the shopping list")
        model.addToShoppingList("angostura_bitters")
        model.markBought(["sweet_vermouth", "angostura_bitters", "vodka"])
        await expectFresh(after: "buying from the list")
        model.toggleFavorite("negroni")
        model.toggleFavorite("mojito")
        model.toggleFavorite("mojito")
        await expectFresh(after: "hearts")

        let negroni = try #require(model.catalog.recipe("negroni"))
        let first = model.log(negroni, title: negroni.name, draft: .init(rating: 5, snapshot: model.snapshot(of: negroni)))
        let second = model.log(nil, title: "自己乱调的", draft: .init(rating: 4, date: .now.addingTimeInterval(-86_400)))
        await expectFresh(after: "logging drinks")
        model.log(negroni, title: negroni.name, draft: .init(rating: 2, note: "其实一般", date: .now.addingTimeInterval(-172_800)), editing: first)
        await expectFresh(after: "editing an entry so it moves down the journal")
        model.deleteLog(second)
        await expectFresh(after: "deleting an entry")

        let custom = model.addCustomIngredient(name: "自家泡的青梅酒", kind: .liqueur, parent: "gin")
        model.add([custom])
        await expectFresh(after: "a custom ingredient in the cabinet")
        let drink = try #require(model.catalog.drinks.first { model.catalog.versions(of: $0.cocktailID).count > 1 })
        model.selectVersion(try #require(model.catalog.versions(of: drink.cocktailID).last))
        await expectFresh(after: "choosing a version")
        var personal = negroni
        personal.id = "personal_consistency"; personal.versionName = "我的版本"
        personal.items[0] = RecipeItem(custom, Amount(30, .ml))
        try model.savePersonalRecipe(personal)
        model.toggleFavorite(personal.id)
        await expectFresh(after: "saving a personal version")
        model.deletePersonalRecipe(personal)
        await expectFresh(after: "deleting a personal version")

        model.applyCabinetEdit(from: model.pantry.owned, to: ["gin", "campari", "sweet_vermouth", "lime_juice", "mint"])
        await expectFresh(after: "editing the cabinet in the picker")
        model.setBottle(model.bottles(for: "gin")[0], state: 2)
        model.remove(["mint"])
        await expectFresh(after: "taking bottles out")
        model.refreshIfNewDay()
        await expectFresh(after: "coming back on the same day")
        model.deleteEverything()
        await expectFresh(after: "deleting everything")
    }

    /// Whether anything `read` reads is assigned while `write` runs.
    func changes(_ read: () -> Void, during write: () -> Void) -> Bool {
        let changed = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking(read) { changed.withLock { $0 = true } }
        write()
        return changed.withLock { $0 }
    }

    @Test func writesLeaveWhatTheyDidNotTouchAlone() async throws {
        let model = AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false)
        model.add(UITestSeed.cabinet)
        await model.ranking?.value
        let negroni = try #require(model.catalog.recipe("negroni"))
        // Each write is checked to have happened too, so none passes by changing nothing at all.
        #expect(!changes({ _ = (model.catalog, model.menu, model.menuPage, model.cabinet, model.shopping, model.logs) }) {
            model.toggleFavorite("negroni")
        })
        #expect(model.favorites == ["negroni"])
        #expect(!changes({ _ = (model.menu, model.menuPage, model.cabinet, model.favorites, model.logs, model.suggestions) }) {
            model.addToShoppingList("bourbon")
        })
        #expect(model.onShoppingList == ["bourbon"])
        #expect(!changes({ _ = (model.menu, model.menuPage, model.pantry, model.shopping, model.logs, model.suggestions) }) {
            model.setRunningLow(["gin"], true)
        })
        #expect(model.cabinet.first { $0.id == "gin" }?.isRunningLow == true)
        #expect(!changes({ _ = (model.menu, model.menuPage, model.cabinet, model.shopping, model.favorites) }) {
            model.log(negroni, title: negroni.name, draft: .init(rating: 5))
        })
        #expect(model.logs.count == 1)
        #expect(!changes({ _ = (model.menu, model.menuPage, model.cabinet, model.logs, model.suggestions) }) {
            model.reload()
        })
    }

    @Test func whatWasJustBoughtLeavesTheSuggestionsAtOnce() async throws {
        let model = AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false)
        model.add(UITestSeed.cabinet)
        await model.ranking?.value
        let ranked = model.suggestions.map(\.ingredient)
        let bought = try #require(ranked.first)
        model.markBought([bought])
        // Before the new ranking arrives: the rest stays up, without the bottle just bought.
        #expect(model.suggestions.map(\.ingredient) == Array(ranked.dropFirst()))
        await model.ranking?.value
        #expect(!model.suggestions.isEmpty)
        #expect(!model.suggestions.contains { $0.ingredient == bought })
    }

    @Test func changesFromElsewhereArriveWithAReload() async throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        // What an iCloud import does: write through a context of its own.
        let elsewhere = ModelContext(container)
        elsewhere.insert(StoredItem(ingredientID: "gin"))
        elsewhere.insert(StoredFavorite(recipeID: "negroni"))
        elsewhere.insert(StoredLog(recipeID: "negroni", title: "另一台设备记的", date: .now))
        try elsewhere.save()
        await model.reloadFromStore()
        await model.ranking?.value
        #expect(model.pantry.owned == ["gin"])
        #expect(model.favorites == ["negroni"])
        #expect(model.logs.map(\.title) == ["另一台设备记的"])
        #expect(Self.differences(model, AppModel(container: container, publishesWidgetSnapshot: false)) == [])
    }

    @Test func aWriteDuringAReloadIsNotUndone() async {
        let model = AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false)
        // A reload reads the journal off the main actor; the app writes before that read is applied.
        let stale = await model.readStore()
        let id = model.log(nil, title: "刚记的", draft: .init())
        model.apply(stale)
        #expect(model.logs.map(\.id) == [id])
    }
}
