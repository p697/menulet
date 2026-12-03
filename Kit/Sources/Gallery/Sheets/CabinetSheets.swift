import Catalog
import Engine
import Ink
import Screens
import SwiftUI

enum CabinetSheets {
    @MainActor static var all: [GallerySheet] {
        GallerySheet.bilingual("cabinet") { Phone(height: 1880) { CabinetPreview() } } + [
            GallerySheet("cabinet-mixers") {
                Phone(height: 1000) {
                    CabinetPreview(entries: CabinetSample.entries([
                        "gin", "vodka", "whiskey", "white_rum", "cola", "soda_water", "tonic_water",
                        "lemon_juice", "lime_juice", "vitamin_c_drink", "jasmine_tea",
                    ]), shopping: [], suggestions: [])
                }
            },
            // Selection mode: two bottles circled, the notes above stepped back, the action bar pinned to the bottom.
            GallerySheet("cabinet-selecting") { Phone(height: 1880) { CabinetPreview(selection: ["gin", "campari"]) } },
            GallerySheet("cabinet-empty") { Phone { CabinetPreview(entries: [], shopping: [], suggestions: []) } },
            // Long names, a long list with long reasons, a wall of bottles: what wraps, what folds, what keeps its pitch.
            GallerySheet("cabinet-stress") {
                Phone(height: 3300) {
                    CabinetPreview(entries: CabinetSample.stressEntries, shopping: CabinetSample.stressShopping,
                                   suggestions: CabinetSample.suggestions())
                }
            },
            GallerySheet("ingredient-detail") { Phone(height: 1000) { IngredientDetailPreview(id: "gin") } },
            GallerySheet("ingredient-detail-low") { Phone { IngredientDetailPreview(id: "campari") } },
            GallerySheet("ingredient-detail-missing") { Phone { IngredientDetailPreview(id: "sweet_vermouth") } },
            // The sample owns plain gin, which covers London dry gin.
            GallerySheet("ingredient-detail-covered") { Phone(height: 1000) { IngredientDetailPreview(id: "london_dry_gin") } },
            GallerySheet("next-bottle") { Phone { NextBottlePreview(suggestions: CabinetSample.suggestions()) } },
            GallerySheet("next-bottle-empty") { Phone { NextBottlePreview(suggestions: []) } },
        ]
        // Two brands, one running low, and a bottle with none written down.
        + GallerySheet.bilingual("brand-stock") { Phone { BrandStockPreview() } }
        // A bottle of vodka that makes nothing yet: 翻翻冰箱 comes before the next bottle.
        + GallerySheet.bilingual("cabinet-starter") {
            Phone {
                CabinetPreview(entries: CabinetSample.entries(["vodka"]), shopping: [], suggestions: CabinetSample.suggestions(["vodka"]),
                               showsKitchen: true)
            }
        }
        // The fridge put away: the best next buy is from the kitchen list, picked up at the grocery store.
        + GallerySheet.bilingual("cabinet-grocery") {
            Phone {
                let owned: Set<IngredientID> = ["vodka", "gin", "white_rum", "triple_sec"]
                CabinetPreview(entries: CabinetSample.entries(owned), shopping: [], suggestions: CabinetSample.suggestions(owned))
            }
        }
        // Four bottles that make nothing: lemon circled, so sugar and soda say what they would add.
        + GallerySheet.bilingual("kitchen") {
            Phone { KitchenPreview(owned: ["vodka", "gin", "white_rum", "triple_sec"], circled: ["lemon"]) }
        }
        + [
            GallerySheet("kitchen-gin") { Phone { KitchenPreview(owned: ["gin"]) } },
            GallerySheet("kitchen-east-asia") { Phone { KitchenPreview(owned: ["vodka"], region: "CN") } },
        ]
    }
}

/// Cabinet sample data derived from `Sample.pantry`.
enum CabinetSample {
    static let runningLow: Set<IngredientID> = ["campari", "lime_juice"]
    static let brands: [IngredientID: String] = ["gin": "孟买蓝宝石", "vodka": "绝对伏特加"]

    static func entries(_ owned: Set<IngredientID> = Sample.pantry.owned) -> [CabinetEntry] {
        owned.sorted().compactMap { id in
            Sample.catalog[id].map { CabinetEntry(ingredient: $0, brand: brands[id], isRunningLow: runningLow.contains(id), addedAt: Sample.date) }
        }
    }

    static func suggestions(_ owned: Set<IngredientID> = Sample.pantry.owned) -> [BottleSuggestion] {
        NextBottleAdvisor(catalog: Sample.catalog).suggestions(for: Pantry(owned: owned))
    }

    /// The best suggestion is already on the list, so the page has to offer the next one.
    static var shopping: [ShoppingEntry] {
        var list: [ShoppingEntry] = []
        if let first = suggestions().first, let ingredient = Sample.catalog[first.ingredient] {
            list.append(ShoppingEntry(ingredient: ingredient, reason: "为了" + first.unlocks.map(\.name).joined(separator: "、"), addedAt: Sample.date))
        }
        for (id, reason) in [("lemon_juice", nil), ("angostura_bitters", "为了古典")] as [(IngredientID, String?)] {
            if let ingredient = Sample.catalog[id] { list.append(ShoppingEntry(ingredient: ingredient, reason: reason, addedAt: Sample.date)) }
        }
        return list
    }

    /// Every drink that calls for `id` (at any level of specificity), summarised for the sample pantry.
    static func usedIn(_ id: IngredientID) -> [DrinkSummary] {
        let catalog = Sample.catalog
        return Sample.menu.all.filter { drink in
            drink.recipe.items.contains { catalog.lineage(of: $0.ingredient).contains(id) || catalog.lineage(of: id).contains($0.ingredient) }
        }
    }

