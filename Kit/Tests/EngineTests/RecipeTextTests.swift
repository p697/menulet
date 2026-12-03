import Catalog
import Foundation
import Testing
@testable import Engine

struct RecipeTextTests {
    let catalog = Catalog.shared

    @Test func fractionsAndMetricAmounts() {
        let result = RecipeText.parse("""
        My Sour
        1½ oz Bourbon
        ¾ oz lemon juice
        22.5 ml simple syrup
        3 cl gin
        1 1/2 tsp honey
        2 dashes Angostura bitters
        1 barspoon sugar
        """, catalog: catalog)
        #expect(result.name == "My Sour")
        #expect(result.lines.count == 7)
        #expect(result.lines[0].amount == Amount(1.5 * Serving.millilitresPerOunce, .ml))
        #expect(result.lines[1].amount == Amount(0.75 * Serving.millilitresPerOunce, .ml))
        #expect(result.lines[2].amount == Amount(22.5, .ml))
        #expect(result.lines[3].amount == Amount(30, .ml))
        #expect(result.lines[4].amount == Amount(1.5, .tsp))
        #expect(result.lines[5].amount == Amount(2, .dash))
        #expect(result.lines[6].amount == Amount(1, .barspoon))
        #expect(result.lines.allSatisfy { $0.ingredient != nil })
    }

    @Test func chineseAndServingNormalization() {
        let result = RecipeText.parse("""
        我的金酸
        2 杯
        金酒 90毫升
        柠檬汁 3厘升
        糖浆 半茶匙
        做法：
        加冰摇匀，滤入碟形杯。
        装饰：柠檬皮
        来源：https://example.com/recipe
        """, catalog: catalog)
        #expect(result.servings == 2)
        #expect(result.lines.map(\.ingredient) == ["gin", "lemon_juice", "simple_syrup"])
        #expect(result.lines.map(\.amount) == [Amount(45, .ml), Amount(15, .ml), Amount(0.25, .tsp)])
        #expect(result.method == .shake)
        #expect(result.glass == .coupe)
        #expect(result.garnish == [.lemonTwist])
        #expect(result.steps == ["加冰摇匀,滤入碟形杯。"])
        #expect(result.sourceURL == "https://example.com/recipe")
    }

    @Test func unknownAndMissingAmountsStayUnresolved() {
        let result = RecipeText.parse("""
        My Drink
        gin
        1 oz Bittermens Xocolatl
        top with soda water
        1-2 oz rum
        -1 oz vodka
        0 ml lemon juice
        """, catalog: catalog)
        #expect(result.lines.count == 6)
        #expect(result.lines[0].ingredient == "gin")
        #expect(result.lines[0].amount == nil)
        #expect(result.lines[1].ingredient == nil)
        #expect(result.lines[1].amount == Amount(Serving.millilitresPerOunce, .ml))
        #expect(result.lines[2].unit == .topUp)
        #expect(result.lines[2].amount == nil)
        #expect(result.lines.suffix(3).allSatisfy { $0.amount == nil })
    }

    @Test func partsNeedAnExplicitSize() {
        let result = RecipeText.parse("Ratio drink\n2 parts gin\n1 part lemon juice", catalog: catalog)
        #expect(result.lines[0].parts == 2)
        #expect(result.lines[0].amount == nil)
        #expect(result.lines[0].resolvedAmount(partMillilitres: nil) == nil)
        #expect(result.lines[0].resolvedAmount(partMillilitres: 20) == Amount(40, .ml))
        #expect(result.lines[1].resolvedAmount(partMillilitres: 20) == Amount(20, .ml))
        #expect(result.lines[0].resolvedAmount(partMillilitres: -1) == nil)
    }

    @Test func duplicateIngredientsAreNotDeduplicated() {
        let result = RecipeText.parse("Split base\n30 ml gin\n15 ml gin", catalog: catalog)
        #expect(result.lines.count == 2)
        #expect(result.lines.map(\.amount) == [Amount(30, .ml), Amount(15, .ml)])
    }

    @Test func titleNumbersOptionalLinesAndRanges() {
        let result = RecipeText.parse("French 75\n30 ml gin\n2 dashes bitters (optional)\n1 to 2 oz lemon juice", catalog: catalog)
        #expect(result.name == "French 75")
        #expect(result.lines.count == 3)
        #expect(result.lines[1].optional)
        #expect(result.lines[2].amount == nil)
    }

