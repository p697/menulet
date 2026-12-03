import Foundation
import Testing
@testable import Catalog

@Suite struct SavedLabelsTests {
    let catalog = Catalog.shared

    @Test func oldPresetTagsFromEveryLanguageKeepTheirIdentity() {
        for language in L10n.languages {
            for preset in JournalTag.Preset.allCases {
                let old = L10n.$override.withValue(language.id) { L10n.tr(preset.source) }
                let migrated = JournalTag(stored: old)
                #expect(migrated == .preset(preset), "\(language.id): \(old)")
                let roundTrip = JournalTag(stored: migrated.stored)
                #expect(L10n.$override.withValue("zh-Hans") { roundTrip.text } == preset.source)
                #expect(L10n.$override.withValue("en") { roundTrip.text } == L10n.translations(for: "en")[preset.source])
            }
        }
    }

    @Test func explicitCustomLabelsAndUnknownFormatsAreNeverTranslated() {
        for value in ["刚刚好", "Just right", "My friend's recipe", "menulet:tag:v2:anything", "menulet:tag:v1:not-json", ""] {
            let custom = JournalTag(stored: JournalTag.custom(value).stored)
            #expect(L10n.$override.withValue("ja") { custom.text } == value)
        }
        #expect(JournalTag(stored: "menulet:tag:v1:not-json").text == "menulet:tag:v1:not-json")
        let reason = ShoppingReason(stored: ShoppingReason.storing("为了尼格罗尼"))
        #expect(L10n.$override.withValue("en") { reason.text } == "为了尼格罗尼")
        #expect(ShoppingReason(stored: "朋友要来 · 100 ml").text == "朋友要来 · 100 ml")
    }

    @Test func oldShoppingReasonsFromEveryLanguageRecoverRecipesAndCount() throws {
        let selected = [try #require(catalog.recipe("negroni")), try #require(catalog.recipe("margarita")), try #require(catalog.recipe("old_fashioned"))]
        for language in L10n.languages {
            for count in 1...3 {
                let original = L10n.$override.withValue(language.id) {
                    let names = selected.prefix(min(count, 2)).map(\.name).joined(separator: L10n.listSeparator)
                    return count > 2 ? L10n.tr("为了{0}等 {1} 杯", names, count) : L10n.tr("为了{0}", names)
                }
                let reason = ShoppingReason(stored: original)
                guard case .recipes(let drinks, let total) = reason else { Issue.record("Not recovered: \(language.id): \(original)"); continue }
                #expect(drinks.map(\.id) == selected.prefix(min(count, 2)).map(\.id))
                #expect(total == count)
                let roundTrip = ShoppingReason(stored: reason.stored)
                let expected = L10n.$override.withValue("en") { ShoppingReason(stored: ShoppingReason.unlocking(Array(selected.prefix(count)))!).text }
                #expect(L10n.$override.withValue("en") { roundTrip.text } == expected)
            }
            let low = L10n.$override.withValue(language.id) { L10n.tr("快用完了") }
            #expect(ShoppingReason(stored: low) == .runningLow)
        }
    }

    @Test func shoppingReasonsKeepExactVersionsAndPersonalNames() throws {
        let version = try #require(catalog.recipe("pimms_cup_new_orleans"))
        let encoded = ShoppingReason.forRecipe(version).stored
        guard case .recipes(let refs, let count) = ShoppingReason(stored: encoded) else { Issue.record("Lost structured reason"); return }
        #expect(refs.first?.id == version.id)
        #expect(count == 1)
        var personal = version
        personal.id = "personal_saved_label"
        personal.name = "For Negroni {0}"
        let saved = ShoppingReason.forRecipe(personal).stored
        #expect(L10n.$override.withValue("zh-Hans") { ShoppingReason(stored: saved).text } == "为了For Negroni {0}")
    }

    @Test func partialOrUnrecognizedLegacyReasonsStayLiteral() {
        for value in ["For my friend's Negroni", "为了不存在的一杯", "For Negroni plus ice", "menulet:reason:v2:future", "menulet:reason:v1:broken"] {
            #expect(ShoppingReason(stored: value) == .custom(value))
        }
    }

    @Test func generatedVersionNamesRoundTripWithoutTranslatingPersonalText() throws {
        var recipe = try #require(catalog.recipe("negroni"))
        recipe.id = "personal_version_label"
        recipe.name = "My Negroni"
        L10n.$override.withValue("en") { recipe.useVersionLabel(.goTo) }
        let data = try JSONEncoder().encode(recipe)
        var restored = try JSONDecoder().decode(Recipe.self, from: data)
        #expect(L10n.$override.withValue("zh-Hans") { restored.versionName } == "我的常用版")
        #expect(L10n.$override.withValue("zh-Hans") { restored.name } == "My Negroni")
        restored.versionName = "My go-to version" // User typed the same words: it is now literal.
        #expect(restored.generatedVersionLabel == nil)
        #expect(L10n.$override.withValue("zh-Hans") { restored.versionName } == "My go-to version")
        var legacy = try #require(catalog.recipe("negroni"))
        legacy.id = "personal_legacy"; legacy.versionName = "我的版本"
        #expect(L10n.$override.withValue("en") { legacy.versionName } == "我的版本")
    }

    @Test func adjustedBuiltinSnapshotRecoversOldLabelsAndNeverAddsTheSuffixTwice() throws {
        let original = try #require(catalog.recipe("negroni"))
        for language in L10n.languages {
            var recipe = original
            recipe.versionName = L10n.$override.withValue(language.id) { original.versionName + L10n.tr(" · 本次调整") }
            var restored = try JSONDecoder().decode(Recipe.self, from: JSONEncoder().encode(recipe))
            let expected = L10n.$override.withValue("en") { original.versionName + L10n.tr(" · 本次调整") }
            #expect(L10n.$override.withValue("en") { restored.versionName } == expected)
            restored.markVersionAdjusted()
            #expect(L10n.$override.withValue("en") { restored.versionName } == expected)
        }
        var fresh = original
        fresh.markVersionAdjusted(); fresh.markVersionAdjusted()
        #expect(L10n.$override.withValue("zh-Hans") { fresh.versionName } == original.canonicalVersionName + " · 本次调整")
    }
}
