import Catalog
import Foundation
import Testing
@testable import Screens

@Suite struct PartyReasonTests {
    @Test func persistedPartyQuantitiesFollowLanguageAndVolumeWithoutRewriting() throws {
        let values: [ShoppingReason.PartyAmount] = [.ingredient(Amount(60, .ml)), .grams(20)]
        let stored = L10n.$override.withValue("zh-Hans") { ShoppingReason.party(values).stored }
        let restored = ShoppingReason(stored: stored)
        #expect(restored == .party(values))
        let chinese = L10n.$override.withValue("zh-Hans") { VolumeUnit.$override.withValue(.millilitres) { restored.text } }
        let english = L10n.$override.withValue("en") { VolumeUnit.$override.withValue(.ounces) { restored.text } }
        #expect(chinese.hasPrefix("朋友要来"))
        #expect(chinese.contains("60 ml"))
        #expect(english.hasPrefix("Friends coming over"))
        #expect(english.contains("2 oz"))
        #expect(!english.contains("60 ml"))
        #expect(english.contains("20 g"), "Mass must not become fluid ounces")
        #expect(restored.stored == stored, "Viewing in another locale never changes stored quantities")
        let custom = ShoppingReason(stored: ShoppingReason.custom("朋友要来 · 60 ml").stored)
        #expect(L10n.$override.withValue("en") { custom.text } == "朋友要来 · 60 ml")
    }

    @Test func iceKeepsBothOfItsBagSizes() {
        // A 3.5 kg estimate can still correspond to a 7 lb bag; deriving pounds from the rounded kg would pick 10 lb.
        let ice = ShoppingReason.PartyAmount.ice(kilograms: 3.5, pounds: 7)
        L10n.$override.withValue("en") {
            #expect(ice.formatted(pounds: true).contains("7 lb"))
            #expect(ice.formatted(pounds: false).contains("3.5 kg"))
        }
    }
}
