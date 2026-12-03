import Catalog
import Foundation
import Screens
import SwiftData
import Testing
@testable import Xiaojiudan

@MainActor
@Suite struct SavedLabelsPersistenceTests {
    @Test func diskStoreKeepsStructuredReasonsAndTagIdentity() throws {
        let directory = URL.temporaryDirectory.appending(path: "menulet-label-store-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = ModelConfiguration(schema: Store.schema, url: directory.appending(path: "test.store"), cloudKitDatabase: .none)
        let first = try ModelContainer(for: Store.schema, configurations: config)
        let model = AppModel(container: first, publishesWidgetSnapshot: false)
        let recipe = try #require(model.catalog.recipe("negroni"))
        model.addToShoppingList("gin", reason: ShoppingReason.forRecipe(recipe).stored)
        let literal = JournalTag.custom("Just right").stored
        model.log(recipe, title: "My evening", draft: .init(tags: [JournalTag.preset(.justRight).stored, literal]))
        // A legacy row received from an older device remains readable without a schema or launch-time write migration.
        first.mainContext.insert(StoredShoppingItem(ingredientID: "campari", reason: "为了尼格罗尼"))
        try first.mainContext.save()
        let second = try ModelContainer(for: Store.schema, configurations: config)
        let reopened = AppModel(container: second, publishesWidgetSnapshot: false)
        #expect(L10n.$override.withValue("en") { reopened.shopping.map(\.reason) } == ["For Negroni", "For Negroni"])
        #expect(L10n.$override.withValue("zh-Hans") { reopened.logs.first?.tags } == ["刚刚好", "Just right"])
        let old = try #require(try second.mainContext.fetch(FetchDescriptor<StoredShoppingItem>()).first { $0.ingredientID == "campari" })
        #expect(old.reason == "为了尼格罗尼", "Reading did not write back or mutate the CloudKit record")
    }

    @Test func explicitShoppingReasonUpdatesDoNotReplaceOtherRows() throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        model.addToShoppingList("gin", reason: "Friends · 100 ml")
        model.addToShoppingList("gin", reason: "Friends · 200 ml")
        #expect(model.shopping.first?.reason == "Friends · 100 ml")
        model.addToShoppingList("gin", reason: "Friends · 200 ml", updatingReason: true)
        #expect(model.shopping.count == 1)
        #expect(model.shopping.first?.reason == "Friends · 200 ml")
    }

    @Test func exportsShowReadableReasonsAndTags() throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        let recipe = try #require(model.catalog.recipe("negroni"))
        let reason = ShoppingReason.forRecipe(recipe).stored
        let storedTags = [JournalTag.preset(.makeAgain).stored, JournalTag.custom("我的备注").stored]
        model.addToShoppingList("gin", reason: reason)
        model.log(recipe, title: "My evening", draft: .init(tags: storedTags))
        let directory = URL.temporaryDirectory.appending(path: "menulet-label-export-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let folder = try L10n.$override.withValue("en") {
            try DataExport.writeFolder(into: directory, from: container, names: [:], app: "test", now: .now) { _ in }
        }
        let data = try Data(contentsOf: folder.appending(path: "data.json"))
        let archive = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let shopping = try #require((archive["shoppingList"] as? [[String: Any]])?.first)
        let journal = try #require((archive["journal"] as? [[String: Any]])?.first)
        let readableReason = try #require(shopping["reason"] as? String)
        #expect(readableReason == "For Negroni")
        let tags = try #require(journal["tags"] as? [String])
        #expect(tags == [L10n.translations(for: "en")["下次还调"]!, "我的备注"])
        #expect(tags.allSatisfy { !$0.hasPrefix("menulet:tag:") })
        #expect(!readableReason.hasPrefix("menulet:reason:"))
        // Schema 1 keeps readable fields and adds optional raw fields for lossless restoration.
        #expect(shopping["storedReason"] as? String == reason)
        #expect(journal["storedTags"] as? [String] == storedTags)
        let prepared = try DataImport.read(folder.appending(path: "data.json"))
        defer { prepared.discard() }
        let target = Store.makeContainer(inMemory: true)
        _ = try DataImport.merge(prepared, into: target.mainContext)
        #expect(try target.mainContext.fetch(FetchDescriptor<StoredShoppingItem>()).first?.reason == reason)
        #expect(try target.mainContext.fetch(FetchDescriptor<StoredLog>()).first?.tags == storedTags)
        let restored = AppModel(container: target, publishesWidgetSnapshot: false)
        #expect(L10n.$override.withValue("zh-Hans") { restored.logs.first?.tags } == ["下次还调", "我的备注"])
    }

    private enum SaveFailure: Error { case diskUnavailable }

    @Test func failedLogSavePreservesDraftAndOtherPendingWorkWithoutLeavingGhostEntries() throws {
        let container = Store.makeContainer(inMemory: true)
        let model = AppModel(container: container, publishesWidgetSnapshot: false)
        let recipe = try #require(model.catalog.recipe("negroni"))
        container.mainContext.insert(StoredShoppingItem(ingredientID: "gin", reason: "Other pending work"))
        let failed = model.saveLog(recipe, title: "Retry me", draft: .init(note: "Draft"), persist: { throw SaveFailure.diskUnavailable })
        #expect(!failed.saved)
        #expect(model.logs.isEmpty)
        try container.mainContext.save()
        #expect(try container.mainContext.fetch(FetchDescriptor<StoredLog>()).isEmpty)
        #expect(try container.mainContext.fetch(FetchDescriptor<StoredShoppingItem>()).count == 1)
        let retried = model.saveLog(recipe, title: "Retry me", draft: .init(note: "Draft"))
        #expect(retried.saved)
        #expect(model.logs.count == 1)
        let edit = model.saveLog(recipe, title: "Should not replace", draft: .init(note: "Changed"), editing: retried.id,
                                persist: { throw SaveFailure.diskUnavailable })
        #expect(!edit.saved)
        #expect(model.logs.first?.title == "Retry me")
        let stored = try #require(try container.mainContext.fetch(FetchDescriptor<StoredLog>()).first)
        #expect(stored.title == "Retry me")
        #expect(stored.note == "Draft")
    }
}