    /// Made-up bottles with long names, four of each kind of vessel, for the stress sheet.
    private static let stressNames: [(name: String, kind: IngredientKind, vessel: VesselShape, color: String)] = [
        ("格兰菲迪十二年单一麦芽威士忌", .spirit, .squareBottle, "#C7843A"),
        ("亨利爵士金酒", .spirit, .tallBottle, "#DCE8E4"),
        ("百加得八年陈酿朗姆", .spirit, .roundBottle, "#B5652B"),
        ("唐胡里奥白龙舌兰", .spirit, .roundBottle, "#E8E4D2"),
        ("圣哲曼接骨木花利口酒", .liqueur, .squatBottle, "#E9C46A"),
        ("阿佩罗开胃酒", .liqueur, .slimBottle, "#E8673C"),
        ("马天尼罗索甜味美思", .wine, .slimBottle, "#7A2E2A"),
        ("北秀德苦精", .bitters, .dasher, "#B8432F"),
        ("芬味树接骨木花汤力水", .soda, .smallBottle, "#E6EEE6"),
        ("屈臣氏苏打水", .soda, .can, "#DCE6EA"),
        ("鲜榨粉红葡萄柚汁", .juice, .carton, "#F08A73"),
        ("莫林香草风味糖浆", .syrup, .syrupBottle, "#E8D2A6"),
        ("安佳淡奶油", .dairy, .carton, "#F4EFE6"),
        ("新鲜留兰香薄荷", .herb, .leaf, "#5E9B4C"),
        ("海南椰子水", .juice, .fruit, "#9BC27A"),
        ("意式浓缩咖啡粉", .pantry, .jar, "#4B3022"),
    ]

    static var stressEntries: [CabinetEntry] {
        (0..<65).map { index in
            let item = stressNames[index % stressNames.count]
            let ingredient = Ingredient(id: IngredientID("stress_\(index)"), name: item.name, nameEn: "Stress \(index)", kind: item.kind,
                                        vessel: item.vessel, color: item.color)
            return CabinetEntry(ingredient: ingredient, isRunningLow: index % 9 == 4, addedAt: Sample.date)
        }
    }

    static var stressShopping: [ShoppingEntry] {
        stressEntries.prefix(8).enumerated().map { index, entry in
            ShoppingEntry(ingredient: entry.ingredient,
                          reason: index.isMultiple(of: 2) ? "为了浓缩咖啡马天尼、接骨木花金汤力 等 4 杯" : nil, addedAt: Sample.date)
        }
    }
}

struct CabinetPreview: View {
    var entries = CabinetSample.entries()
    var shopping = CabinetSample.shopping
    var suggestions = CabinetSample.suggestions()
    var selection: Set<IngredientID>?
    var showsKitchen = false

    var body: some View {
        let ready = MenuBuilder(catalog: Sample.catalog).menu(for: Pantry(owned: Set(entries.map(\.id))), on: Sample.date).ready
        CabinetScreen(
            model: .init(entries: entries, shopping: shopping, suggestions: suggestions,
                         readyCount: ready.count(where: { !$0.usesSubstitute }), swapCount: ready.count(where: \.usesSubstitute),
                         catalog: Sample.catalog, showsKitchen: showsKitchen),
            actions: .init(add: {}, open: { _ in }, openSuggestions: {}, addToShoppingList: { _, _ in },
                           markBought: { _ in }, removeFromList: { _ in }, setRunningLow: { _, _ in }, remove: { _ in },
                           drinksLost: { _ in 0 }),
            selection: .constant(selection)
        )
    }
}

struct IngredientDetailPreview: View {
    let id: IngredientID

    var body: some View {
        let entry = CabinetSample.entries().first { $0.id == id }
        let cover = entry == nil ? Matcher(catalog: Sample.catalog).index(for: Sample.pantry).covering(id).flatMap { Sample.catalog[$0] } : nil
        IngredientDetailScreen(
            model: .init(entry: entry, coveredBy: cover, ingredient: Sample.catalog[id]!,
                         usedIn: CabinetSample.usedIn(id), isOnList: CabinetSample.shopping.contains { $0.id == id },
                         catalog: Sample.catalog),
            actions: .init(toggleRunningLow: {}, addToShoppingList: { _, _ in }, remove: {}, add: {}, openRecipe: { _ in })
        )
    }
}

struct NextBottlePreview: View {
    let suggestions: [BottleSuggestion]

    var body: some View {
        NextBottleScreen(
            model: .init(suggestions: suggestions, catalog: Sample.catalog, onList: Set(CabinetSample.shopping.map(\.id))),
            actions: .init(addToShoppingList: { _, _ in }, openIngredient: { _ in }, openRecipe: { _ in }, add: {})
        )
    }
}

struct BrandStockPreview: View {
    var body: some View {
        let brands = Sample.catalog.products.filter { $0.ingredient == "london_dry_gin" }.prefix(2).map(\.brand)
        BrandStockScreen(
            model: .init(ingredient: Sample.catalog["gin"]!,
                         brands: zip(brands + [""], [BrandStockScreen.Stock.have, .low, .have]).map { .init(name: $0, stock: $1) }),
            actions: .init(save: { _ in }, close: {})
        )
    }
}

/// 翻翻冰箱 over a cabinet of its own, with an American kitchen unless a region is given.
struct KitchenPreview: View {
    let owned: Set<IngredientID>
    var circled: Set<IngredientID> = []
    var region = "US"

    var body: some View {
        KitchenScreen(
            model: .init(advisor: KitchenAdvisor(catalog: Sample.catalog, pantry: Pantry(owned: owned), items: Kitchen.items(region: region)),
                         catalog: Sample.catalog),
            actions: .init(add: { _ in }, close: {}),
            circled: circled
        )
    }
}
