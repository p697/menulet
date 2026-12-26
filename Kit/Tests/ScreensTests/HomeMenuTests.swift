import Catalog
import Engine
import Foundation
import Testing
@testable import Screens

/// 酒单's order, its shelves and the line under its title, on the bundled catalog.
@Suite struct HomeMenuTests {
    static let catalog = Catalog.shared
    static let bar: Set<IngredientID> = ["gin", "white_rum", "vodka", "campari", "lime_juice", "soda_water", "tonic_water", "cola",
                                         "simple_syrup", "mint", "coffee_liqueur", "cream", "orange_juice", "grenadine", "tequila"]

    static func page(_ pantry: Set<IngredientID> = bar, includesNonAlcoholic: Bool = false, eastAsia: Bool = false) -> MenuScreen.Model {
        let menu = MenuBuilder(catalog: catalog).menu(for: Pantry(owned: pantry), includesNonAlcoholic: includesNonAlcoholic)
        return MenuScreen.Model(drinks: menu.all, offMenu: menu.nonAlcoholic, catalog: catalog, eastAsia: eastAsia)
    }

    @Test func privatePaintingsKeepTheirOwnColourWhenTheyShareTheHouseRecipe() throws {
        let source = Self.catalog
        let original = try #require(source.recipe("negroni"))
        var first = original, second = original
        first.id = "personal_one"
        second.id = "personal_two"
        let catalog = Catalog(ingredients: Array(source.ingredients.values), products: source.products,
                              recipes: source.recipes + [first, second])
        let pantry = Pantry(owned: ["gin", "campari", "sweet_vermouth"])
        let menu = MenuBuilder(catalog: catalog).menu(for: pantry, preferred: ["negroni": first.id])
        let page = MenuScreen.Model(drinks: menu.all, catalog: catalog)
        let ids = Set(["negroni", first.id, second.id])
        #expect(Set(page.swatches.filter { $0.cocktailID == "negroni" }.map(\.id)) == ids)
        #expect(menu.ready.filter { $0.recipe.cocktailID == "negroni" }.map(\.id) == [first.id])
        let supply = ColourPantry(ready: menu.colourReady, favorites: [first, second], pantry: pantry)
        #expect(Set(supply.ready.keys).isSuperset(of: ids))
        #expect(supply.liked[original.swatchID] == nil)
        #expect(supply.liked[first.swatchID]?.id == first.id)
        #expect(supply.liked[second.swatchID]?.id == second.id)
        var print = DrinkMenu(title: "两种尼格罗尼")
        for id in [second.id, original.id] { print.add(try #require(supply.ready[id]), catalog: catalog) }
        #expect(print.drinks.map { $0.snapshot.recipe.id } == [second.id, original.id])
    }

    static func fame(_ drink: DrinkSummary) -> Int { Catalog.famousRank(of: drink.recipe.cocktailID) ?? .max }

    /// Among drinks made without a swap, the ones people order by name come first, best known first.
    @Test func tonightLeadsWithTheDrinksPeopleKnow() throws {
        let ready = MenuBuilder.naturalOrder(MenuBuilder(catalog: Self.catalog).menu(for: Pantry(owned: Self.bar)).ready)
        let exact = ready.filter { !$0.usesSubstitute }
        try #require(exact.count > 3)
        #expect(Self.fame(exact[0]) != .max)
        for (a, b) in zip(exact, exact.dropFirst()) { #expect(Self.fame(a) <= Self.fame(b), "\(a.id) before \(b.id)") }
    }

    /// Within each spirit, what the cabinet makes still comes first; then the familiar names.
    @Test func eachSectionPutsMakeableThenFamiliarFirst() {
        for section in Self.page().sections {
            for (a, b) in zip(section.drinks, section.drinks.dropFirst()) {
                let (ra, rb) = (min(a.neededCount, 2), min(b.neededCount, 2))
                #expect(ra < rb || (ra == rb && Self.fame(a) <= Self.fame(b)), "\(a.id) before \(b.id)")
            }
        }
    }

    /// With nothing at home, the day's suggestion is always a drink people know, and every one of them gets its day.
    @Test func dailyPickRotatesThroughTheFamousDrinks() {
        let page = Self.page([])
        let famous = Set(page.drinks.filter { Self.fame($0) != .max }.map(\.id))
        let start = Date(timeIntervalSince1970: 1_791_640_000)
        let picks = (0..<famous.count).compactMap { page.dailyPick(on: start.addingTimeInterval(Double($0) * 86_400))?.id }
        #expect(!famous.isEmpty)
        #expect(Set(picks) == famous)
    }

    @Test func collectionsFollowTheRegion() {
        #expect(MenuCollection.all(eastAsia: true).map(\.id)
            == ["starter", "corner-store", "party", "house", "classics", "gentle", "after-dinner", "winter", "alcohol-free"])
        #expect(MenuCollection.all(eastAsia: false).map(\.id)
            == ["starter", "classics", "party", "gentle", "after-dinner", "house", "winter", "corner-store", "alcohol-free"])
        let shown = Self.page(eastAsia: false).shelves.map(\.collection.id)
        #expect(shown == MenuCollection.all(eastAsia: false).map(\.id).filter(shown.contains))
        #expect(L10n.$override.withValue("en") { MenuCollection.cornerStore.title } == "Asian market")
    }

    /// The alcohol-free shelf lists every alcohol-free drink, whether or not the menu shows them; other shelves keep to
    /// their short list.
    @Test func theAlcoholFreeShelfListsThemAll() throws {
        let alcoholFree = Set(Self.catalog.drinks.filter(\.isNonAlcoholic).map(\.cocktailID))
        try #require(alcoholFree.count > MenuCollection.limit)
        for included in [false, true] {
            let shelves = Self.page(includesNonAlcoholic: included).shelves
            let shelf = try #require(shelves.first { $0.collection.id == MenuCollection.alcoholFree.id })
            #expect(Set(shelf.drinks.map(\.recipe.cocktailID)) == alcoholFree, "included: \(included)")
            #expect(shelves.filter { $0.collection.id != MenuCollection.alcoholFree.id }.allSatisfy { $0.drinks.count <= MenuCollection.limit })
        }
    }

    /// Favourites are recipe ids: a hearted version stands for its drink, an alcohol-free one is there though the menu
    /// leaves it off, and an id the catalog no longer has is skipped.
    @Test func favoritesShelfHoldsEveryHeartedDrink() throws {
        let page = Self.page()
        #expect(page.favoritesShelf([]) == nil)
        #expect(page.favoritesShelf(["personal_gone"]) == nil)
        let hearted: Set<String> = ["mojito_sugar", "negroni", "shirley_temple", "personal_gone", "old_fashioned", "margarita", "paloma",
                                    "manhattan", "daiquiri", "cosmopolitan", "gimlet", "sidecar"]
        let shelf = try #require(page.favoritesShelf(hearted))
        #expect(shelf.collection.id == MenuCollection.favoritesID)
        #expect(shelf.drinks.count == hearted.count - 1)
        #expect(shelf.drinks.contains { $0.recipe.cocktailID == "mojito" })
        #expect(shelf.drinks.contains { $0.id == "shirley_temple" })
        #expect(MenuCollectionScreen.Model(id: MenuCollection.favoritesID, menu: page, favorites: hearted) != nil)
        #expect(MenuCollectionScreen.Model(id: MenuCollection.favoritesID, menu: page) == nil)
    }

    @Test func lightSelectionIsAvailableWithoutACabinet() {
        let light = RecipeShelf.light.compactMap(Self.catalog.recipe)
        #expect(light.map(\.id) == ["mojito", "spritz", "gin_tonic"])
        #expect(light.allSatisfy { !($0.studioCaption.isEmpty) })
    }
}
