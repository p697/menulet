import Catalog
import Testing
@testable import Engine

private func ingredient(_ id: IngredientID, parent: IngredientID? = nil, abv: Double? = nil, substitutes: [Substitute] = []) -> Ingredient {
    Ingredient(id: id, name: id.rawValue, nameEn: id.rawValue, kind: abv == nil ? .juice : .spirit, parent: parent, abv: abv,
               substitutes: substitutes, vessel: .tallBottle, color: "#FFFFFF")
}

private func recipe(_ id: String, _ items: [RecipeItem], method: Method = .build, ice: Ice = .cubes) -> Recipe {
    Recipe(id: id, name: id, nameEn: id, tagline: "", base: nil, items: items, method: method, glass: .rocks, ice: ice,
           garnish: [], steps: ["x"], flavors: [.sour], look: DrinkLook(colors: ["#FFFFFF"]), source: .classic)
}

private let fixture = Catalog(
    ingredients: [
        ingredient("gin", abv: 0.4),
        ingredient("london_dry_gin", parent: "gin", abv: 0.4),
        ingredient("whiskey", abv: 0.4),
        ingredient("bourbon", parent: "whiskey", abv: 0.45),
        ingredient("rye", parent: "whiskey", abv: 0.45),
        ingredient("lime_juice", substitutes: [Substitute(id: "lemon_juice", note: "酸感更圆润")]),
        ingredient("lemon_juice"),
        ingredient("syrup"),
        ingredient("campari", abv: 0.25),
        ingredient("vermouth", abv: 0.16),
    ],
    products: [],
    recipes: [
        recipe("gimlet", [RecipeItem("london_dry_gin", Amount(60, .ml)), RecipeItem("lime_juice", Amount(20, .ml)), RecipeItem("syrup", Amount(15, .ml))], method: .shake, ice: .none),
        recipe("negroni", [RecipeItem("gin", Amount(30, .ml)), RecipeItem("campari", Amount(30, .ml)), RecipeItem("vermouth", Amount(30, .ml))], method: .stir),
        recipe("boulevardier", [RecipeItem("bourbon", Amount(45, .ml)), RecipeItem("campari", Amount(30, .ml)), RecipeItem("vermouth", Amount(30, .ml))], method: .stir),
        recipe("whiskey_lime", [RecipeItem("whiskey", Amount(45, .ml)), RecipeItem("lime_juice", Amount(20, .ml)), RecipeItem("syrup", Amount(10, .ml), optional: true)]),
    ]
)

@Suite struct MatcherTests {
    let matcher = Matcher(catalog: fixture)

    @Test func generalOwnershipNeedsConfirmationForSpecificRequirement() {
        let match = matcher.match(fixture.recipe("gimlet")!, pantry: Pantry(owned: ["gin", "lime_juice", "syrup"]))
        #expect(!match.canMake)
        #expect(match.lines[0].status == .uncertain("gin"))
    }

    @Test func specificOwnershipCoversGeneralRequirement() {
        let match = matcher.match(fixture.recipe("negroni")!, pantry: Pantry(owned: ["london_dry_gin", "campari", "vermouth"]))
        #expect(match.canMake)
        #expect(match.lines[0].status == .have("london_dry_gin"))
    }

    @Test func explicitSubstituteIsUsed() {
        let match = matcher.match(fixture.recipe("gimlet")!, pantry: Pantry(owned: ["london_dry_gin", "lemon_juice", "syrup"]))
        #expect(match.canMake)
        #expect(match.usesSubstitute)
        #expect(match.lines[1].status == .substitute(with: "lemon_juice", note: "酸感更圆润"))
    }

    @Test func siblingNeedsAnExplicitSubstitutionRule() {
        let match = matcher.match(fixture.recipe("boulevardier")!, pantry: Pantry(owned: ["rye", "campari", "vermouth"]))
        #expect(!match.canMake)
        #expect(!match.usesSubstitute)
    }

    @Test func optionalLinesNeverBlock() {
        let match = matcher.match(fixture.recipe("whiskey_lime")!, pantry: Pantry(owned: ["bourbon", "lime_juice"]))
        #expect(match.canMake)
        #expect(match.lines[2].status == .optionalMissing)
    }

    @Test func countsMissingLines() {
        let match = matcher.match(fixture.recipe("negroni")!, pantry: Pantry(owned: ["gin"]))
        #expect(match.missing == ["campari", "vermouth"])
    }
}

