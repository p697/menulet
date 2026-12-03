import Catalog
import Engine
import Testing
@testable import Screens

struct LocalizedFollowPlanTests {
    @Test func collectionsRespondToLanguageChangesWithoutRecreatingTheCatalog() {
        let collection = MenuCollection.starter
        let chinese = L10n.$override.withValue("zh-Hans") { collection.title }
        let english = L10n.$override.withValue("en") { collection.title }
        #expect(chinese == "新手入门")
        #expect(english != chinese)
        #expect(L10n.$override.withValue("zh-Hans") { collection.title } == chinese)
    }

    @Test func translationKeepsMeasuresTimersAndToolsOnTheSameSteps() {
        let catalog = Catalog.shared
        for recipe in catalog.recipes {
            let lines = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
            let model = FollowAlongScreen.Model(recipe: recipe, strength: StrengthEstimator(catalog: catalog).estimate(recipe), servings: 2, lines: lines, catalog: catalog)
            let source = L10n.$override.withValue("zh-Hans") { FollowPlan(model) }
            for locale in L10n.languages where locale.id != "zh-Hans" {
                L10n.$override.withValue(locale.id) {
                    let translated = FollowPlan(model)
                    #expect(translated.steps.map(\.seconds) == source.steps.map(\.seconds))
                    #expect(translated.steps.map(\.tool) == source.steps.map(\.tool))
                    #expect(translated.steps.map { $0.measures.map(\.id) } == source.steps.map { $0.measures.map(\.id) })
                    #expect(translated.perGlass == source.perGlass)
                }
            }
        }
    }

    @Test func traditionalStepsDoNotRestoreSimplifiedIngredientAliases() throws {
        let catalog = Catalog.shared
        let recipe = try #require(catalog.recipe("cuba_libre"))
        let lines = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
        let model = FollowAlongScreen.Model(recipe: recipe, strength: StrengthEstimator(catalog: catalog).estimate(recipe), servings: 1, lines: lines, catalog: catalog)
        try L10n.$override.withValue("zh-Hant") {
            let plan = FollowPlan(model)
            let rum = try #require(plan.steps.flatMap(\.measures).first { $0.ingredient == IngredientID("white_rum") })
            #expect(rum.useName == catalog["white_rum"]?.name)
            #expect(!rum.useName.contains("朗姆"))
        }
    }
}
