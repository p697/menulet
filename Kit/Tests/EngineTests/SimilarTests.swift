import Catalog
import Foundation
import Testing
@testable import Engine

/// "More like this" on the recipe page: what is shared and telling, makeable drinks first, never the drink itself.
@Suite struct SimilarTests {
    static let catalog: Catalog = {
        func ingredient(_ id: IngredientID, _ kind: IngredientKind, parent: IngredientID? = nil, abv: Double? = nil) -> Ingredient {
            Ingredient(id: id, name: id.rawValue, nameEn: id.rawValue, kind: kind, parent: parent, abv: abv, vessel: .tallBottle, color: "#FFFFFF")
        }
        func recipe(_ id: String, _ ingredients: [IngredientID], flavors: [Flavor] = [.bitter], optional: [IngredientID] = [],
                    cocktailID: String? = nil, nonAlcoholic: Bool = false) -> Recipe {
            let items = ingredients.map { RecipeItem($0, Amount(30, .ml)) } + optional.map { RecipeItem($0, Amount(1, .piece), optional: true) }
            return Recipe(id: id, name: id, nameEn: id, tagline: "", base: nil, items: items, method: .stir, glass: .rocks, ice: .bigCube,
                          garnish: [], steps: ["x"], flavors: flavors, look: DrinkLook(colors: ["#FFFFFF"]), source: .classic,
                          cocktailID: cocktailID, nonAlcoholic: nonAlcoholic)
        }
        return Catalog(
            ingredients: [
                ingredient("gin", .spirit, abv: 0.4), ingredient("whiskey", .spirit, abv: 0.4),
                ingredient("bourbon", .spirit, parent: "whiskey", abv: 0.45), ingredient("rye_whiskey", .spirit, parent: "whiskey", abv: 0.45),
                ingredient("campari", .liqueur, abv: 0.25), ingredient("sweet_vermouth", .wine, abv: 0.16),
                ingredient("tonic_water", .soda), ingredient("soda_water", .soda), ingredient("lime_juice", .juice),
                ingredient("simple_syrup", .syrup), ingredient("ginger_beer", .soda), ingredient("orange", .fruit),
            ],
            products: [],
            recipes: [
                recipe("negroni", ["gin", "campari", "sweet_vermouth"], optional: ["orange"]),
                recipe("negroni_on_ice", ["gin", "campari", "sweet_vermouth", "water"], cocktailID: "negroni"),
                recipe("boulevardier", ["bourbon", "campari", "sweet_vermouth"]),
                recipe("old_pal", ["rye_whiskey", "campari", "sweet_vermouth"]),
                recipe("americano", ["campari", "sweet_vermouth", "soda_water"]),
                recipe("gin_tonic", ["gin", "tonic_water"], flavors: [.refreshing]),
                recipe("gimlet", ["gin", "lime_juice", "simple_syrup"], flavors: [.sour]),
                recipe("gin_rickey", ["gin", "lime_juice", "soda_water"], flavors: [.sour]),
                recipe("mule", ["whiskey", "ginger_beer", "lime_juice"], flavors: [.refreshing]),
                recipe("ginger_lime", ["ginger_beer", "lime_juice"], flavors: [.refreshing], nonAlcoholic: true),
                recipe("lime_soda", ["soda_water", "lime_juice", "simple_syrup"], flavors: [.refreshing], nonAlcoholic: true),
                recipe("syrup_tonic", ["tonic_water", "orange"], flavors: [.refreshing], nonAlcoholic: true),
            ]
        )
    }()

    /// Every drink on the menu, alcohol-free ones included, as the recipe page passes it.
    static func drinks(owning owned: Set<IngredientID>) -> [DrinkSummary] {
        let menu = MenuBuilder(catalog: catalog).menu(for: Pantry(owned: owned))
        return menu.all + menu.nonAlcoholic
    }

    static func picks(for id: String, owning owned: Set<IngredientID> = [], limit: Int = 3) -> [String] {
        SimilarDrinks.pick(for: catalog.recipe(id)!, among: drinks(owning: owned), catalog: catalog, limit: limit).map(\.id)
    }

    @Test func whatFewDrinksShareCountsMoreThanWhatManyDo() {
        // Campari and sweet vermouth tell more about a Negroni than gin, which the gin drinks share too.
        #expect(Self.picks(for: "negroni", limit: 10) == ["boulevardier", "old_pal", "americano"])
        // Bourbon and rye are both whiskey.
        #expect(Self.picks(for: "boulevardier", limit: 1) == ["old_pal"])
    }

    @Test func neverTheDrinkItselfOrAnotherOfItsVersions() {
        let picks = Self.picks(for: "negroni_on_ice", limit: 10)
        #expect(!picks.contains("negroni"))
        #expect(!picks.contains("negroni_on_ice"))
        #expect(picks.first == "boulevardier")
    }

    @Test func makeableDrinksComeFirstAmongTheClosest() {
        #expect(Self.picks(for: "negroni", owning: ["rye_whiskey", "campari", "sweet_vermouth"]) == ["old_pal", "boulevardier", "americano"])
        #expect(Self.picks(for: "negroni", owning: ["campari", "sweet_vermouth", "soda_water"]) == ["americano", "boulevardier", "old_pal"])
    }

    @Test func alcoholFreeDrinksAreMatchedOnlyWithEachOther() {
        #expect(Self.picks(for: "ginger_lime") == ["lime_soda"])
        #expect(!Self.picks(for: "mule", limit: 10).contains { ["ginger_lime", "lime_soda", "syrup_tonic"].contains($0) })
        // A personal version counts as its drink, whatever its own flag says.
        var mine = Self.catalog.recipe("ginger_lime")!
        mine.id = "personal_ginger_lime"
        mine.isNonAlcoholic = false
        let picks = SimilarDrinks.pick(for: mine, among: Self.drinks(owning: []), catalog: Self.catalog).map(\.id)
        #expect(picks == ["lime_soda"])
    }

    @Test func optionalTouchesAndWaterDoNotMakeDrinksAlike() {
        #expect(SimilarDrinks.families(of: Self.catalog.recipe("negroni")!, catalog: Self.catalog) == ["gin", "campari", "sweet_vermouth"])
        #expect(SimilarDrinks.families(of: Self.catalog.recipe("negroni_on_ice")!, catalog: Self.catalog) == ["gin", "campari", "sweet_vermouth"])
        // The tonic and the orange garnish: only the tonic counts, and the other tonic drink is not alcohol-free.
        #expect(Self.picks(for: "syrup_tonic").isEmpty)
    }

    /// The page asks on every redraw, so it has to stay cheap with the whole bundled menu.
    @Test func theBundledMenuStaysQuick() throws {
        let catalog = try Catalog.bundled()
        let menu = MenuBuilder(catalog: catalog).menu(for: Pantry(owned: ["gin", "campari", "lime_juice", "simple_syrup", "whiskey"]))
        let negroni = try #require(catalog.recipe("negroni"))
        var picks: [DrinkSummary] = []
        let elapsed = ContinuousClock().measure { picks = SimilarDrinks.pick(for: negroni, among: menu.all + menu.nonAlcoholic, catalog: catalog) }
        print("similar drinks: \(elapsed)")
        #expect(picks.count == 3)
        #expect(picks.allSatisfy { $0.recipe.cocktailID != "negroni" && !$0.recipe.isNonAlcoholic })
        #if DEBUG
        #expect(elapsed < .milliseconds(50))
        #else
        #expect(elapsed < .milliseconds(5))
        #endif
    }
}