@Suite struct NextBottleTests {
    @Test func purchasesKeepCatalogOrderAndRecheckIndirectMatches() {
        func drink(_ id: String, _ ingredients: IngredientID...) -> Recipe {
            recipe(id, ingredients.map { RecipeItem($0, Amount(20, .ml)) })
        }
        let whole = drink("whole", "lemon")
        let juice = drink("juiced", "juice")
        var variation = juice
        variation.id = "another_version"
        let tart = drink("tart", "lime")
        let both = drink("both", "lemon", "juice")
        let mixed = drink("mixed", "lime", "spirit")
        let base = drink("base", "spirit")
        let specific = drink("specific", "spirit", "gin")
        let sweet = drink("sweet", "syrup", "lemon")
        var virgin = drink("virgin", "syrup")
        virgin.isNonAlcoholic = true
        let catalog = Catalog(ingredients: [
            Ingredient(id: "lemon", name: "Lemon", nameEn: "", kind: .fruit,
                       provides: ["juice"], vessel: .fruit, color: "#FFFFFF"),
            ingredient("juice"),
            ingredient("lime", substitutes: [Substitute(id: "juice", note: nil)]),
            ingredient("spirit", abv: 0.4),
            ingredient("gin", parent: "spirit", abv: 0.4, substitutes: [Substitute(id: "stock", note: nil)]),
            ingredient("stock", abv: 0.4),
            ingredient("syrup", substitutes: [Substitute(id: "spirit", note: nil)]),
        ], products: [], recipes: [whole, juice, variation, tart, both, mixed, base, specific, sweet, virgin])
        // Stock can stand in for gin until a generic spirit triggers confirmation.
        // A spirit can stand in for syrup only in the alcoholic drink.
        let advisor = NextBottleAdvisor(catalog: catalog)
        let pantry = Pantry(owned: ["stock"])
        let expected: [BottleSuggestion] = [
            .init(ingredient: "lemon", unlocks: [whole, juice, tart, both], nearer: [mixed, sweet]),
            .init(ingredient: "gin", unlocks: [base, specific], nearer: [mixed, sweet]),
            .init(ingredient: "juice", unlocks: [juice, tart], nearer: [both, mixed]),
            .init(ingredient: "spirit", unlocks: [base], nearer: [mixed, sweet]),
            .init(ingredient: "lime", unlocks: [tart], nearer: [mixed]),
            .init(ingredient: "syrup", unlocks: [virgin], nearer: [sweet]),
        ]
        #expect(advisor.suggestions(for: pantry, limit: 10, includesNonAlcoholic: true) == expected)
        #expect(advisor.suggestions(for: pantry, limit: 10) == Array(expected.dropLast()))
    }

    @Test func suggestsTheBottleThatUnlocksMost() {
        let advisor = NextBottleAdvisor(catalog: fixture)
        let pantry = Pantry(owned: ["gin", "bourbon", "vermouth", "lime_juice"])
        let top = advisor.suggestions(for: pantry).first
        #expect(top?.ingredient == "campari")
        #expect(Set(top?.unlocks.map(\.id) ?? []) == ["negroni", "boulevardier"])
    }

    @Test func ordinaryCategoriesRemainPurchaseCandidates() {
        let advisor = NextBottleAdvisor(catalog: fixture)
        #expect(advisor.purchasable(for: "whiskey").sorted() == ["bourbon", "rye", "whiskey"])
        #expect(advisor.purchasable(for: "campari") == ["campari"])
    }

    @Test func noSuggestionWhenNothingIsClose() {
        let advisor = NextBottleAdvisor(catalog: fixture)
        #expect(advisor.suggestions(for: Pantry()).isEmpty)
    }
}

@Suite struct StrengthTests {
    @Test func stirredNegroniLandsAroundTwentyPercent() {
        let strength = StrengthEstimator(catalog: fixture).estimate(fixture.recipe("negroni")!)
        #expect((0.17...0.23).contains(strength.abv))
    }

    @Test func shakenDrinkIsMoreDilutedThanItsStartingMix() {
        let strength = StrengthEstimator(catalog: fixture).estimate(fixture.recipe("gimlet")!)
        #expect((0.13...0.22).contains(strength.abv))
        #expect(strength.volume > 95)
    }
}

@Suite struct ServingTests {
    @Test func formatsAndScalesAmounts() {
        L10n.$override.withValue("zh-Hans") {
            #expect(Serving.text(for: Amount(45, .ml), ounces: false) == "45 ml")
            #expect(Serving.text(for: Amount(22.5, .ml), ounces: false) == "22.5 ml")
            #expect(Serving.text(for: Amount(45, .ml), servings: 4, ounces: false) == "180 ml")
            #expect(Serving.text(for: Amount(2, .dash), servings: 3) == "6 抖")
            #expect(Serving.text(for: Amount(120, .topUp), ounces: false) == "加满（约 120 ml）")
        }
    }
}

