import Catalog
import Screens
import SwiftUI
import UIKit
import Testing
@testable import Xiaojiudan

@MainActor
@Suite struct AppModelTests {
    func makeModel() -> AppModel { AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false) }

    @Test func addingIngredientsUpdatesPantryAndMenu() {
        let model = makeModel()
        #expect(model.menu.ready.isEmpty)
        model.add(["gin", "campari", "sweet_vermouth"])
        #expect(model.pantry.owned == ["gin", "campari", "sweet_vermouth"])
        #expect(model.menu.ready.contains { $0.recipe.id == "negroni" })
    }

    @Test func colourPansRespectTheCabinetAndNeverDiscardBrands() throws {
        let model = makeModel()
        let gin = try #require(model.catalog["gin"])
        model.add(["campari", "sweet_vermouth"])
        model.addToShoppingList("gin", reason: "为了尼格罗尼")
        let original = model.shopping
        var confirmation = false
        model.togglePan(gin) { _ in confirmation = true }
        #expect(!confirmation)
        #expect(model.menu.ready.contains { $0.recipe.id == "negroni" })
        model.togglePan(gin) { _ in confirmation = true }
        #expect(model.shopping == original)
        #expect(!model.pantry.contains("gin"))
        #expect(!model.menu.ready.contains { $0.recipe.id == "negroni" })
        model.addBottle("gin", brand: "A")
        model.addBottle("gin", brand: "B")
        model.togglePan(gin) { _ in confirmation = true }
        #expect(confirmation)
        #expect(model.bottles(for: "gin").count == 2)
    }

    /// Taking back what one tap put on the shelf leaves alone what was there before, and whatever has a bottle to its name since.
    @Test func whatOneTapAddedIsTakenBackAndNothingElse() {
        let model = makeModel()
        let shelf = ShelfActions(model, scan: .constant(nil), door: .constant(nil), removing: .constant(nil))
        model.add(["gin"])
        shelf.stock(["lemon", "lime", "honey"])
        #expect(model.pantry.owned == ["gin", "lemon", "lime", "honey"])
        model.addBottle("honey", brand: "A")
        shelf.unstock(["lemon", "lime", "honey"])
        #expect(model.pantry.owned == ["gin", "honey"])
    }

    @Test func aCuriousTapCanBeTakenBackButNothingElse() throws {
        let model = makeModel(), negroni = try #require(model.catalog.recipe("negroni")), mojito = try #require(model.catalog.recipe("mojito"))
        // Written down in the journal before: a tap adds nothing, and there is nothing of its own to take back.
        let old = model.saveLog(mojito, title: mojito.name, draft: LogDraft(snapshot: model.snapshot(of: mojito)))
        #expect(model.drink(mojito) && !model.canTakeBack(mojito))
        model.takeBack(mojito)
        #expect(model.logs.map(\.id) == [old.id])

        #expect(model.drink(negroni) && model.canTakeBack(negroni) && !model.canTakeBack(mojito))
        model.takeBack(negroni)
        #expect(model.logs.map(\.id) == [old.id] && model.drunkToday(negroni) == nil)

        // Something written about it makes it the reader's.
        model.drink(negroni)
        let entry = try #require(model.drunkToday(negroni))
        var draft = LogDraft(snapshot: entry.snapshot)
        draft.date = entry.date
        draft.note = "With Lin"
        #expect(model.saveLog(negroni, title: entry.title, draft: draft, editing: entry.id).saved)
        #expect(!model.canTakeBack(negroni))
        model.takeBack(negroni)
        #expect(model.logs.count == 2)
    }

    /// One tap says it was drunk, and writing about it is about that glass. No other entry is ever written into.
    @Test func oneDrinkIsOneEntry() throws {
        let model = makeModel(), negroni = try #require(model.catalog.recipe("negroni")), mojito = try #require(model.catalog.recipe("mojito"))
        func note(_ recipe: Recipe, at date: Date = .now, _ words: String = "") -> Bool {
            var made = model.snapshot(of: recipe)
            made.servings = 2
            let draft = LogDraft(note: words, date: date, snapshot: made)
            return model.saveLog(recipe, title: recipe.name, draft: draft, editing: model.awaitsWords(recipe, at: date)?.id).saved
        }
        #expect(model.drink(negroni))
        let tap = try #require(model.drunkToday(negroni))
        #expect(model.awaitsWords(mojito, at: .now) == nil, "Another drink")
        #expect(model.awaitsWords(negroni, at: .now - 5 * 3600) == nil, "Another time")
        #expect(note(negroni, "With Lin"))
        #expect(model.logs.map(\.id) == [tap.id] && model.logs.first?.note == "With Lin" && model.logs.first?.snapshot?.servings == 2)

        // A second glass, though it is the same drink, and one that was noted without a word stays as it is.
        #expect(note(negroni) && note(negroni) && model.logs.count == 3)

        // A tap that failed to be written about still waits.
        #expect(model.drink(mojito))
        let waiting = try #require(model.awaitsWords(mojito, at: .now)?.id)
        struct Full: Error {}
        #expect(!model.saveLog(mojito, title: mojito.name, draft: LogDraft(note: "x"), editing: waiting) { throw Full() }.saved)
        #expect(model.awaitsWords(mojito, at: .now)?.id == waiting && model.logs.count == 4)
        model.takeBack(mojito)
        #expect(model.awaitsWords(mojito, at: .now) == nil && model.logs.count == 3)
    }

    @Test func buyingRemovesFromShoppingList() {
        let model = makeModel()
        model.addToShoppingList("campari", reason: "为了尼格罗尼")
        #expect(model.shopping.map(\.ingredient.id) == ["campari"])
        model.markBought(["campari"])
        #expect(model.shopping.isEmpty)
        #expect(model.pantry.owned.contains("campari"))
    }

    @Test func buyingSeveralAtOnce() {
        let model = makeModel()
        model.add(["gin"])
        model.setRunningLow(["gin"], true)
        model.addToShoppingList("campari")
        model.addToShoppingList("sweet_vermouth")
        model.addToShoppingList("gin", allowOwned: true)
        model.markBought(["campari", "sweet_vermouth", "gin"])
        #expect(model.shopping.isEmpty)
        #expect(model.pantry.owned == ["gin", "campari", "sweet_vermouth"])
        #expect(model.cabinet.allSatisfy { !$0.isRunningLow }, "restocked")
        #expect(model.menu.ready.contains { $0.recipe.id == "negroni" })
    }

    @Test func addingTwiceDoesNotDuplicate() {
        let model = makeModel()
        model.add(["gin"])
        model.add(["gin"])
        #expect(model.cabinet.count == 1)
    }

    @Test func customIngredientCountsAsItsParent() {
        let model = makeModel()
        let id = model.addCustomIngredient(name: "自家泡的青梅酒", kind: .spirit, parent: "gin")
        model.add([id])
        #expect(model.catalog[id]?.name == "自家泡的青梅酒")
        let negroni = model.catalog.recipe("negroni")!
        #expect(model.lines(for: negroni).first?.status == .have(id))
    }

    @Test func loggingAndDeleting() {
        let model = makeModel()
        let recipe = model.catalog.recipe("negroni")!
        let id = model.log(recipe, title: recipe.name, draft: .init(rating: 5, note: "  很好喝 ", tags: ["刚刚好"]))
        #expect(model.logs.first?.note == "很好喝")
        model.deleteLog(id)
        #expect(model.logs.isEmpty)
    }

    @Test func favoritesToggle() {
        let model = makeModel()
        model.toggleFavorite("negroni")
        #expect(model.isFavorite("negroni"))
        model.toggleFavorite("negroni")
        #expect(!model.isFavorite("negroni"))
    }

    @Test func editingTheCabinetKeepsWhatThePickerNeverShowed() {
        let model = makeModel()
        model.add(["gin", "campari"])
        let shown = model.pantry.owned
        // Something synced in while the picker was open.
        model.add(["tonic_water"])
        model.applyCabinetEdit(from: shown, to: ["gin", "lime_juice"])
        #expect(model.pantry.owned == ["gin", "lime_juice", "tonic_water"])
    }

    @Test func onboardingOverSyncedDataOnlyAdds() {
        let model = makeModel()
        model.add(["gin", "campari", "sweet_vermouth"])
        model.add(Set<IngredientID>(["vodka"]))
        #expect(model.pantry.owned == ["gin", "campari", "sweet_vermouth", "vodka"])
    }

    @Test func pickedBottlesAreMarkedAndRemovedTogether() {
        let model = makeModel()
        model.add(["gin", "campari", "sweet_vermouth", "vodka"])
        model.setRunningLow(["gin", "campari"], true)
        let low = Set(model.cabinet.filter { $0.isRunningLow }.map(\.id))
        #expect(low == ["gin", "campari"])
        model.setRunningLow(["gin", "campari"], false)
        #expect(model.cabinet.allSatisfy { !$0.isRunningLow })

        #expect(model.drinksLost(removing: ["campari"]) > 0, "negroni needs it")
        #expect(model.drinksLost(removing: []) == 0)
        model.remove(["campari", "vodka"])
        #expect(model.pantry.owned == ["gin", "sweet_vermouth"])
        #expect(!model.menu.ready.contains { $0.recipe.id == "negroni" })
    }

    @Test func togglingRunningLowFollowsWhatTheShelfShows() {
        let model = makeModel()
        model.addBottle("gin", brand: "品牌 A")
        model.addBottle("gin", brand: "品牌 B")
        // One brand running low: the shelf shows the gin as not running low, so a toggle marks both.
        model.setBottle(model.bottles(for: "gin")[0], state: 1)
        #expect(model.cabinet.first?.isRunningLow == false)
        model.toggleRunningLow("gin")
        let marked = model.bottles(for: "gin").map(\.isRunningLow)
        #expect(marked == [true, true])
        model.toggleRunningLow("gin")
        let unmarked = model.bottles(for: "gin").map(\.isRunningLow)
        #expect(unmarked == [false, false])
    }

    @Test func editingAnEntryKeepsItsPhoto() {
        let model = makeModel()
        let recipe = model.catalog.recipe("negroni")!
        let photo = UIImage(systemName: "wineglass")!.pngData()!
        let id = model.log(recipe, title: recipe.name, draft: .init(rating: 4, note: "第一次", photo: photo))
        model.log(recipe, title: recipe.name, draft: .init(rating: 5, note: "改了笔记", photo: model.fullPhoto(for: id)), editing: id)
        #expect(model.fullPhoto(for: id) == photo)
        #expect(model.logs.first?.note == "改了笔记")
        #expect(model.logs.first?.photo != nil, "list keeps a thumbnail")
    }
}