    @Test func servingIceIsNotOverwrittenByMixingIce() {
        let result = RecipeText.parse("Martini\n60 ml gin\nIce: none\nShake with ice cubes and strain into a martini glass.", catalog: catalog)
        #expect(result.ice == Ice.none)
        #expect(result.glass == .martini)
    }

    @Test func sphericalServingIceSurvivesImportAndRecipeRoundTrip() throws {
        for label in ["大球冰", "Large ice sphere", "Ice ball"] {
            let parsed = RecipeText.parse("Godfather\n45 ml scotch\nIce: \(label)", catalog: catalog)
            #expect(parsed.ice == .sphere)
        }
        let recipe = try #require(catalog.recipe("godfather"))
        let decoded = try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(recipe))
        #expect(decoded.ice == .sphere)
        let parsed = RecipeText.parse(RecipeText.format(decoded, catalog: catalog, ounces: false), catalog: catalog)
        #expect(parsed.ice == .sphere)
    }

    @Test func metricFormatRoundTrip() throws {
        try L10n.$override.withValue("en") {
            let recipe = try #require(catalog.recipe("negroni"))
            let text = RecipeText.format(recipe, catalog: catalog, servings: 2, ounces: false)
            let parsed = RecipeText.parse(text, catalog: catalog)
            #expect(parsed.name == recipe.name)
            #expect(parsed.servings == 2)
            #expect(parsed.lines.compactMap(\.ingredient) == recipe.items.map(\.ingredient))
            #expect(parsed.lines.compactMap(\.amount) == recipe.items.map(\.amount))
            #expect(parsed.method == recipe.method)
            #expect(parsed.glass == recipe.glass)
            #expect(parsed.ice == recipe.ice)
        }
    }

    @Test func ounceFormatUsesTheSharedBarMeasures() throws {
        try L10n.$override.withValue("en") {
            let recipe = try #require(catalog.recipe("negroni"))
            let text = RecipeText.format(recipe, catalog: catalog, ounces: true)
            #expect(text.contains(Serving.text(for: recipe.items[0].amount, ounces: true)))
            let parsed = RecipeText.parse(text, catalog: catalog)
            #expect(parsed.lines.count == recipe.items.count)
            #expect(parsed.lines.allSatisfy { $0.amount != nil })
        }
    }

    @Test(arguments: ["en", "zh-Hans"], ["cuba_libre", "tom_collins", "negroni", "caipirinha"])
    func copiedRecipesKeepTheirIngredientsStepsAndGarnishes(_ language: String, _ recipeID: String) throws {
        try L10n.$override.withValue(language) {
            let recipe = try #require(catalog.recipe(recipeID))
            let parsed = RecipeText.parse(RecipeText.format(recipe, catalog: catalog, ounces: false), catalog: catalog)
            #expect(parsed.lines.map(\.ingredient) == recipe.items.map { Optional($0.ingredient) })
            #expect(parsed.lines.map(\.amount) == recipe.items.map { Optional($0.amount) })
            #expect(parsed.lines.map(\.optional) == recipe.items.map(\.optional))
            #expect(parsed.steps == recipe.steps.map { $0.precomposedStringWithCompatibilityMapping })
            #expect(parsed.garnish == recipe.garnish)
        }
    }

    @Test(arguments: ["en", "zh-Hans"], [1, 2])
    func copiedPieceAmountsKeepTheirUnitAndServingSize(_ language: String, _ servings: Int) throws {
        try L10n.$override.withValue(language) {
            let recipe = try #require(catalog.recipe("caipirinha"))
            let text = RecipeText.format(recipe, catalog: catalog, servings: servings, ounces: false)
            if language == "en" { #expect(text.contains(servings == 1 ? "1 item " : "2 items ")) }
            let parsed = RecipeText.parse(text, catalog: catalog)
            #expect(parsed.servings == Double(servings))
            #expect(parsed.lines.map(\.amount) == recipe.items.map { Optional($0.amount) })
        }
    }

    @Test(arguments: ["en", "zh-Hans"], Garnish.allCases)
    func everyCopiedGarnishIsRecognized(_ language: String, _ garnish: Garnish) throws {
        try L10n.$override.withValue(language) {
            var recipe = try #require(catalog.recipe("negroni"))
            recipe.garnish = [garnish]
            recipe.steps = []
            let parsed = RecipeText.parse(RecipeText.format(recipe, catalog: catalog, ounces: false), catalog: catalog)
            // Existing English copy calls both orange shapes “Orange slice”; the plain text has no further distinction.
            let expected: Garnish = language == "en" && garnish == .orangeWheel ? .orangeSlice : garnish
            #expect(parsed.garnish == [expected])
        }
    }

    @Test func ingredientTopUpsAndInstructionTopUpsStayInTheirOwnSections() {
        let parsed = RecipeText.parse("""
        My Highball
        Ingredients:
        45 ml gin
        top with soda water
        Instructions:
        Top with soda water and stir gently.
        补满苏打水，轻轻搅一下。
        """, catalog: catalog)
        #expect(parsed.lines.count == 2)
        #expect(parsed.lines[1].ingredient == "soda_water")
        #expect(parsed.lines[1].unit == .topUp)
        #expect(parsed.lines[1].amount == nil)
        #expect(parsed.steps == ["Top with soda water and stir gently.", "补满苏打水,轻轻搅一下。"])
    }

    @Test func explicitOrangeWheelsStayDistinctFromSlices() {
        let wheel = RecipeText.parse("My drink\n30 ml gin\nGarnish: orange wheel", catalog: catalog)
        let slice = RecipeText.parse("My drink\n30 ml gin\nGarnish: orange slice", catalog: catalog)
        #expect(wheel.garnish == [.orangeWheel])
        #expect(slice.garnish == [.orangeSlice])
    }

    @Test func garnishNamesDoNotMatchPiecesOfOtherNames() {
        let pineapple = RecipeText.parse("My drink\n30 ml gin\nGarnish: pineapple slice", catalog: catalog)
        let strawberry = RecipeText.parse("My drink\n30 ml gin\nGarnish: strawberry", catalog: catalog)
        let jasmine = RecipeText.parse("My drink\n30 ml gin\nGarnish: jasmine flower", catalog: catalog)
        #expect(pineapple.garnish == [.pineapple])
        #expect(strawberry.garnish == [.strawberry])
        #expect(jasmine.garnish == [.jasmine])
    }

    @Test(arguments: ["en", "zh-Hans"])
    func currentCopyRoundTripsTechniqueTopUpAndOptional(_ language: String) throws {
        try L10n.$override.withValue(language) {
            let recipe = try #require(catalog.recipe("gin_tonic"))
            let text = RecipeText.format(recipe, catalog: catalog, ounces: false)
            if language == "en" {
                #expect(text.contains("\n1 drink\n"))
                #expect(text.contains("\nTechnique: Build\n"))
                #expect(text.contains("\nMethod:\n"))
                #expect(text.contains("Fill to top (about 120 ml)"))
                #expect(!text.contains("1 servings"))
            }
            let parsed = RecipeText.parse(text, catalog: catalog)
            #expect(parsed.lines.compactMap(\.ingredient) == recipe.items.map(\.ingredient))
            #expect(parsed.lines.compactMap(\.amount) == recipe.items.map(\.amount))
            #expect(parsed.lines.map(\.optional) == recipe.items.map(\.optional))
            #expect(parsed.method == recipe.method)
            #expect(parsed.steps == recipe.steps.map { $0.precomposedStringWithCompatibilityMapping })
        }
    }

    @Test(arguments: L10n.languages.map(\.id))
    func exportedCountAndOptionalFollowEveryLanguage(_ language: String) throws {
        try L10n.$override.withValue(language) {
            let recipe = try #require(catalog.recipe("gin_tonic"))
            for count in [1, 2] {
                let text = RecipeText.format(recipe, catalog: catalog, servings: count, ounces: false)
                #expect(text.components(separatedBy: "\n")[1] == L10n.count("{0} 杯", count))
                #expect(text.contains(" (" + L10n.tr("可选") + ")"))
            }
        }
    }

    @Test func oversizedPasteIsNeverPartiallyAccepted() {
        let result = RecipeText.parse(String(repeating: "30 ml gin\n", count: 251), catalog: catalog)
        #expect(result.tooLong)
        #expect(result.lines.isEmpty)
    }
}
