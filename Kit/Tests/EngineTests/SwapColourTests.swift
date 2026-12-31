import Catalog
import Testing
@testable import Engine

/// A swap that takes the colour away is told from one that only changes the taste.
struct SwapColourTests {
    private let builder = MenuBuilder(catalog: .shared)

    /// Everything the recipe asks for, but with `swap` where `missing` belongs.
    private func summary(_ id: String, _ missing: IngredientID, _ swap: IngredientID) throws -> DrinkSummary {
        let recipe = try #require(Catalog.shared.recipe(id))
        try #require(recipe.items.contains { $0.ingredient == missing })
        return builder.summary(for: recipe, pantry: Pantry(owned: Set(recipe.items.map(\.ingredient)).subtracting([missing]).union([swap])))
    }

    @Test(arguments: ["angelo_azzurro", "blue_lagoon", "blue_hawaii", "china_blue"])
    func blueDrinksAreNotBlueWithoutTheirBlue(id: String) throws {
        let drink = try summary(id, "blue_curacao", "triple_sec")
        #expect(drink.canMake && drink.losesColour)
    }

    @Test func aSwapOfTheSameColourKeepsIt() throws {
        #expect(try !summary("negroni", "campari", "aperol").losesColour)
        #expect(try !summary("mojito", "lime_juice", "lemon_juice").losesColour)
        // A few drops tint nothing, and a passion fruit's skin is not its juice.
        #expect(try !summary("sazerac", "peychauds_bitters", "angostura_bitters").losesColour)
        #expect(try !summary("hurricane", "passion_fruit_syrup", "passion_fruit").losesColour)
    }

    @Test func nothingSwappedLosesNothing() throws {
        let recipe = try #require(Catalog.shared.recipe("angelo_azzurro"))
        #expect(!builder.summary(for: recipe, pantry: Pantry(owned: Set(recipe.items.map(\.ingredient)))).losesColour)
    }
}
