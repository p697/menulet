import Catalog
import Foundation
import Testing
@testable import Engine

@Suite struct VersionTests {
    @Test func aFamilyWithoutAnEditorialRecipeKeepsItsFirstVersionOnTheMenu() throws {
        var first = try #require(Catalog.shared.recipe("negroni"))
        first.cocktailID = "custom"
        first.id = "personal_z"
        first.items = [RecipeItem("water", Amount(30, .ml))]
        var second = first
        second.id = "personal_a"
        let catalog = Catalog(ingredients: [], products: [], recipes: [first, second])
        #expect(catalog.drinks == [first])
        #expect(catalog.versions(of: "custom") == [second, first])
        #expect(catalog.versions(of: "unknown").isEmpty)
        let builder = MenuBuilder(catalog: catalog)
        let menu = builder.menu(for: Pantry())
        #expect(menu.all.map(\.recipe) == [first])
        #expect(menu.ready.map(\.recipe) == [first])
        #expect(menu.colourReady.map(\.recipe) == [second, first])
        let stale = builder.menu(for: Pantry(), preferred: ["custom": "deleted"])
        #expect(stale.all.map(\.recipe) == [first])
        #expect(stale.ready.map(\.recipe) == [second])
    }

    @Test func duplicateIDsKeepTheFirstRecipeEvenWhenTheSecondIsMakeable() throws {
        var house = try #require(Catalog.shared.recipe("negroni"))
        house.items = [RecipeItem("water", Amount(30, .ml))]
        var first = house
        first.id = "personal_copy"
        first.items = [RecipeItem("gin", Amount(30, .ml))]
        var second = house
        second.id = first.id
        let gin = try #require(Catalog.shared["gin"])
        let catalog = Catalog(ingredients: [gin], products: [], recipes: [first, second, house])
        #expect(catalog.drinks == [house])
        #expect(catalog.versions(of: house.id) == [house, first, second])
        let preferred = [house.id: first.id]
        let menu = MenuBuilder(catalog: catalog).menu(for: Pantry(), preferred: preferred)
        #expect(menu.all.map(\.recipe) == [first])
        #expect(menu.ready.map(\.recipe) == [second])
        #expect(menu.colourReady.map(\.recipe) == [house, second])

        var foreign = first
        foreign.cocktailID = "another"
        let mixed = Catalog(ingredients: [gin], products: [], recipes: [foreign, second, house])
        let mismatch = MenuBuilder(catalog: mixed).menu(for: Pantry(), preferred: preferred)
        #expect(mismatch.all.map(\.recipe) == [foreign, house])
    }

    @Test func aHiddenAlcoholFreeFamilyStillShowsThePersonalPaintings() throws {
        var house = try #require(Catalog.shared.recipe("negroni"))
        house.items = [RecipeItem("water", Amount(30, .ml))]
        house.isNonAlcoholic = true
        var mine = house
        mine.id = "personal_one"
        mine.isNonAlcoholic = false
        let builder = MenuBuilder(catalog: Catalog(ingredients: [], products: [], recipes: [mine, house]))
        let preferred = [house.id: mine.id]
        let hidden = builder.menu(for: Pantry(), preferred: preferred)
        #expect(hidden.nonAlcoholic.map(\.recipe) == [mine])
        #expect(hidden.all.isEmpty && hidden.ready.isEmpty)
        #expect(hidden.colourReady.map(\.recipe) == [mine])
        let shown = builder.menu(for: Pantry(), preferred: preferred, includesNonAlcoholic: true)
        #expect(shown.nonAlcoholic.isEmpty)
        #expect(shown.all.map(\.recipe) == [mine])
        #expect(shown.ready.map(\.recipe) == [mine])
        #expect(shown.colourReady.map(\.recipe) == [house, mine])
    }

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
