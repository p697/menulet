import Foundation
import Testing
@testable import Catalog

struct LocalizationTests {
    @Test func resolvesSystemLanguageAndRegion() {
        #expect(L10n.languages.count == 19)
        for (requested, expected) in ["en-GB": "en", "zh-TW": "zh-Hant", "zh-Hans-US": "zh-Hans", "ja-JP": "ja",
                                      "zh-Hans-TW": "zh-Hans", "zh-Hant-CN": "zh-Hant",
                                      "es-MX": "es-419", "es-ES": "es", "pt-PT": "pt-PT", "pt-BR": "pt-BR", "ar-EG": "ar"] {
            #expect(L10n.resolve([requested]) == expected)
        }
        #expect(L10n.resolve(["pl-PL", "ja-JP"]) == "ja")
        #expect(L10n.resolve(["pl-PL"]) == "en")
    }

    @Test func interpolationDoesNotReinterpretUserText() {
        L10n.$override.withValue("zh-Hans") {
            #expect(L10n.tr("{1}: {0}", "my {1} recipe", "Name") == "Name: my {1} recipe")
        }
    }

    @Test func cardinalFormsMatchSupportedLanguages() {
        #expect(L10n.pluralCategory(1, language: "en") == "one")
        #expect(L10n.pluralCategory(1.5, language: "en") == "other")
        #expect(L10n.pluralCategory(0.5, language: "fr-FR") == "one")
        #expect(L10n.pluralCategory(21, language: "ru-RU") == "one")
        #expect(L10n.pluralCategory(22, language: "uk-UA") == "few")
        #expect(L10n.pluralCategory(12, language: "ru-RU") == "many")
        #expect(L10n.pluralCategory(1.5, language: "ru-RU") == "other")
        #expect(L10n.pluralCategory(0, language: "ar") == "zero")
        #expect(L10n.pluralCategory(2, language: "ar") == "two")
        #expect(L10n.pluralCategory(7, language: "ar") == "few")
        #expect(L10n.pluralCategory(17, language: "ar") == "many")
    }

    @Test func countSentencesTakeTheReadersPluralForm() {
        L10n.$override.withValue("en") {
            #expect(L10n.count("一共 {0} 杯", 1) == "1 drink logged")
            #expect(L10n.count("一共 {0} 杯", 8) == "8 drinks logged")
            #expect(L10n.count("查看 {1} 的 {0} 杯", 3, "October 2026") == "See 3 drinks from October 2026")
            #expect(L10n.countPieces("一共 {0} 杯 · 最常调 {1}", 1, ["Negroni"]) == ["", " drink logged · Your go-to: Negroni"])
        }
        // CountText sets the number between the pieces: a name containing "{0}" must stay text, not take the count.
        L10n.$override.withValue("zh-Hans") {
            #expect(L10n.countPieces("一共 {0} 杯 · 最常调 {1}", 2, ["我的{0}"]) == ["一共 ", " 杯 · 最常调 我的{0}"])
            #expect(L10n.count("一共 {0} 杯 · 最常调 {1}", 2, "我的{0}") == "一共 2 杯 · 最常调 我的{0}")
        }
    }

