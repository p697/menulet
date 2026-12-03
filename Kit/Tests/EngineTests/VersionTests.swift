import Catalog
import Foundation
import Testing
@testable import Engine

@Suite struct VersionTests {
    @Test func versionsDoNotInflateCatalogOrMenu() throws {
        let c = try Catalog.bundled()
        #expect(c.drinks.count >= 300)
        #expect(c.recipes.count > c.drinks.count)
        let menu = MenuBuilder(catalog: c).menu(for: Pantry())
        #expect(menu.all.count + menu.nonAlcoholic.count == c.drinks.count)
        #expect(c.versions(of: "zombie").count == 2)
    }
    @Test func tonightFindsAvailableVersionWithoutChangingPreference() throws {
        let c = try Catalog.bundled()
        let fruit = try #require(c.recipe("zombie_fruit"))
        let pantry = Pantry(owned: Set(fruit.items.map(\.ingredient)))
        let menu = MenuBuilder(catalog: c).menu(for: pantry, preferred: ["zombie": "zombie"])
        #expect(menu.ready.contains { $0.id == fruit.id })
        #expect(menu.all.first { $0.recipe.cocktailID == "zombie" }?.id == "zombie")
        #expect(menu.ready.filter { $0.recipe.cocktailID == "zombie" }.count == 1)
    }
    @Test func aliasesOnOtherVersionsFindOneDrink() throws {
        let c = try Catalog.bundled()
        let search = RecipeSearch(catalog: c)
        #expect(search.search("果汁僵尸", in: c.drinks).recipes.map(\.cocktailID) == ["zombie"])
        #expect(search.search("Hemingway Daiquiri", in: c.drinks).recipes.first?.id == "hemingway_special")
    }
    @Test func snapshotsSurviveCatalogChangesAndKeepServingScale() throws {
        let c = try Catalog.bundled()
        var recipe = try #require(c.recipe("negroni"))
        recipe.items[0] = RecipeItem("gin", Amount(25, .ml))
        let snapshot = RecipeSnapshot(recipe: recipe, servings: 2, brands: ["gin":"我的金酒"], ingredients: recipe.items.compactMap { c[$0.ingredient] })
        let decoded = try JSONDecoder().decode(RecipeSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded == snapshot)
        #expect(decoded.recipe.items[0].amount.value == 25)
        #expect(Serving.text(for: decoded.recipe.items[0].amount, servings: decoded.servings, ounces: false) == "50 ml")
        #expect(c.recipe("negroni")?.items[0].amount.value == 30)
    }
    @Test func uncertainInventoryIsNotAShoppingRecommendation() throws {
        let c = try Catalog.bundled()
        let recipe = try #require(c.recipe("zombie"))
        let ids = Set(recipe.items.map(\.ingredient)).subtracting(["jamaican_rum", "gold_rum", "demerara_rum"]).union(["rum"])
        let summary = MenuBuilder(catalog: c).summary(for: recipe, pantry: Pantry(owned: ids))
        #expect(!summary.canMake)
        #expect(summary.needsConfirmation.count == 3)
        #expect(summary.missing.isEmpty)
        #expect(!NextBottleAdvisor(catalog: c).suggestions(for: Pantry(owned: ids)).contains { $0.unlocks.contains { $0.cocktailID == "zombie" } })
    }
}
