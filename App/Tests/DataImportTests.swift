import Catalog
import Foundation
import SwiftData
import Testing
import UIKit
@testable import Xiaojiudan

@MainActor
@Suite(.serialized) struct DataImportTests {
    private func source() throws -> ModelContainer {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        let custom = model.addCustomIngredient(name: "家里的金酒", kind: .spirit, parent: "gin")
        model.addBottle(custom, brand: "House")
        model.addBottle("gin", brand: "Dry")
        model.addToShoppingList("lime_juice", reason: ShoppingReason.forRecipe(try #require(model.catalog.recipe("daiquiri"))).stored)
        model.toggleFavorite("negroni")
        var recipe = try #require(model.catalog.recipe("negroni"))
        recipe.id = "personal_restore_test"
        recipe.versionName = "我的测试版"
        try model.savePersonalRecipe(recipe)
        let photo = try #require(UIImage(systemName: "wineglass")?.pngData())
        model.log(recipe, title: recipe.name, draft: .init(rating: 5, note: "偏苦", photo: photo, snapshot: model.snapshot(of: recipe, servings: 2)))
        model.log(nil, title: "外面的一杯", draft: .init(note: "没照片"))
        return container
    }

    private func export(_ container: ModelContainer, zipped: Bool = true) throws -> URL {
        let root = DataExport.directory.appending(path: UUID().uuidString)
        let folder = try DataExport.writeFolder(into: root, from: container, names: [:], app: "Menulet", now: .now) { _ in }
        return try zipped ? DataExport.zipped(folder) : folder.appending(path: "data.json")
    }

    @Test func roundTripRestoresEveryTablePhotoAndSnapshotOnce() throws {
        let source = try source(), url = try export(source)
        defer { DataExport.clear() }
        let prepared = try DataImport.read(url)
        defer { prepared.discard() }
        let target = Store.makeContainer(inMemory: true)
        let first = try DataImport.merge(prepared, into: target.mainContext)
        #expect(first == .init(cabinet: 2, ingredients: 1, shopping: 1, favorites: 1, recipes: 1, preferences: 1, journal: 2, photos: 1))
        #expect(try DataImport.merge(prepared, into: target.mainContext).total == 0)
        let restored = AppModel(container: target, publishesWidgetSnapshot: false)
        #expect(restored.logs.count == 2)
        let log = try #require(restored.logs.first { $0.snapshot != nil })
        #expect(log.snapshot?.servings == 2)
        #expect(log.snapshot?.baseline?.recipe.id == "negroni")
        #expect(restored.fullPhoto(for: log.id) != nil)
        #expect(log.photo != nil)
        #expect(restored.preferredVersions["negroni"] == "personal_restore_test")
        #expect(restored.cabinet.first { $0.ingredient.id.isCustom }?.brand == "House")
        let originalReason = try #require(try source.mainContext.fetch(FetchDescriptor<StoredShoppingItem>()).first?.reason)
        let storedReason = try #require(try target.mainContext.fetch(FetchDescriptor<StoredShoppingItem>()).first?.reason)
        #expect(storedReason == originalReason, "Restoration preserves the stored identity, not an exported display string")
        #expect(restored.shopping.first?.storedReason == originalReason)
        #expect(L10n.$override.withValue("en") { restored.shopping.first?.reason } == "For Daiquiri")
    }

    @Test func oldSchemaOneWithoutRawLabelsStillImportsAndJSONWarnsAboutPhotos() throws {
        let url = try export(source(), zipped: false)
        defer { DataExport.clear() }
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json["shoppingList"] = (json["shoppingList"] as? [[String: Any]])?.map { row in var row = row; row.removeValue(forKey: "storedReason"); return row }
        json["journal"] = (json["journal"] as? [[String: Any]])?.map { row in var row = row; row.removeValue(forKey: "storedTags"); return row }
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        let prepared = try DataImport.read(url)
        defer { prepared.discard() }
        #expect(prepared.missingPhotos == 1)
        #expect(prepared.photos.isEmpty)
        let target = Store.makeContainer(inMemory: true)
        #expect(try DataImport.merge(prepared, into: target.mainContext).journal == 2)
        #expect(try target.mainContext.fetch(FetchDescriptor<StoredShoppingItem>()).first?.reason != nil)
    }

    @Test func localJournalAndCabinetAreKeptAndOnlyNewerRecipesReplace() throws {
        let source = try source(), url = try export(source)
        defer { DataExport.clear() }
        let prepared = try DataImport.read(url)
        defer { prepared.discard() }
        let target = Store.makeContainer(inMemory: true)
        _ = try DataImport.merge(prepared, into: target.mainContext)
        let context = target.mainContext
        let log = try #require(try context.fetch(FetchDescriptor<StoredLog>()).first)
        log.note = "本机后来写的"
        let bottle = try #require(try context.fetch(FetchDescriptor<StoredItem>()).first)
        bottle.isRunningLow = true
        let recipe = try #require(try context.fetch(FetchDescriptor<StoredRecipe>()).first)
        let originalPayload = recipe.payload
        recipe.modifiedAt = .now.addingTimeInterval(600)
        recipe.payload = Data("local-newer".utf8)
        try context.save()
        #expect(try DataImport.merge(prepared, into: context).total == 0)
        #expect(log.note == "本机后来写的")
        #expect(bottle.isRunningLow)
        #expect(recipe.payload == Data("local-newer".utf8))
        recipe.modifiedAt = .distantPast
        try context.save()
        #expect(try DataImport.merge(prepared, into: context).recipes == 1)
        #expect(recipe.payload == originalPayload)
    }

    @Test func completeZIPFillsPhotosAfterJSONRestoreWithoutChangingLocalNotes() throws {
        let source = try source()
        let json = try DataImport.read(export(source, zipped: false))
        let zip = try DataImport.read(export(source))
        defer { json.discard(); zip.discard(); DataExport.clear() }
        let target = Store.makeContainer(inMemory: true), context = target.mainContext
        _ = try DataImport.merge(json, into: context)
        let photoID = try #require(zip.photos.first)
        let log = try #require(try context.fetch(FetchDescriptor<StoredLog>()).first { $0.identifier == photoID })
        #expect(log.photo == nil)
        log.note = "恢复后补写的笔记"
        try context.save()
        let completed = try DataImport.merge(zip, into: context)
        #expect(completed.photos == 1)
        #expect(log.photo != nil)
        #expect(log.thumbnail != nil)
        #expect(log.note == "恢复后补写的笔记")
        #expect(try DataImport.merge(zip, into: context).total == 0)
        let replacement = Data("local-photo".utf8)
        log.photo = replacement
        try context.save()
        #expect(try DataImport.merge(zip, into: context).total == 0)
        #expect(log.photo == replacement)
    }

    @Test func failedSaveRollsBackTheWholeImportAndKeepsExistingData() throws {
        let url = try export(source())
        defer { DataExport.clear() }
        let prepared = try DataImport.read(url)
        defer { prepared.discard() }
        let target = Store.makeContainer(inMemory: true), context = target.mainContext
        context.insert(StoredFavorite(recipeID: "martini"))
        try context.save()
        #expect(throws: CocoaError.self) {
            try DataImport.merge(prepared, into: context, persist: { throw CocoaError(.fileWriteOutOfSpace) })
        }
        #expect(try context.fetch(FetchDescriptor<StoredLog>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<StoredRecipe>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<StoredItem>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<StoredFavorite>()).map(\.recipeID) == ["martini"])
        #expect(!context.hasChanges)
    }

    @Test func invalidBackupDoesNotProduceAnImport() throws {
        let url = try export(source(), zipped: false)
        defer { DataExport.clear() }
        let original = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var future = original
        future["schemaVersion"] = 999
        try JSONSerialization.data(withJSONObject: future).write(to: url)
        #expect(throws: DataImport.Failure.self) { try DataImport.read(url) }
        var traversal = original
        var logs = try #require(traversal["journal"] as? [[String: Any]])
        logs[0]["photo"] = "../../outside.jpg"
        traversal["journal"] = logs
        try JSONSerialization.data(withJSONObject: traversal).write(to: url)
        #expect(throws: DataImport.Failure.self) { try DataImport.read(url) }
        var duplicated = original
        duplicated["journal"] = logs + logs
        try JSONSerialization.data(withJSONObject: duplicated).write(to: url)
        #expect(throws: DataImport.Failure.self) { try DataImport.read(url) }
    }

    @Test func rejectsDeepIngredientAncestryBeforeItBecomesPersistent() throws {
        let url = try export(Store.makeContainer(inMemory: true), zipped: false)
        defer { DataExport.clear() }
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json["customIngredients"] = (0..<40).map { index -> [String: Any] in
            ["id": "custom_chain_\(index)", "name": "Ingredient \(index)", "kind": "spirit",
             "parent": index == 39 ? "gin" : "custom_chain_\(index + 1)", "createdAt": "2026-10-12T00:00:00Z"]
        }
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        #expect(throws: DataImport.Failure.self) { try DataImport.read(url) }
        #expect(throws: DataImport.Failure.self) { try DataImport.validateParents(["custom_a": "custom_b", "custom_b": "custom_a"]) }
    }
}
