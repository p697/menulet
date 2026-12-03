import Catalog
import Foundation
import Screens
import SwiftData
import Testing
@testable import Xiaojiudan

@MainActor @Suite(.serialized) struct BrandedBottleTests {
    @Test func twoGinsShowTwoBottlesButKeepOnePantryIngredient() throws {
        let store = Store.makeContainer(inMemory: true)
        let model = AppModel(container: store, publishesWidgetSnapshot: false)
        model.addBottle("london_dry_gin", brand: "孟买蓝宝石")
        model.addBottle("london_dry_gin", brand: "添加利")
        #expect(model.cabinet.count == 1)
        #expect(model.pantry.owned == ["london_dry_gin"])
        #expect(model.cabinet.flatMap(\.shelfEntries).count == 2)
        #expect(Set(try store.mainContext.fetch(FetchDescriptor<StoredItem>()).compactMap(\.productID)) ==
                ["bombay_sapphire", "tanqueray_london_dry"])
        let bombay = try #require(model.bottles(for: "london_dry_gin").first { $0.brand == "孟买蓝宝石" })
        model.setBottle(bombay, state: 1)
        #expect(model.cabinet[0].isRunningLow == false)
        #expect(model.cabinet.flatMap(\.shelfEntries).first { $0.product?.id == "bombay_sapphire" }?.isRunningLow == true)
        model.setBottle(bombay, state: 2)
        #expect(model.cabinet.flatMap(\.shelfEntries).map { $0.product?.id } == ["tanqueray_london_dry"])
        #expect(model.pantry.owned == ["london_dry_gin"])
    }

    @Test func legacyBrandsResolveWithoutRewritingTheirNames() throws {
        let store = Store.makeContainer(inMemory: true)
        let item = StoredItem(ingredientID: "gin", brand: "Bombay Sapphire")
        store.mainContext.insert(item)
        try store.mainContext.save()
        let model = AppModel(container: store, publishesWidgetSnapshot: false)
        #expect(model.cabinet[0].product?.id == "bombay_sapphire")
        #expect(item.brand == "Bombay Sapphire")
        #expect(item.productID == nil)
    }

    @Test func archiveRoundTripKeepsProductIdentity() throws {
        let store = Store.makeContainer(inMemory: true)
        let item = StoredItem(ingredientID: "gin", brand: "My blue bottle", productID: "bombay_sapphire")
        store.mainContext.insert(item)
        try store.mainContext.save()
        let root = DataExport.directory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try DataExport.writeFolder(into: root, from: store, names: [:], app: "Menulet", now: .now) { _ in }
        let prepared = try DataImport.read(folder.appending(path: "data.json"))
        defer { prepared.discard() }
        let restored = Store.makeContainer(inMemory: true)
        _ = try DataImport.merge(prepared, into: restored.mainContext)
        let model = AppModel(container: restored, publishesWidgetSnapshot: false)
        #expect(model.cabinet[0].product?.id == "bombay_sapphire")
        #expect(try restored.mainContext.fetch(FetchDescriptor<StoredItem>()).first?.brand == "My blue bottle")
        model.addBottle("gin", brand: "My blue bottle")
        #expect(model.cabinet[0].product?.id == "bombay_sapphire", "Restocking preserves an imported product identity")
    }
}