@MainActor
@Suite struct HomeBarModelTests {
    func model() -> AppModel { AppModel(container: Store.makeContainer(inMemory: true), publishesWidgetSnapshot: false) }
    @Test func brandsCoexistAndRemovingOneKeepsTheOther() {
        let m = model()
        m.addBottle("gin", brand: "品牌 A")
        m.addBottle("gin", brand: "品牌 B")
        m.addBottle("gin", brand: "品牌 A")
        #expect(m.bottles(for: "gin").count == 2)
        m.setBottle(m.bottles(for: "gin")[0], state: 1)
        #expect(m.pantry.contains("gin"))
        #expect(m.cabinet.first?.isRunningLow == false)
        m.setBottle(m.bottles(for: "gin")[0], state: 2)
        #expect(m.bottles(for: "gin").count == 1)
        #expect(m.pantry.contains("gin"))
        m.setBottle(m.bottles(for: "gin")[0], state: 2)
        #expect(!m.pantry.contains("gin"))
    }
    @Test func creationPagesFollowTheSameIndexAsThePrivateVolume() throws {
        let m = model()
        var first = try #require(m.catalog.recipe("negroni"))
        var second = try #require(m.catalog.recipe("mojito"))
        first.id = "personal_first"
        second.id = "personal_second"
        try m.savePersonalRecipe(first)
        try m.savePersonalRecipe(second)
        #expect(m.creationPage("negroni") == nil)
        #expect(m.creationPage("personal_unknown") == nil)
        for (number, recipe) in m.creations.enumerated() {
            #expect(m.creationPage(recipe.id) == number)
        }
        m.deletePersonalRecipe(first)
        #expect(m.creationPage(first.id) == nil)
        #expect(m.creationPage(second.id) == 0)
    }

