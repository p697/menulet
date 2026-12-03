import Catalog
import Engine
import Testing
@testable import Screens

struct DrinkPickerScopeTests {
    @Test func scopesCombineWithFamilyAndWordsWithoutLosingPersonalVersions() throws {
        let base = Catalog.shared
        let gin = try #require(base.recipe("gin_tonic")), rum = try #require(base.recipe("cuba_libre"))
        let personal = gin.personalVersion(basedOn: "My house drink")
        let catalog = Catalog(ingredients: Array(base.ingredients.values), products: base.products, recipes: base.recipes + [personal])
        let builder = MenuBuilder(catalog: catalog), pantry = Pantry(owned: ["gin", "tonic_water", "lime_juice"])
        let choices = [gin, rum, personal].map { builder.summary(for: $0, pantry: pantry) }
        let page = MenuScreen.Model(drinks: choices, catalog: catalog)
        let own = page.searchBrowse.results(for: .init(query: "gin", filter: .family(.gin), scope: .personal, language: "en"), model: page)
        #expect(own.drinks.map(\.id) == [personal.id])
        let ready = page.searchBrowse.results(for: .init(query: "", filter: nil, scope: .ready), model: page)
        #expect(Set(ready.drinks.map(\.id)) == [gin.id, personal.id])
        let all = page.searchBrowse.results(for: .init(query: "gin", filter: .family(.gin), scope: .all, language: "en"), model: page)
        #expect(Set(all.drinks.map(\.id)) == [gin.id, personal.id])
        #expect(page.searchBrowse.results(for: .init(query: "gin", filter: .family(.rum), scope: .personal, language: "en"), model: page).drinks.isEmpty)
        #expect(page.searchBrowse.results(for: .init(query: "gin", filter: .family(.gin), scope: .personal, language: "en"), model: page).drinks.map(\.id) == [personal.id])
    }

    @Test func filteredCandidateMenuNeverSearchesOutsideItsCapturedPool() throws {
        let catalog = Catalog.shared, builder = MenuBuilder(catalog: .shared)
        let gin = try #require(catalog.recipe("gin_tonic"))
        let page = MenuScreen.Model(drinks: [builder.summary(for: gin, pantry: Pantry())], catalog: catalog)
        for scope in [RecipePickerScope.all, .ready, .personal] {
            #expect(page.searchBrowse.results(for: .init(query: "Cuba Libre", filter: nil, scope: scope, language: "en"), model: page).drinks.isEmpty)
        }
        #expect(page.searchBrowse.results(for: .init(query: "", filter: nil, scope: .ready), model: page).drinks.isEmpty)
        #expect(page.searchBrowse.menuFilters.isEmpty)
    }

    @Test func readyScopePreservesSubstitutionAndConfirmationSemantics() throws {
        let catalog = Catalog.shared, recipe = try #require(catalog.recipe("gin_tonic"))
        let strength = StrengthEstimator(catalog: catalog).estimate(recipe)
        let substitute = DrinkSummary(recipe: recipe, strength: strength, missing: [], usesSubstitute: true)
        #expect(RecipePickerScope.ready.includes(substitute))
        let uncertain = DrinkSummary(recipe: recipe, strength: strength, missing: [], usesSubstitute: false, needsConfirmation: [try #require(catalog["gin"])])
        #expect(!RecipePickerScope.ready.includes(uncertain))
    }
}
