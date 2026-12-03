import Catalog
import Testing
@testable import Ink

struct SuggestedLookTests {
    private let catalog = Catalog.shared

    private func look(_ items: [(String, Double, AmountUnit)], method: Method = .shake) -> DrinkLook? {
        DrinkLook.suggested(for: items.map { RecipeItem(IngredientID($0.0), Amount($0.1, $0.2)) }, method: method, catalog: catalog)
    }

    @Test func nothingLiquidSuggestsNothing() {
        #expect(look([]) == nil)
        #expect(look([("mint", 6, .sprig), ("sugar", 1, .cube)]) == nil)
    }

    @Test func aSplashOfCampariReddensTheGlass() throws {
        let gin = try #require(look([("gin", 45, .ml)], method: .stir))
        let red = try #require(look([("gin", 45, .ml), ("campari", 20, .ml)], method: .stir))
        let color = RGB(hex: red.colors[0])
        #expect(color.r > color.g + 0.2 && color.r > color.b + 0.2)
        #expect(RGB(hex: gin.colors[0]).saturation < 0.15)
    }

    @Test func sodasBubbleAndStayClear() throws {
        let highball = try #require(look([("gin", 45, .ml), ("tonic_water", 120, .topUp)], method: .build))
        #expect(highball.bubbles && !highball.foam)
        #expect(highball.opacity < 0.5)
        #expect(highball.fill > 0.8)
        #expect(RGB(hex: highball.colors[0]).luminance > 0.8)
        #expect(try #require(look([("prosecco", 90, .ml), ("aperol", 60, .ml)], method: .build)).bubbles)
    }

    @Test func creamClouds() throws {
        let russian = try #require(look([("vodka", 50, .ml), ("coffee_liqueur", 20, .ml), ("cream", 30, .ml)], method: .build))
        #expect(russian.opacity >= 0.9)
    }

    @Test func shakenEggWhiteWearsAHead() throws {
        let sour = [("bourbon", 45.0, AmountUnit.ml), ("lemon_juice", 25, .ml), ("simple_syrup", 20, .ml), ("egg_white", 20, .ml)]
        #expect(try #require(look(sour, method: .shake)).foam)
        #expect(try #require(look(sour, method: .stir)).foam == false)
    }

    @Test func layersStackInPouringOrder() throws {
        let b52 = try #require(look([("coffee_liqueur", 15, .ml), ("irish_cream", 15, .ml), ("grand_marnier", 15, .ml)], method: .layer))
        #expect(b52.layered)
        #expect(b52.colors == ["coffee_liqueur", "irish_cream", "grand_marnier"].map { catalog[IngredientID($0)]!.color })
    }

    /// Every bundled recipe gets a well-formed look, the same every time.
    @Test func everyCatalogRecipeHasAStableLook() {
        for recipe in catalog.recipes {
            let first = DrinkLook.suggested(for: recipe.items, method: recipe.method, catalog: catalog)
            #expect(first == DrinkLook.suggested(for: recipe.items, method: recipe.method, catalog: catalog))
            for hex in first?.colors ?? [] {
                let wellFormed = hex.wholeMatch(of: /#[0-9A-F]{6}/) != nil
                #expect(wellFormed, "\(recipe.id) \(hex)")
            }
        }
    }
}