    @Test func editingOrDeletingPersonalVersionNeverChangesHistoricalRecipe() throws {
        let m = model()
        var version = try #require(m.catalog.recipe("negroni"))
        version.id = "personal_test"; version.versionName = "我的偏苦版"
        version.items[0] = RecipeItem("gin", Amount(40, .ml))
        try m.savePersonalRecipe(version)
        let snapshot = m.snapshot(of: version, servings: 2)
        let id = m.log(version, title: version.name, draft: .init(rating: 5, snapshot: snapshot))
        version.items[0] = RecipeItem("gin", Amount(20, .ml))
        try m.savePersonalRecipe(version)
        #expect(m.preferredRecipe(for: "negroni")?.id == version.id)
        #expect(m.logs.first?.snapshot?.recipe.items[0].amount.value == 40)
        m.deletePersonalRecipe(version)
        m.log(nil, title: "仍然保留", draft: .init(note: "只改笔记"), editing: id)
        #expect(m.logs.first?.snapshot == snapshot)
        #expect(m.preferredRecipe(for: "negroni")?.id == "negroni")
    }
    @Test func editingLegacyLogDoesNotInventSnapshot() throws {
        let m = model(); let recipe = try #require(m.catalog.recipe("negroni"))
        let id = m.log(recipe, title: recipe.name, draft: .init())
        m.log(recipe, title: recipe.name, draft: .init(snapshot: m.snapshot(of: recipe)), editing: id)
        #expect(m.logs.first?.snapshot == nil)
    }
    @Test func aSnapshotRewrittenElsewhereIsReadAgain() throws {
        let container = Store.makeContainer(inMemory: true)
        let m = AppModel(container: container, publishesWidgetSnapshot: false)
        let negroni = try #require(m.catalog.recipe("negroni")), daiquiri = try #require(m.catalog.recipe("daiquiri"))
        m.log(negroni, title: negroni.name, draft: .init(snapshot: m.snapshot(of: negroni)))
        // Synced from another device: the decoded copy must not outlive the bytes it came from.
        let stored = try #require(try container.mainContext.fetch(FetchDescriptor<StoredLog>()).first)
        stored.recipeSnapshot = try JSONEncoder().encode(m.snapshot(of: daiquiri))
        try container.mainContext.save()
        m.reload()
        #expect(m.logs.first?.snapshot?.recipe.id == "daiquiri")
    }
}

