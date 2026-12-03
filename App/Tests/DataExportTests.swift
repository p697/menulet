import Catalog
import Foundation
import Screens
import SwiftData
import Synchronization
import Testing
import UIKit
@testable import Xiaojiudan

@MainActor
@Suite(.serialized) struct DataExportTests {
    /// A store with a bit of everything: two bottles, a list item, a favourite, a recipe of their own and two entries,
    /// one with a photo.
    private func filledStore() throws -> (ModelContainer, photo: Data) {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        model.addBottle("gin", brand: "Test Gin")
        model.add(["campari"])
        model.addToShoppingList("sweet_vermouth", reason: "为了尼格罗尼")
        model.toggleFavorite("negroni")
        var recipe = try #require(model.catalog.recipe("negroni"))
        recipe.id = "personal_export_test"
        recipe.versionName = "我的版本"
        recipe.items[0] = RecipeItem("gin", Amount(40, .ml))
        try model.savePersonalRecipe(recipe)
        let photo = try #require(UIImage(systemName: "wineglass")?.pngData())
        model.log(recipe, title: recipe.name, draft: .init(rating: 5, note: "好喝", photo: photo, snapshot: model.snapshot(of: recipe, servings: 2)))
        model.log(nil, title: "楼下小酒馆的特调", draft: .init(note: "没拍照"))
        return (container, photo)
    }

    private var root: URL { DataExport.directory.appending(path: UUID().uuidString) }

    @Test func archiveHoldsEverythingTheUserMade() throws {
        let (container, photo) = try filledStore()
        let folder = try DataExport.writeFolder(into: root, from: container, names: ["gin": "金酒"], app: "Menulet test", now: .now) { _ in }
        defer { DataExport.clear() }
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: "data.json"))) as? [String: Any])
        #expect(json["schemaVersion"] as? Int == DataExport.schemaVersion)
        let cabinet = try #require(json["cabinet"] as? [[String: Any]])
        #expect(Set(cabinet.compactMap { $0["ingredient"] as? String }) == ["gin", "campari"])
        #expect(cabinet.first { $0["ingredient"] as? String == "gin" }?["brand"] as? String == "Test Gin")
        #expect(cabinet.first { $0["ingredient"] as? String == "gin" }?["name"] as? String == "金酒")
        #expect((json["shoppingList"] as? [[String: Any]])?.first?["reason"] as? String == "为了尼格罗尼")
        #expect((json["favorites"] as? [[String: Any]])?.first?["recipe"] as? String == "negroni")
        let recipes = try #require(json["personalRecipes"] as? [[String: Any]])
        #expect((recipes.first?["recipe"] as? [String: Any])?["versionName"] as? String == "我的版本")
        let journal = try #require(json["journal"] as? [[String: Any]])
        #expect(journal.count == 2)
        let withPhoto = try #require(journal.first { $0["photo"] != nil })
        let path = try #require(withPhoto["photo"] as? String)
        #expect(try Data(contentsOf: folder.appending(path: path)) == photo)
        let snapshot = try #require(withPhoto["recipeSnapshot"] as? [String: Any])
        #expect(snapshot["servings"] as? Int == 2)
        #expect(journal.first { $0["title"] as? String == "楼下小酒馆的特调" }?["photo"] == nil)

        let zip = try DataExport.zipped(folder)
        #expect(try Data(contentsOf: zip).prefix(2) == Data("PK".utf8))
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func exportReportsProgressToTheEnd() async throws {
        let (container, _) = try filledStore()
        let seen = Mutex<[Double]>([])
        let zip = try await DataExport.archive(from: container, names: [:], app: "Menulet test") { value in seen.withLock { $0.append(value) } }
        defer { DataExport.clear() }
        #expect(FileManager.default.fileExists(atPath: zip.path))
        let values = seen.withLock { $0 }
        #expect(values.last == 1)
        #expect(values == values.sorted())
    }

    @Test func anEmptyStoreStillExports() throws {
        let folder = try DataExport.writeFolder(into: root, from: Store.makeContainer(inMemory: true), names: [:], app: "Menulet test", now: .now) { _ in }
        defer { DataExport.clear() }
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: "data.json"))) as? [String: Any])
        #expect((json["journal"] as? [Any])?.isEmpty == true)
    }

    /// Two exports at once (a page left and opened again) each keep their own folder.
    @Test func exportsDoNotTouchEachOther() async throws {
        let (container, _) = try filledStore()
        defer { DataExport.clear() }
        async let first = DataExport.archive(from: container, names: [:], app: "Menulet test") { _ in }
        async let second = DataExport.archive(from: container, names: [:], app: "Menulet test") { _ in }
        let zips = try await [first, second]
        #expect(zips[0] != zips[1])
        #expect(zips.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        // Handing one over and letting it go leaves the other.
        DataExport.discard(zips[0])
        #expect(!FileManager.default.fileExists(atPath: zips[0].deletingLastPathComponent().path))
        #expect(FileManager.default.fileExists(atPath: zips[1].path))
    }

    /// A cancelled export leaves nothing behind.
    @Test func aCancelledExportTakesItsFolderWithIt() async throws {
        let (container, _) = try filledStore()
        DataExport.clear()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await DataExport.archive(from: container, names: [:], app: "Menulet test") { _ in }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        let left = (try? FileManager.default.contentsOfDirectory(atPath: DataExport.directory.path)) ?? []
        #expect(left.isEmpty)
    }

    /// Rows that sync duplicated go out once, as the app shows them.
    @Test func duplicatedRowsGoOutOnce() throws {
        let (container, _) = try filledStore()
        let context = container.mainContext
        let entry = try #require(try context.fetch(FetchDescriptor<StoredLog>()).first)
        context.insert(StoredLog(identifier: entry.identifier, recipeID: entry.recipeID, title: entry.title, date: entry.date))
        context.insert(StoredShoppingItem(ingredientID: "sweet_vermouth", reason: "为了尼格罗尼"))
        try context.save()
        let folder = try DataExport.writeFolder(into: root, from: container, names: [:], app: "Menulet test", now: .now) { _ in }
        defer { DataExport.clear() }
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: "data.json"))) as? [String: Any])
        #expect((json["journal"] as? [Any])?.count == 2)
        #expect((json["shoppingList"] as? [Any])?.count == 1)
    }
}

@MainActor
@Suite struct StoreModeTests {
    /// How the store opened is what Settings says, before asking iCloud anything.
    @Test func settingsSayHowTheStoreOpened() async {
        #expect(await SettingsContainer.checkICloud(store: .localOnly) == .localOnly)
        #expect(await SettingsContainer.checkICloud(store: .unsaved) == .unsaved)
        // iCloud may be reached again on a later launch and carry an erase to every device, so it says so.
        #expect(SettingsScreen.Sync.localOnly.resetWarning == SettingsScreen.Sync.on.resetWarning)
    }
}
