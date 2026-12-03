import Catalog
import Foundation
import Testing
@testable import Engine

@Suite struct DrinkMenuTests {
    let catalog = Catalog.shared

    @Test func eventPantryDoesNotBorrowKitchenStaplesOrChangeTheCabinet() {
        var menu = DrinkMenu(); menu.usesIngredients = true
        menu.ingredients = [catalog["gin"]!]
        #expect(!menu.pantry.contains("water"))
        #expect(Pantry().contains("water"))
        #expect(menu.pantry.owned == ["gin"])
    }

    @Test func recipesAreCapturedOnceAndCopiesHaveIndependentIdentities() throws {
        var menu = DrinkMenu(title: "Friday")
        for id in ["gin_tonic", "negroni", "daiquiri"] { let added = menu.add(try #require(catalog.recipe(id)), catalog: catalog); #expect(added) }
        let addedTwice = menu.add(catalog.recipe("negroni")!, catalog: catalog)
        #expect(!addedTwice)
        menu.isPinned = true; menu.isArchived = true
        var copy = menu.duplicate()
        #expect(copy.id != menu.id && !copy.isArchived && !copy.isPinned)
        #expect(copy.drinks.map(\.snapshot) == menu.drinks.map(\.snapshot))
        #expect(Set(copy.drinks.map(\.id)).isDisjoint(with: menu.drinks.map(\.id)))
        copy.drinks.removeFirst()
        #expect(menu.drinks.count == 3)
        #expect(try JSONDecoder().decode(DrinkMenu.self, from: JSONEncoder().encode(menu)) == menu)
    }

    @Test func longNamesCanBeDuplicatedAndMenuOnlyIngredientsSurvive() {
        var menu = DrinkMenu(title: String(repeating: "长", count: 120))
        let ingredient = Ingredient(id: "custom_event", name: "Event cordial", nameEn: "", kind: .syrup, vessel: .jar, color: "#ffffff")
        menu.ingredients = [ingredient]
        #expect(menu.duplicate().isValid)
        #expect(menu.catalog(merging: catalog)[ingredient.id] == ingredient)
    }

    @Test func longMenusKeepEveryChosenDrinkAndArchivedMenusAreSeparate() {
        var menu = DrinkMenu(title: "Long menu")
        for recipe in catalog.drinks.prefix(25) { menu.add(recipe, catalog: catalog) }
        #expect(menu.drinks.count == 25 && menu.isValid)
        var archived = menu.duplicate(); archived.isArchived = true
        #expect(DrinkMenu.sorted([menu, archived]).map(\.id) == [menu.id])
        #expect(DrinkMenu.sorted([menu, archived], archived: true).map(\.id) == [archived.id])
    }

    @Test func alcoholicCustomIngredientWithoutStrengthIsNotZeroPercent() throws {
        let ingredient = Ingredient(id: "custom_spirit", name: "Homemade spirit", nameEn: "", kind: .spirit, vessel: .tallBottle, color: "#ffffff")
        var recipe = try #require(catalog.recipe("gin_tonic"))
        recipe.id = "personal_test"
        recipe.items = [RecipeItem(ingredient.id, Amount(30, .ml))]
        let custom = Catalog(ingredients: Array(catalog.ingredients.values) + [ingredient], products: catalog.products, recipes: [recipe])
        var menu = DrinkMenu(); menu.add(recipe, catalog: custom)
        #expect(menu.drinks.first?.strength(in: catalog) == nil)
        #expect(menu.drinks.first?.composition(in: catalog) == "Homemade spirit")
    }

    @Test func selectedIngredientsFindTheMakeableRecipeVersion() throws {
        var menu = DrinkMenu(); menu.usesIngredients = true
        menu.ingredients = ["gin", "tonic_water", "lime"].compactMap { catalog[$0] }
        let candidates = menu.candidates(in: catalog)
        #expect(try #require(candidates.first { $0.recipe.cocktailID == "gin_tonic" }).canMake)
        #expect(candidates.contains { $0.recipe.isNonAlcoholic })
        #expect(candidates.first?.canMake == true)
    }
}
