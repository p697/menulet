import Catalog
import Foundation
import Testing
@testable import Engine

/// Guards the cost of recomputing the menu, which runs on every cabinet change.
@Suite struct PerformanceTests {
    /// 300 ingredients in families of 6, 200 recipes of 3–5 ingredients each.
    static let catalog: Catalog = {
        var random = SystemRandomNumberGenerator()
        var ingredients: [Ingredient] = []
        for family in 0..<50 {
            let root = IngredientID("root\(family)")
            ingredients.append(Ingredient(id: root, name: "r\(family)", nameEn: "r", kind: .spirit, abv: 0.4, vessel: .tallBottle, color: "#FFFFFF"))
            for child in 0..<5 {
                ingredients.append(Ingredient(id: IngredientID("c\(family)_\(child)"), name: "c", nameEn: "c", kind: .spirit, parent: root,
                                              abv: 0.4, vessel: .tallBottle, color: "#FFFFFF"))
            }
        }
        let ids = ingredients.map(\.id)
        let recipes = (0..<200).map { index in
            let items = (0..<Int.random(in: 3...5, using: &random)).map { _ in RecipeItem(ids.randomElement(using: &random)!, Amount(30, .ml)) }
            return Recipe(id: "r\(index)", name: "r\(index)", nameEn: "r", tagline: "", base: nil, items: items, method: .shake, glass: .coupe,
                          ice: .none, garnish: [], steps: ["x"], flavors: [.sour], look: DrinkLook(colors: ["#FFFFFF"]), source: .classic)
        }
        return Catalog(ingredients: ingredients, products: [], recipes: recipes)
    }()

    @Test func menuAndSuggestionsStayFast() {
        let pantry = Pantry(owned: Set(Self.catalog.ingredients.keys.shuffled().prefix(40)))
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            _ = MenuBuilder(catalog: Self.catalog).menu(for: pantry)
            _ = NextBottleAdvisor(catalog: Self.catalog).suggestions(for: pantry, limit: 6)
        }
        print("menu + suggestions: \(elapsed)")
        #if DEBUG
        let budget = Duration.seconds(2)
        #else
        let budget = Duration.milliseconds(150)
        #endif
        #expect(elapsed < budget, "Recomputing took \(elapsed)")
    }
}

/// The real catalog with the seeded home bar.
@Suite struct RealCatalogPerformanceTests {
    /// The app's `-seed-cabinet` (`UITestSeed.cabinet`, which Kit cannot see; keep the two in step).
    static let seededBar: Set<IngredientID> = ["gin", "white_rum", "vodka", "campari", "lime_juice", "soda_water", "tonic_water", "cola",
                                              "simple_syrup", "mint", "coffee_liqueur", "cream", "jasmine_tea", "vitamin_c_drink",
                                              "orange_juice", "grenadine", "tequila"]
    /// About three drinks a week for a year; the seeded journal has 9 entries.
    static let journalSize = 150

    /// Median of a few runs, so one scheduling hiccup does not decide the result.
    static func median(_ work: () -> Void) -> Duration {
        let clock = ContinuousClock()
        return (0..<5).map { _ in clock.measure(work) }.sorted()[2]
    }

    /// What changing the cabinet, or the user's own ingredients and recipes, recomputes, with a few more bottles in.
    /// The app builds the menu at once and ranks next bottles off the main actor.
    @Test func bundledCatalogRecomputesQuickly() throws {
        let catalog = try Catalog.bundled()
        let pantry = Pantry(owned: Self.seededBar.union(["bourbon", "sweet_vermouth", "angostura_bitters", "triple_sec", "lemon"]))
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            _ = MenuBuilder(catalog: catalog).menu(for: pantry)
            _ = NextBottleAdvisor(catalog: catalog).suggestions(for: pantry, limit: 6)
        }
        print("real catalog menu + suggestions: \(elapsed)")
        #if DEBUG
        #expect(elapsed < .seconds(1))
        #else
        #expect(elapsed < .milliseconds(60))
        #endif
    }

    /// What `AppModel.reload` does from cold at launch size, on the main actor before the first screen: the bundled catalog
    /// grown by 120 drinks, the seeded home bar, and a year of journal snapshots to decode. Later writes re-read only what
    /// they touched; the app's `WritePerformanceTests` times those.
    @Test func reloadAtLaunchSizeStaysFast() throws {
        let base = try Catalog.bundled()
        // 120 more drinks, copied from real ones so their ingredients and versions stay realistic.
        let extra = base.drinks.prefix(120).map { drink in
            var copy = drink
            copy.id = "extra_" + drink.id
            copy.cocktailID = copy.id
            return copy
        }
        var catalog = base
        let assembly = Self.median {
            catalog = Catalog(ingredients: Array(base.ingredients.values), products: base.products, recipes: base.recipes + extra)
        }
        #expect(catalog.drinks.count == base.drinks.count + 120)

        let drinks = catalog.drinks
        let encoder = JSONEncoder()
        let journal = try (0..<Self.journalSize).map { index in
            let recipe = drinks[index * 7 % drinks.count]
            return try encoder.encode(RecipeSnapshot(recipe: recipe, servings: 1 + index % 3,
                                                     ingredients: recipe.items.compactMap { catalog[$0.ingredient] }))
        }
        let snapshots = Self.median {
            let decoder = JSONDecoder()
            for data in journal { _ = try? decoder.decode(RecipeSnapshot.self, from: data) }
        }

        let pantry = Pantry(owned: Self.seededBar)
        let menu = Self.median { _ = MenuBuilder(catalog: catalog).menu(for: pantry) }
        // Shaped like the app's taste weight: favour flavours the user rated highly.
        let liked = Set(drinks.prefix(20).flatMap(\.flavors))
        let suggestions = Self.median {
            _ = NextBottleAdvisor(catalog: catalog).suggestions(for: pantry, limit: 6) { recipe in
                1 + Double(recipe.flavors.filter(liked.contains).count) / Double(max(liked.count, 1))
            }
        }
        let total = assembly + snapshots + menu + suggestions
        print("reload at launch size (\(catalog.recipes.count) recipes, \(pantry.owned.count) bottles, \(Self.journalSize) snapshots):",
              "catalog \(assembly), snapshots \(snapshots), menu \(menu), suggestions \(suggestions), total \(total)")
        #if DEBUG
        #expect(total < .seconds(2))
        #else
        #expect(total < .milliseconds(120))
        #endif
    }
}
