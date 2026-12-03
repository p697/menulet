import Catalog
import Screens
import Testing

@Suite struct CabinetBottleTests {
    @Test func sameIngredientKeepsDistinctShelfIdentitiesAndStock() throws {
        let catalog = Catalog.shared
        let ingredient = try #require(catalog["london_dry_gin"])
        let entry = CabinetEntry(ingredient: ingredient, bottles: [
            .init(brand: "孟买蓝宝石", product: catalog.product(brand: "孟买蓝宝石", ingredient: ingredient.id), isRunningLow: true),
            .init(brand: "添加利", product: catalog.product(brand: "添加利", ingredient: ingredient.id), isRunningLow: false)
        ])
        #expect(Set(entry.shelfEntries.map(\.shelfID)).count == 2)
        #expect(Set(entry.shelfEntries.map(\.id)).count == 1)
        #expect(entry.shelfEntries.map(\.isRunningLow) == [true, false])
        #expect(entry.shelfEntries.map { $0.product?.artwork } == [.bombay_sapphire, .tanqueray_london_dry])
        #expect(entry.shelfEntries.allSatisfy { $0.bottles.isEmpty })
    }
}
