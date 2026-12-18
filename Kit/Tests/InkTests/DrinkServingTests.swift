import Catalog
import SwiftUI
import Testing
@testable import Ink

@MainActor @Suite struct DrinkServingTests {
    @Test func oldSavedLooksDecodeWithoutARaisedHead() throws {
        let data = Data(##"{"colors":["#F6F2E6"],"foam":true}"##.utf8)
        let look = try JSONDecoder().decode(DrinkLook.self, from: data)
        #expect(look.foam && look.foamRise == 0 && !look.straw)
        let ramos = try #require(Catalog.shared.recipe("ramos_gin_fizz"))
        let restored = try JSONDecoder().decode(DrinkLook.self, from: JSONEncoder().encode(ramos.look))
        #expect(restored == ramos.look && restored.foamRise > 0 && restored.straw)
    }

    @Test func counterProofKeepsTheFullServingDescription() {
        for recipe in Catalog.shared.recipes {
            let spec = DrinkSpec(recipe)
            #expect(spec.glass == recipe.glass && spec.ice == recipe.ice)
            #expect(spec.look == recipe.look && spec.garnish == recipe.garnish)
        }
    }

    @Test func requestedServingStylesKeepRecipesAndArtworkInAgreement() throws {
        let fizz = try #require(Catalog.shared.recipe("gin_fizz"))
        #expect(fizz.ice == .cubes && fizz.look.fill >= 0.88)
        for id in ["zombie", "zombie_fruit"] {
            let recipe = try #require(Catalog.shared.recipe(id))
            #expect(recipe.glass == .tiki && recipe.garnish.contains(.pineapple) && recipe.garnish.contains(.mint))
            #expect(DrinkSpec(recipe).garnish == recipe.garnish)
        }
    }
}
