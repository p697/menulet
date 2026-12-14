import Catalog
import Foundation
import SwiftData
import Testing
@testable import Xiaojiudan

@MainActor @Suite struct DefaultDrinkMenuTests {
    enum Failure: Error { case disk }
    private func model(_ container: ModelContainer) -> AppModel { AppModel(container: container, publishesWidgetSnapshot: false) }

    @Test func curatedMenusAreCompleteEditableSnapshotsInThePromisedOrder() throws {
        let container = Store.makeContainer(inMemory: true), model = model(container)
        try model.addDefaultDrinkMenus()
        #expect(DrinkMenu.sorted(model.drinkMenus).map(\.id) == DefaultDrinkMenus.allCases.map(\.id))
        #expect(!model.hasUserData, "Samples must not skip first-run onboarding")
        #expect(model.pantry.owned.isEmpty)
        for preset in DefaultDrinkMenus.allCases {
            let menu = try #require(model.drinkMenus.first { $0.id == preset.id })
            #expect(menu.drinks.map { $0.snapshot.recipe.id } == preset.recipeIDs)
            #expect(menu.drinks.count == (preset == .zeroProof ? 6 : preset == .afterDinner ? 4 : 5) && menu.isValid && !menu.isArchived && !menu.isPinned)
            #expect(!menu.subtitle.isEmpty)
            #expect(menu.drinks.allSatisfy { !$0.snapshot.ingredients.isEmpty })
        }
        var menu = try #require(model.drinkMenus.first { $0.id == DefaultDrinkMenus.afternoon.id })
        menu.title = "My gathering"; menu.drinks.removeLast(); menu.style = .chalkboard; menu.isArchived = true
        try model.saveDrinkMenu(menu)
        try model.addDefaultDrinkMenus()
        let reloaded = self.model(container)
        #expect(reloaded.hasUserData)
        #expect(reloaded.drinkMenus.first { $0.id == menu.id }?.title == "My gathering")
        #expect(reloaded.drinkMenus.first { $0.id == menu.id }?.drinks.count == 4)
        #expect(reloaded.drinkMenus.first { $0.id == menu.id }?.isArchived == true)
        try reloaded.saveDrinkMenu(menu.duplicate())
        try reloaded.deleteDrinkMenu(menu.id)
        #expect(reloaded.drinkMenus.count == 3, "Deleting a default leaves its user-created copy intact")
    }

    @Test func upgradeAddsDefaultsOnceWithoutChangingExistingMenusOrCabinet() throws {
        let container = Store.makeContainer(inMemory: true), model = model(container)
        let personal = DrinkMenu(title: "Already here")
        try model.saveDrinkMenu(personal); model.add(["gin"])
        try model.addDefaultDrinkMenus(); try model.addDefaultDrinkMenus()
        #expect(model.drinkMenus.count == 4 && model.pantry.owned == ["gin"])
        #expect(DrinkMenu.sorted(model.drinkMenus).first?.id == personal.id)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<StoredDrinkMenu>()) == 4)
    }

