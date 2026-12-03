import Catalog
import Testing
@testable import Xiaojiudan

struct RecipeEntityTests {
    @Test func resolvesPublicVersionsButNotPrivateData() async throws {
        let entities = try await RecipeQuery().entities(for: ["negroni", "sazerac_iba", "personal_secret", "missing"])
        #expect(entities.map(\.id) == ["negroni", "sazerac_iba"])
    }

    @Test func searchesByEnglishNameWithoutNeedingACabinet() async throws {
        let entities = try await L10n.$override.withValue("en") {
            try await RecipeQuery().entities(matching: "Margarita")
        }
        #expect(entities.contains { $0.id == "margarita" })
        #expect(entities.allSatisfy { !$0.id.hasPrefix("personal_") })
    }

    @Test func searchAttributesUseTheLocalizedNameAndExactRecipeLink() throws {
        let recipe = try #require(Catalog.shared.recipe("negroni"))
        L10n.$override.withValue("en") {
            let entity = RecipeEntity(recipe)
            #expect(entity.attributeSet.title == "Negroni")
            #expect(entity.attributeSet.contentURL == AppLink.recipe("negroni"))
        }
    }
}