    /// Every sentence under `counts` in plurals.json carries each plural form its language uses for whole numbers, so
    /// no language falls back to one form for every count.
    @Test func countSentencesCarryEveryPluralForm() throws {
        struct Manifest: Decodable {
            struct Counts: Decodable { let sources: [Source] }
            struct Source: Decodable { let source: String }
            let counts: Counts
        }
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../docs/localization/plurals.json")
        let sources = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: url)).counts.sources.map(\.source)
        #expect(!sources.isEmpty)
        var missing: [String] = []
        for language in L10n.languages.map(\.id) where language != "zh-Hans" {
            let table = L10n.translations(for: language)
            let categories = Set((0...200).map { L10n.pluralCategory(Double($0), language: language) }).sorted()
            let gaps = sources.filter { source in categories.contains { table[source + "|" + $0] == nil } }
            if !gaps.isEmpty { missing.append("\(language) (\(categories.joined(separator: "/"))): \(gaps.joined(separator: "; "))") }
        }
        #expect(missing.isEmpty, "Count sentences missing plural forms:\n\(missing.joined(separator: "\n"))")
    }

    /// The paper close and back controls are icons: their names are only ever heard, so a missing one goes unseen.
    @Test func closeAndBackAreNamedInEveryLanguage() {
        for language in L10n.languages.map(\.id) where !language.hasPrefix("zh") {
            L10n.$override.withValue(language) {
                for word in ["关闭", "返回"] { #expect(L10n.tr(word) != word, "\(language): \(word)") }
            }
        }
    }

    @Test func englishEchoesOnlyBesideOtherScripts() {
        for language in ["zh-Hans", "zh-Hant", "ja", "ko", "th-TH", "hi-IN", "ar", "ru-RU", "uk-UA"] {
            L10n.$override.withValue(language) {
                #expect(L10n.showsEnglishEcho("Negroni", title: "尼格罗尼"), "\(language)")
                #expect(L10n.showsEnglishEcho("The Menu"))
                #expect(!L10n.showsEnglishEcho("Gin Gin", title: "gin gin"), "\(language)")
            }
        }
        for language in ["en", "de", "es", "es-419", "fr-FR", "it-IT", "pt-BR", "pt-PT", "tr", "vi-VN"] {
            L10n.$override.withValue(language) { #expect(!L10n.showsEnglishEcho("The Menu", title: "Cocktailkarte"), "\(language)") }
        }
    }

    @Test func localizedDecimalInputAndSearchNormalizeWithoutChangingValues() {
        for input in ["30.5", "30,5", "٣٠٫٥", "३०.५"] { #expect(L10n.decimal(input) == 30.5) }
        #expect(L10n.decimal("1,2,3") == nil)
        #expect(L10n.decimal("NaN") == nil)
        L10n.$override.withValue("fr-FR") { #expect(L10n.searchKey("Crème de menthe") == "creme de menthe") }
        L10n.$override.withValue("ja") { #expect(L10n.searchKey("ｺｱﾝﾄﾛｰ") == L10n.searchKey("コアントロー")) }
    }

    @Test func displayLanguageNeverRewritesStoredRecipesOrSnapshots() throws {
        let recipe = try #require(Catalog.shared.recipe("zombie"))
        let snapshot = RecipeSnapshot(recipe: recipe, servings: 2, brands: ["jamaican_rum": "My bottle"], ingredients: Array(Catalog.shared.ingredients.values))
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let source = try L10n.$override.withValue("zh-Hans") { try encoder.encode(snapshot) }
        let drinks = L10n.$override.withValue("zh-Hans") { Catalog.shared.drinks.count }
        for language in L10n.languages {
            try L10n.$override.withValue(language.id) {
                _ = recipe.name; _ = recipe.steps; _ = recipe.story
                #expect(try encoder.encode(snapshot) == source)
                let restored = try JSONDecoder().decode(RecipeSnapshot.self, from: source)
                #expect(restored == snapshot)
                #expect(Catalog.shared.drinks.count == drinks)
            }
        }
    }

    @Test func userAuthoredContentKeepsItsLanguage() throws {
        var personal = try #require(Catalog.shared.recipe("negroni"))
        personal.id = "personal_localization_test"
        personal.name = "我的尼格罗尼"; personal.tagline = "刚刚好"; personal.steps = ["轻轻搅拌。"]
        let custom = Ingredient(id: "custom_localization_test", name: "我的糖浆", nameEn: "", kind: .syrup,
                                note: "下次少放一点", vessel: .syrupBottle, color: "#AABBCC")
        L10n.$override.withValue("ja") {
            #expect(personal.name == "我的尼格罗尼")
            #expect(personal.tagline == "刚刚好")
            #expect(personal.steps == ["轻轻搅拌。"])
            #expect(custom.name == "我的糖浆")
            #expect(custom.note == "下次少放一点")
        }
    }
}