    @Test func deletionAndClearAllStayDeletedWhenTheDiskStoreReopens() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "defaults.store")
        func open() throws -> ModelContainer {
            try ModelContainer(for: Store.schema, configurations: ModelConfiguration(schema: Store.schema, url: url, cloudKitDatabase: .none))
        }
        try autoreleasepool {
            let model = model(try open())
            try model.addDefaultDrinkMenus(); try model.deleteDrinkMenu(DefaultDrinkMenus.afterDinner.id)
        }
        try autoreleasepool {
            let model = model(try open())
            try model.addDefaultDrinkMenus()
            #expect(Set(model.drinkMenus.map(\.id)) == [DefaultDrinkMenus.afternoon.id, DefaultDrinkMenus.zeroProof.id])
            for menu in model.drinkMenus { try model.deleteDrinkMenu(menu.id) }
        }
        try autoreleasepool {
            let model = model(try open())
            try model.addDefaultDrinkMenus(); #expect(model.drinkMenus.isEmpty)
            model.deleteEverything()
        }
        let reopened = model(try open())
        try reopened.addDefaultDrinkMenus(); #expect(reopened.drinkMenus.isEmpty)
    }

    @Test func clearAllBeforeInitializationDoesNotRepopulateDefaults() throws {
        let container = Store.makeContainer(inMemory: true), model = model(container)
        model.deleteEverything(); try model.addDefaultDrinkMenus()
        #expect(model.drinkMenus.isEmpty && !model.hasUserData)
        #expect(try container.mainContext.fetch(FetchDescriptor<StoredDrinkMenu>()).allSatisfy(\.isDefaultDeletion))
    }

    @Test func lateInitialCopiesCannotReplaceEditsOrResurrectDeletions() throws {
        let container = Store.makeContainer(inMemory: true), model = model(container)
        try model.addDefaultDrinkMenus()
        var edited = try #require(model.drinkMenus.first { $0.id == DefaultDrinkMenus.afternoon.id })
        edited.title = "Edited on another device"; try model.saveDrinkMenu(edited)
        for preset in DefaultDrinkMenus.allCases {
            let initial = try #require(preset.make(catalog: .shared, now: .now.addingTimeInterval(60_000)))
            container.mainContext.insert(StoredDrinkMenu(identifier: initial.id, payload: try JSONEncoder().encode(initial), modifiedAt: initial.modifiedAt))
        }
        try container.mainContext.save(); model.reload()
        #expect(model.drinkMenus.count == 3)
        #expect(model.drinkMenus.first { $0.id == edited.id }?.title == edited.title)
        try model.deleteDrinkMenu(DefaultDrinkMenus.afterDinner.id)
        let late = try #require(DefaultDrinkMenus.afterDinner.make(catalog: .shared))
        container.mainContext.insert(StoredDrinkMenu(identifier: late.id, payload: try JSONEncoder().encode(late), modifiedAt: .now.addingTimeInterval(60_000)))
        try container.mainContext.save(); model.reload(); try model.addDefaultDrinkMenus()
        #expect(model.drinkMenus.count == 2)
        #expect(throws: CocoaError.self) { try model.saveDrinkMenu(late) }
    }

    @Test func failedInitializationAndDeletionPreservePendingUserWorkAndCanRetry() throws {
        let container = Store.makeContainer(inMemory: true), model = model(container)
        container.mainContext.insert(StoredFavorite(recipeID: "negroni"))
        #expect(throws: Failure.self) { try model.addDefaultDrinkMenus(persist: { throw Failure.disk }) }
        try container.mainContext.save(); model.reload()
        #expect(model.drinkMenus.isEmpty && model.favorites == ["negroni"])
        try model.addDefaultDrinkMenus()
        #expect(throws: Failure.self) { try model.deleteDrinkMenu(DefaultDrinkMenus.afternoon.id, persist: { throw Failure.disk }) }
        try container.mainContext.save(); model.reload()
        #expect(model.drinkMenus.count == 3)
        try model.deleteDrinkMenu(DefaultDrinkMenus.afternoon.id); try model.addDefaultDrinkMenus()
        #expect(model.drinkMenus.count == 2)
    }

    @Test func backupCarriesDeletionsWithoutErasingLocallyEditedDefaults() throws {
        let source = Store.makeContainer(inMemory: true), model = model(source)
        try model.addDefaultDrinkMenus(); try model.deleteDrinkMenu(DefaultDrinkMenus.afterDinner.id)
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let folder = try DataExport.writeFolder(into: directory, from: source, names: [:], app: "Test", now: .now, progress: { _ in })
        let url = folder.appending(path: "data.json"), prepared = try DataImport.read(url)
        defer { prepared.discard() }
        #expect(prepared.counts.menus == 2 && prepared.counts.defaultMenuDeletions == 1)
        let target = Store.makeContainer(inMemory: true), restored = self.model(target)
        try restored.addDefaultDrinkMenus()
        #expect(try DataImport.merge(prepared, into: target.mainContext).defaultMenuDeletions == 1)
        restored.reload(); try restored.addDefaultDrinkMenus()
        #expect(restored.drinkMenus.count == 2)
        #expect(try DataImport.merge(prepared, into: target.mainContext).total == 0)
        let editedTarget = Store.makeContainer(inMemory: true), editedModel = self.model(editedTarget)
        try editedModel.addDefaultDrinkMenus()
        var local = try #require(editedModel.drinkMenus.first { $0.id == DefaultDrinkMenus.afterDinner.id })
        local.title = "Keep my party"; try editedModel.saveDrinkMenu(local)
        #expect(try DataImport.merge(prepared, into: editedTarget.mainContext).defaultMenuDeletions == 0)
        editedModel.reload()
        #expect(editedModel.drinkMenus.first { $0.id == local.id }?.title == local.title)
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json["deletedDefaultMenuIDs"] = [UUID().uuidString]
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        #expect(throws: DataImport.Failure.self) { try DataImport.read(url) }
        json.removeValue(forKey: "deletedDefaultMenuIDs")
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        let legacy = try DataImport.read(url); defer { legacy.discard() }
        #expect(legacy.counts.defaultMenuDeletions == 0)
    }

    @Test func restoringAnOldBackupDoesNotUndoALocalDeletion() throws {
        let source = Store.makeContainer(inMemory: true), sourceModel = model(source)
        try sourceModel.addDefaultDrinkMenus()
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let folder = try DataExport.writeFolder(into: directory, from: source, names: [:], app: "Test", now: .now, progress: { _ in })
        let prepared = try DataImport.read(folder.appending(path: "data.json")); defer { prepared.discard() }
        let target = Store.makeContainer(inMemory: true), model = model(target)
        try model.addDefaultDrinkMenus(); model.deleteEverything()
        #expect(try DataImport.merge(prepared, into: target.mainContext).menus == 0)
        model.reload(); try model.addDefaultDrinkMenus()
        #expect(model.drinkMenus.isEmpty)
    }
}
