import Catalog
import Testing
@testable import Engine

/// 翻翻冰箱: what the kitchen's everyday things add to a cabinet, alone and in pairs.
@Suite struct KitchenTests {
    /// Gin, and what a few gin drinks need from the kitchen. Lemons give lemon juice; sugar stands in for syrup.
    static let catalog: Catalog = {
        func ingredient(_ id: IngredientID, _ kind: IngredientKind, abv: Double? = nil, substitutes: [Substitute] = [],
                        provides: [IngredientID] = []) -> Ingredient {
            Ingredient(id: id, name: id.rawValue, nameEn: id.rawValue, kind: kind, abv: abv, substitutes: substitutes, provides: provides,
                       vessel: .jar, color: "#FFFFFF")
        }
        func recipe(_ id: String, _ items: [IngredientID], drink: String? = nil, alcoholFree: Bool = false) -> Recipe {
            var recipe = Recipe(id: id, name: id, nameEn: id, tagline: "", base: nil, items: items.map { RecipeItem($0, Amount(30, .ml)) },
                                method: .shake, glass: .coupe, ice: .none, garnish: [], steps: ["x"], flavors: [.sour],
                                look: DrinkLook(colors: ["#FFFFFF"]), source: .classic)
            recipe.cocktailID = drink ?? id
            recipe.isNonAlcoholic = alcoholFree
            return recipe
        }
        return Catalog(
            ingredients: [
                ingredient("gin", .spirit, abv: 0.4), ingredient("lemon", .fruit, provides: ["lemon_juice"]), ingredient("lemon_juice", .juice),
                ingredient("sugar", .pantry), ingredient("simple_syrup", .syrup, substitutes: [Substitute(id: "sugar")]),
                ingredient("soda_water", .soda), ingredient("tonic_water", .soda), ingredient("mint", .herb),
            ],
            products: [],
            recipes: [
                recipe("gin_tonic", ["gin", "tonic_water"]),
                recipe("gin_sour", ["gin", "lemon_juice", "simple_syrup"]),
                // A second version of the same drink must not count twice.
                recipe("gin_sour_sugar", ["gin", "lemon_juice", "sugar"], drink: "gin_sour"),
                recipe("tom_collins", ["gin", "lemon_juice", "simple_syrup", "soda_water"]),
                recipe("lemonade", ["lemon_juice", "simple_syrup", "soda_water"], alcoholFree: true),
            ]
        )
    }()

    static let kitchen: [IngredientID] = ["lemon", "sugar", "soda_water", "tonic_water", "mint"]

    private func advisor(owning owned: Set<IngredientID> = ["gin"]) -> KitchenAdvisor {
        KitchenAdvisor(catalog: Self.catalog, pantry: Pantry(owned: owned), items: Self.kitchen)
    }

    @Test func eachItemSaysWhatItAddsOrWhatItNeeds() {
        let advice = advisor().advice(circling: [])
        #expect(advice.gained == 0)
        #expect(advice.hints["tonic_water"] == .adds(1))
        // Lemon alone finishes nothing; with sugar it makes the sour. And the other way round.
        #expect(advice.hints["lemon"] == .pairs(with: "sugar", adds: 1))
        #expect(advice.hints["sugar"] == .pairs(with: "lemon", adds: 1))
        // Soda needs both lemon and sugar: no single partner helps, so nothing is said.
        #expect(advice.hints["soda_water"] == nil)
        #expect(advice.hints["mint"] == nil)
    }

    @Test func circlingMovesTheCountAndTheHints() {
        let advisor = advisor()
        let lemon = advisor.advice(circling: ["lemon"])
        #expect(lemon.gained == 0)
        #expect(lemon.hints["lemon"] == nil, "circled things have no hint")
        #expect(lemon.hints["sugar"] == .adds(1))
        // With lemon in, soda finishes the Tom Collins once sugar is there too: the pair makes both drinks.
        #expect(lemon.hints["soda_water"] == .pairs(with: "sugar", adds: 2))

        let sour = advisor.advice(circling: ["lemon", "sugar"])
        #expect(sour.gained == 1, "two versions of the sour are one drink")
        #expect(sour.hints["soda_water"] == .adds(1))
        #expect(advisor.advice(circling: ["lemon", "sugar", "soda_water", "tonic_water"]).gained == 3)
    }

    @Test func ownedItemsAreNotOfferedAndAlcoholFreeDrinksDoNotCount() {
        let advisor = advisor(owning: ["gin", "lemon", "sugar"])
        #expect(advisor.items == ["soda_water", "tonic_water", "mint"])
        // The lemonade is alcohol-free, off the menu like on 今晚能调.
        #expect(advisor.advice(circling: ["soda_water"]).gained == 1)
        let all = KitchenAdvisor(catalog: Self.catalog, pantry: Pantry(owned: ["gin", "lemon", "sugar"]), items: Self.kitchen,
                                 includesNonAlcoholic: true)
        #expect(all.advice(circling: ["soda_water"]).gained == 2)
    }

    @Test func kitchenListsAreRealAndDistinct() {
        let catalog = Catalog.shared
        for region in ["US", "CN", "JP", nil] {
            let items = Kitchen.items(region: region)
            #expect(items.count == 12 && Set(items).count == 12, "\(region ?? "unknown")")
            for id in items { #expect(catalog[id] != nil, "\(id)") }
        }
        #expect(Kitchen.items(region: "US").contains("cranberry_juice"))
        #expect(!Kitchen.items(region: "CN").contains("cranberry_juice"))
        // What a lemon gives counts as the kitchen's; a spirit never does.
        #expect(catalog.isKitchenStaple("lemon_juice", region: "US"))
        #expect(catalog.isKitchenStaple("lime", region: "US"))
        #expect(!catalog.isKitchenStaple("gin", region: "US"))
    }

    /// The bars 翻翻冰箱 was written for, against the bundled catalog: a few bottles that make nothing, and what an
    /// American kitchen turns them into. Floors leave room for catalog edits, not for a matcher that stops matching.
    @Test func aFewBottlesAndTheKitchenMakeDrinks() {
        let catalog = Catalog.shared
        func gained(_ owned: Set<IngredientID>) -> Int {
            let advisor = KitchenAdvisor(catalog: catalog, pantry: Pantry(owned: owned), items: Kitchen.items(region: "US"))
            return advisor.advice(circling: Set(advisor.items)).gained
        }
        // 30, 10 and 9 when written.
        #expect(gained(["vodka", "gin", "white_rum", "triple_sec"]) >= 25)
        #expect(gained(["gin"]) >= 8)
        #expect(gained(["bourbon"]) >= 7)
    }

    /// The page asks again on every tap, on the main actor: one bottle and nothing circled is the most to try.
    @Test func adviceKeepsUpWithTaps() {
        let advisor = KitchenAdvisor(catalog: Catalog.shared, pantry: Pantry(owned: ["vodka", "gin", "white_rum", "triple_sec"]),
                                     items: Kitchen.items(region: "US"))
        let elapsed = RealCatalogPerformanceTests.median { _ = advisor.advice(circling: []) }
        print("kitchen advice: \(elapsed)")
        #if DEBUG
        #expect(elapsed < .milliseconds(300))
        #else
        #expect(elapsed < .milliseconds(16))
        #endif
    }
}
