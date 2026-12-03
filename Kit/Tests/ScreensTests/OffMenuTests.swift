import Catalog
import Engine
import Testing
@testable import Screens

/// Alcohol-free drinks stay off the printed menu and its shelves, but a search still finds them.
@Suite struct OffMenuTests {
    static let catalog: Catalog = {
        func recipe(_ id: String, _ items: [RecipeItem], nonAlcoholic: Bool = false) -> Recipe {
            Recipe(id: id, name: id, nameEn: id, tagline: "", base: nil, items: items, method: .build, glass: .highball, ice: .cubes,
                   garnish: [], steps: ["x"], flavors: [.refreshing], occasions: [.party], look: DrinkLook(colors: ["#FFFFFF"]),
                   source: .classic, nonAlcoholic: nonAlcoholic)
        }
        return Catalog(
            ingredients: [
                Ingredient(id: "vodka", name: "伏特加", nameEn: "Vodka", kind: .spirit, abv: 0.4, vessel: .tallBottle, color: "#FFFFFF"),
                Ingredient(id: "ginger_beer", name: "姜汁啤酒", nameEn: "Ginger Beer", kind: .soda, convenienceStore: true, vessel: .can, color: "#FFFFFF"),
            ],
            products: [],
            recipes: [
                recipe("mule", [RecipeItem("vodka", Amount(45, .ml)), RecipeItem("ginger_beer", Amount(120, .ml))]),
                recipe("virgin_mule", [RecipeItem("ginger_beer", Amount(150, .ml))], nonAlcoholic: true),
            ]
        )
    }()

    @Test func searchFindsWhatTheMenuLeavesOut() {
        let menu = MenuBuilder(catalog: Self.catalog).menu(for: Pantry(owned: ["vodka", "ginger_beer"]))
        let model = MenuScreen.Model(drinks: menu.all, offMenu: menu.nonAlcoholic, catalog: Self.catalog)
        #expect(model.drinks.map(\.id) == ["mule"])
        #expect(model.sections.flatMap(\.drinks).map(\.id) == ["mule"])
        #expect(model.search("virgin").drinks.map(\.id) == ["virgin_mule"])
        #expect(Set(model.search("姜汁啤酒").drinks.map(\.id)) == ["mule", "virgin_mule"])
        // Mood and occasion words browse the menu itself.
        #expect(model.search(Occasion.party.name).drinks.map(\.id) == ["mule"])
    }

    @Test func shelvesForDrinksWithAlcoholLeaveThemOutEvenOnTheMenu() throws {
        let menu = MenuBuilder(catalog: Self.catalog).menu(for: Pantry(owned: ["vodka", "ginger_beer"]), includesNonAlcoholic: true)
        let virgin = try #require(menu.all.first { $0.id == "virgin_mule" })
        for collection in [MenuCollection.starter, .cornerStore, .gentle, .party] {
            #expect(!collection.contains(virgin, in: Self.catalog), "\(collection.id)")
        }
        let mule = try #require(menu.all.first { $0.id == "mule" })
        #expect(MenuCollection.party.contains(mule, in: Self.catalog))
    }
}
