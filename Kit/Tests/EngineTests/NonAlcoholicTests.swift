import Catalog
import Foundation
import Testing
@testable import Engine

/// Alcohol-free drinks are kept apart: off the main menu, the makeable count and bottle advice unless asked for,
/// and never made with a stand-in that has alcohol.
@Suite struct NonAlcoholicTests {
    static let catalog: Catalog = {
        func ingredient(_ id: IngredientID, _ kind: IngredientKind, abv: Double? = nil, substitutes: [Substitute] = []) -> Ingredient {
            Ingredient(id: id, name: id.rawValue, nameEn: id.rawValue, kind: kind, abv: abv, substitutes: substitutes,
                       vessel: .tallBottle, color: "#FFFFFF")
        }
        func recipe(_ id: String, _ items: [RecipeItem], nonAlcoholic: Bool = false, cocktailID: String? = nil) -> Recipe {
            Recipe(id: id, name: id, nameEn: id, tagline: "", base: nil, items: items, method: .build, glass: .highball, ice: .cubes,
                   garnish: [], steps: ["x"], flavors: [.refreshing], look: DrinkLook(colors: ["#FFFFFF"]), source: .classic,
                   cocktailID: cocktailID, nonAlcoholic: nonAlcoholic)
        }
        return Catalog(
            ingredients: [
                ingredient("vodka", .spirit, abv: 0.4),
                ingredient("ginger_beer", .soda),
                ingredient("lime_juice", .juice),
                ingredient("orgeat", .syrup, substitutes: [Substitute(id: "amaretto", note: "含酒精")]),
                ingredient("amaretto", .liqueur, abv: 0.28),
            ],
            products: [],
            recipes: [
                recipe("mule", [RecipeItem("vodka", Amount(45, .ml)), RecipeItem("ginger_beer", Amount(120, .ml)), RecipeItem("lime_juice", Amount(10, .ml))]),
                recipe("virgin_mule", [RecipeItem("ginger_beer", Amount(120, .ml)), RecipeItem("lime_juice", Amount(20, .ml))], nonAlcoholic: true),
                recipe("almond_fizz", [RecipeItem("orgeat", Amount(20, .ml)), RecipeItem("ginger_beer", Amount(120, .ml))], nonAlcoholic: true),
            ]
        )
    }()

    @Test func keptOffTheMainMenuAndTheMakeableCountByDefault() {
        let menu = MenuBuilder(catalog: Self.catalog).menu(for: Pantry(owned: ["vodka", "ginger_beer", "lime_juice"]))
        #expect(menu.all.map(\.id) == ["mule"])
        #expect(menu.ready.map(\.id) == ["mule"])
        #expect(menu.almost.isEmpty)
        #expect(Set(menu.nonAlcoholic.map(\.id)) == ["virgin_mule", "almond_fizz"])
        #expect(menu.nonAlcoholic.first { $0.id == "virgin_mule" }?.canMake == true)
    }

    @Test func includedOnRequestLikeAnyOtherDrink() {
        let menu = MenuBuilder(catalog: Self.catalog).menu(for: Pantry(owned: ["ginger_beer", "lime_juice"]), includesNonAlcoholic: true)
        #expect(Set(menu.all.map(\.id)) == ["mule", "virgin_mule", "almond_fizz"])
        #expect(menu.ready.map(\.id) == ["virgin_mule"])
        #expect(Set(menu.almost.map(\.id)) == ["mule", "almond_fizz"])
        #expect(menu.nonAlcoholic.isEmpty)
    }

    @Test func aPersonalVersionFollowsItsDrink() {
        var mine = Self.catalog.recipe("virgin_mule")!
        mine.id = "personal_virgin_mule"
        mine.isNonAlcoholic = false
        let catalog = Catalog(ingredients: Array(Self.catalog.ingredients.values), products: [], recipes: Self.catalog.recipes + [mine])
        let menu = MenuBuilder(catalog: catalog).menu(for: Pantry(owned: ["ginger_beer", "lime_juice"]),
                                                      preferred: ["virgin_mule": "personal_virgin_mule"])
        #expect(menu.ready.isEmpty)
        #expect(menu.nonAlcoholic.map(\.id).contains("personal_virgin_mule"))
    }

    @Test func neverMadeWithAStandInThatHasAlcohol() {
        let matcher = Matcher(catalog: Self.catalog)
        let pantry = Pantry(owned: ["amaretto", "ginger_beer"])
        let fizz = matcher.match(Self.catalog.recipe("almond_fizz")!, pantry: pantry)
        #expect(fizz.lines[0].status == .missing)
        // The same stand-in is still fine for a drink with alcohol.
        let line = RecipeItem("orgeat", Amount(20, .ml))
        #expect(matcher.status(of: line, index: matcher.index(for: pantry)) == .substitute(with: "amaretto", note: "含酒精"))
    }

    @Test func bottleAdviceCountsThemOnlyOnRequest() {
        let advisor = NextBottleAdvisor(catalog: Self.catalog)
        let pantry = Pantry(owned: ["lime_juice"])
        // Ginger beer only unlocks the alcohol-free mule, which is off the menu.
        #expect(advisor.suggestions(for: pantry).isEmpty)
        let included = advisor.suggestions(for: pantry, includesNonAlcoholic: true)
        #expect(included.first?.ingredient == "ginger_beer")
        #expect(included.first?.unlocks.map(\.id) == ["virgin_mule"])
    }

    @Test func notLowInAlcoholButWithout() {
        let recipe = Self.catalog.recipe("virgin_mule")!
        let strength = StrengthEstimator(catalog: Self.catalog).estimate(recipe)
        #expect(strength.abv == 0)
        #expect(!Mood.gentle.matches(recipe, strength: strength))
    }

    @Test func bittersAndAnyABVCountAsAlcohol() {
        let catalog = Catalog(
            ingredients: [
                Ingredient(id: "bitters", name: "苦精", nameEn: "Bitters", kind: .bitters, vessel: .dasher, color: "#FFFFFF"),
                Ingredient(id: "aged_rum", name: "陈年朗姆", nameEn: "Aged rum", kind: .spirit, parent: "rum", vessel: .roundBottle, color: "#FFFFFF"),
                Ingredient(id: "rum", name: "朗姆", nameEn: "Rum", kind: .spirit, abv: 0.4, vessel: .roundBottle, color: "#FFFFFF"),
                Ingredient(id: "soda", name: "苏打水", nameEn: "Soda", kind: .soda, vessel: .can, color: "#FFFFFF"),
            ],
            products: [], recipes: []
        )
        #expect(catalog.containsAlcohol("bitters"))
        #expect(catalog.containsAlcohol("aged_rum"))
        #expect(!catalog.containsAlcohol("soda"))
    }
}
