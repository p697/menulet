import Catalog
import Foundation
import Screens
import SwiftData
import Testing
@testable import Xiaojiudan

@MainActor @Suite struct DrinkMenuStoreTests {
    enum Failure: Error { case disk }

    @Test func saveReloadCopyAndDeleteKeepRecipesAndCabinet() throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        model.add(["gin"])
        var menu = DrinkMenu(title: "Team night")
        menu.selectedPosterStyle = .cellar
        menu.add(try #require(model.catalog.recipe("negroni")), catalog: model.catalog)
        menu.designOptions.caption = "At home"
        menu.designOptions.artStyle = .watercolor
        menu.designOptions.pageCount = 1
        menu.designOptions.textScale = 1.15
        menu.designOptions.spacing = 1.1
        menu.designOptions.showsStrength = true
        menu.designOptions.stickers = [.init(asset: "orange", page: 0, x: 0.2, y: 0.8)]
        menu.designOptions.text[menu.drinks[0].id.uuidString] = .init(name: "House Negroni", note: "")
        try model.saveDrinkMenu(menu)
        let reloaded = AppModel(container: container, publishesWidgetSnapshot: false)
        #expect(reloaded.drinkMenus.first?.drinks == menu.drinks)
        #expect(reloaded.drinkMenus.first?.selectedPosterStyle == .cellar)
        #expect(reloaded.drinkMenus.first?.design == menu.design)
        #expect(reloaded.hasUserData)
        try reloaded.saveDrinkMenu(menu.duplicate())
        try reloaded.deleteDrinkMenu(menu.id)
        #expect(reloaded.drinkMenus.count == 1)
        #expect(reloaded.pantry.owned == ["gin"])
        #expect(reloaded.catalog.recipe("negroni") != nil)
        reloaded.deleteEverything()
        #expect(reloaded.drinkMenus.isEmpty)
    }

    @Test func existingDiskStoreGainsMenuTableWithoutLosingCabinet() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        try autoreleasepool {
            let previous = Schema([StoredItem.self, StoredCustomIngredient.self, StoredShoppingItem.self, StoredFavorite.self,
                                   StoredLog.self, StoredRecipe.self, StoredRecipePreference.self])
            let container = try ModelContainer(for: previous, configurations: ModelConfiguration(schema: previous, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(StoredItem(ingredientID: "gin"))
            try container.mainContext.save()
        }
        try autoreleasepool {
            let container = try ModelContainer(for: Store.schema, configurations: ModelConfiguration(schema: Store.schema, url: url, cloudKitDatabase: .none))
            let model = AppModel(container: container, publishesWidgetSnapshot: false)
            #expect(model.pantry.owned == ["gin"])
            try model.saveDrinkMenu(DrinkMenu(title: "On disk"))
        }
        let reopened = try ModelContainer(for: Store.schema, configurations: ModelConfiguration(schema: Store.schema, url: url, cloudKitDatabase: .none))
        let model = AppModel(container: reopened, publishesWidgetSnapshot: false)
        #expect(model.drinkMenus.first?.title == "On disk")
        #expect(model.pantry.owned == ["gin"])
    }

    @Test func failedSaveKeepsThePreviousMenuAndUnrelatedPendingWrites() throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        var menu = DrinkMenu(title: "Original")
        try model.saveDrinkMenu(menu)
        container.mainContext.insert(StoredFavorite(recipeID: "negroni"))
        menu.title = "Failed edit"
        #expect(throws: Failure.self) { try model.saveDrinkMenu(menu, persist: { throw Failure.disk }) }
        try container.mainContext.save()
        model.reload()
        #expect(model.drinkMenus.first?.title == "Original")
        #expect(model.favorites.contains("negroni"))
    }

    @Test func backupRestoresMenusAndABVAndAcceptsLegacyArchives() throws {
        let source = Store.makeContainer(inMemory: true)
        let model = AppModel(container: source, publishesWidgetSnapshot: false)
        let ingredient = model.addCustomIngredient(name: "My cordial", kind: .liqueur, parent: nil, abv: 0.18)
        var recipe = try #require(model.catalog.recipe("negroni")).personalVersion(basedOn: "House")
        recipe.items = [RecipeItem(ingredient, Amount(50, .ml))]
        try model.savePersonalRecipe(recipe)
        var menu = DrinkMenu(title: "Backup menu"); menu.add(recipe, catalog: model.catalog)
        menu.selectedPosterStyle = .gilded
        menu.selectedPaper = .kraft
        menu.designOptions.caption = "Backup caption"
        menu.designOptions.artStyle = .watercolor
        menu.designOptions.longImage = true
        menu.designOptions.textScale = 1.1
        menu.designOptions.stickers = []
        menu.ingredients = [try #require(model.catalog[ingredient])]; menu.usesIngredients = true
        try model.saveDrinkMenu(menu)
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try DataExport.writeFolder(into: root, from: source, names: [:], app: "Test", now: .now, progress: { _ in })
        let url = folder.appending(path: "data.json")
        let prepared = try DataImport.read(url); defer { prepared.discard() }
        let target = Store.makeContainer(inMemory: true)
        #expect(try DataImport.merge(prepared, into: target.mainContext).menus == 1)
        #expect(try DataImport.merge(prepared, into: target.mainContext).menus == 0)
        let restored = AppModel(container: target, publishesWidgetSnapshot: false)
        #expect(restored.drinkMenus.first?.drinks == menu.drinks)
        #expect(restored.drinkMenus.first?.selectedPosterStyle == .gilded)
        #expect(restored.drinkMenus.first?.selectedPaper == .kraft)
        #expect(restored.drinkMenus.first?.design == menu.design)
        #expect(restored.catalog[ingredient]?.abv == 0.18)
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json.removeValue(forKey: "drinkMenus")
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        let old = try DataImport.read(url); defer { old.discard() }
        #expect(old.counts.menus == 0)
    }
}