@Suite struct ProvidesAndCollapseTests {
    static let catalog = Catalog(
        ingredients: [
            Ingredient(id: "lemon_juice", name: "柠檬汁", nameEn: "Lemon juice", kind: .juice, vessel: .smallBottle, color: "#FFFFFF"),
            Ingredient(id: "lemon", name: "柠檬", nameEn: "Lemon", kind: .fruit, provides: ["lemon_juice"], vessel: .fruit, color: "#FFFFFF"),
            Ingredient(id: "whiskey", name: "威士忌", nameEn: "Whiskey", kind: .spirit, abv: 0.4, vessel: .squareBottle, color: "#FFFFFF"),
            Ingredient(id: "bourbon", name: "波本", nameEn: "Bourbon", kind: .spirit, parent: "whiskey", abv: 0.45, vessel: .squareBottle, color: "#FFFFFF"),
            Ingredient(id: "rye", name: "黑麦", nameEn: "Rye", kind: .spirit, parent: "whiskey", abv: 0.45, vessel: .squareBottle, color: "#FFFFFF"),
            Ingredient(id: "syrup", name: "糖浆", nameEn: "Syrup", kind: .syrup, vessel: .syrupBottle, color: "#FFFFFF"),
        ],
        products: [],
        recipes: [
            Recipe(id: "sour", name: "酸", nameEn: "Sour", tagline: "", base: nil,
                   items: [RecipeItem("whiskey", Amount(60, .ml)), RecipeItem("lemon_juice", Amount(30, .ml)), RecipeItem("syrup", Amount(20, .ml))],
                   method: .shake, glass: .rocks, ice: .cubes, garnish: [], steps: ["x"], flavors: [.sour], look: DrinkLook(colors: ["#FFFFFF"]), source: .classic),
            Recipe(id: "smash", name: "碎", nameEn: "Smash", tagline: "", base: nil,
                   items: [RecipeItem("whiskey", Amount(60, .ml)), RecipeItem("lemon", Amount(1, .wedge))],
                   method: .muddle, glass: .rocks, ice: .crushed, garnish: [], steps: ["x"], flavors: [.sour], look: DrinkLook(colors: ["#FFFFFF"]), source: .classic),
        ]
    )

    @Test func freshFruitGivesJuiceButNotTheOtherWayRound() {
        let matcher = Matcher(catalog: Self.catalog)
        let withLemon = matcher.match(Self.catalog.recipe("sour")!, pantry: Pantry(owned: ["bourbon", "lemon", "syrup"]))
        #expect(withLemon.canMake)
        #expect(!withLemon.usesSubstitute)
        let withJuice = matcher.match(Self.catalog.recipe("smash")!, pantry: Pantry(owned: ["bourbon", "lemon_juice"]))
        #expect(withJuice.missing == ["lemon"])
    }

    @Test func interchangeableVarietiesCollapseIntoTheirCategory() {
        let suggestions = NextBottleAdvisor(catalog: Self.catalog).suggestions(for: Pantry(owned: ["lemon", "syrup"]))
        #expect(suggestions.first?.ingredient == "whiskey")
        #expect(!suggestions.contains { $0.ingredient == "bourbon" || $0.ingredient == "rye" })
    }

    @Test func staplesAlwaysResolve() {
        #expect(Self.catalog["water"]?.canonicalName == "水")
    }
}

@Suite struct ServingFormattingTests {
    @Test func singleServingAndBatchesKeepExactRatios() {
        L10n.$override.withValue("zh-Hans") {
            #expect(Serving.text(for: Amount(52.5, .ml), ounces: false) == "52.5 ml")
            #expect(Serving.text(for: Amount(22.5, .ml), servings: 3, ounces: false) == "67.5 ml")
            #expect(Serving.text(for: Amount(11.25, .ml), ounces: false) == "11.25 ml")
            #expect(Serving.text(for: Amount(0.25, .barspoon)) == "¼ 吧勺")
            #expect(Serving.text(for: Amount(1.5, .tsp)) == "1½ 茶匙")
            #expect(Serving.text(for: Amount(4, .sprig)) == "4 枝")
        }
    }
}

@Suite struct BundledSuggestionTests {
    @Test func scotchVarietiesDoNotCrowdOutWhiskey() throws {
        let catalog = try Catalog.bundled()
        let suggestions = NextBottleAdvisor(catalog: catalog).suggestions(for: Pantry(owned: ["cola"]), limit: 6)
        let ids = suggestions.map(\.ingredient)
        #expect(!(ids.contains("scotch") && ids.contains("whiskey")), "\(ids)")
    }

    /// Each row names one bottle, and buying it makes every drink the row lists: bitters, syrup and soda would get an
    /// Old Fashioned from bourbon, not from any whiskey.
    @Test func eachSuggestionMakesWhatItPromises() throws {
        let catalog = try Catalog.bundled()
        let matcher = Matcher(catalog: catalog)
        let cabinets: [Set<IngredientID>] = [["angostura_bitters", "simple_syrup", "soda_water"], ["cola"], ["simple_syrup", "lime_juice"],
                                             ["gin", "campari", "lemon", "tonic_water"]]
        for owned in cabinets {
            let suggestions = NextBottleAdvisor(catalog: catalog).suggestions(for: Pantry(owned: owned), limit: 6)
            let ids = suggestions.map(\.ingredient)
            #expect(Set(ids).count == ids.count, "\(owned.sorted()): \(ids)")
            let broken = suggestions.flatMap { suggestion in
                let index = matcher.index(for: Pantry(owned: owned.union([suggestion.ingredient])))
                return suggestion.unlocks.filter { !matcher.match($0, index: index).canMake }.map { "\(suggestion.ingredient) → \($0.id)" }
            }
            #expect(broken == [], "\(owned.sorted())")
        }
    }
}