import SwiftData

@MainActor
@Suite struct PersistenceTests {
    @Test func diskStoreReopensWithVersionsBrandsAndRecipeSnapshot() throws {
        let directory = URL.temporaryDirectory.appending(path: "xiaojiudan-store-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        let config = ModelConfiguration(schema: Store.schema, url: url, cloudKitDatabase: .none)
        let first = try ModelContainer(for: Store.schema, configurations: config)
        let model = AppModel(container: first, publishesWidgetSnapshot: false)
        model.addBottle("gin", brand: "Test Gin")
        var recipe = try #require(model.catalog.recipe("negroni"))
        recipe.id = "personal_disk_test"; recipe.versionName = "磁盘测试版"
        try model.savePersonalRecipe(recipe)
        let snapshot = model.snapshot(of: recipe, servings: 2)
        model.log(recipe, title: recipe.name, draft: .init(rating: 5, snapshot: snapshot))
        let second = try ModelContainer(for: Store.schema, configurations: config)
        let reopened = AppModel(container: second, publishesWidgetSnapshot: false)
        #expect(reopened.preferredRecipe(for: "negroni")?.id == recipe.id)
        #expect(reopened.bottles(for: "gin").first?.brand == "Test Gin")
        #expect(reopened.logs.first?.snapshot == snapshot)
    }
}
