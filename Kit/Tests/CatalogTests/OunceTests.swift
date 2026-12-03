import Catalog
import Foundation
import Testing

@Suite struct OunceTests {
    @Test func explicitFractionalCountsAndSpoonsAreNotRoundedIntoOtherRecipes() {
        L10n.$override.withValue("zh-Hans") {
            #expect(Serving.text(for: Amount(0.5, .dash)) == "½ 抖")
            #expect(Serving.text(for: Amount(1.0 / 3, .piece), servings: 2) == "⅔ 个")
            #expect(Serving.text(for: Amount(0.5, .sprig)) == "½ 枝")
            #expect(Serving.text(for: Amount(0.125, .pinch)) == "⅛ 撮")
            #expect(Serving.text(for: Amount(1.2, .tsp)) == "1.2 茶匙")
            #expect(Serving.text(for: Amount(6, .leaf), servings: 3) == "18 片")
        }
    }

    @Test func smallOunceChangesRemainVisibleInComparisons() {
        L10n.$override.withValue("en") {
            let before = Amount(15, .ml), after = Amount(16, .ml)
            #expect(Serving.comparison(before, against: after, ounces: true) == "½ oz (15 ml)")
            #expect(Serving.comparison(after, against: before, ounces: true) == "½ oz (16 ml)")
            #expect(Serving.comparison(after, against: Amount(30, .ml), ounces: true) == "½ oz")
            #expect(Serving.comparison(after, against: before, ounces: false) == "16 ml")
            #expect(Serving.comparison(Amount(120, .topUp), against: Amount(121, .topUp), ounces: true).contains("120 ml"))
        }
    }

    /// The nearest bar measure: ¼ ⅓ ½ ⅔ ¾ and whole ounces, teaspoons under a quarter ounce.
    @Test(arguments: [(60.0, "2 oz"), (45, "1½ oz"), (30, "1 oz"), (25, "¾ oz"), (22.5, "¾ oz"), (20, "⅔ oz"), (15, "½ oz"),
                      (10, "⅓ oz"), (7.5, "¼ oz"), (5, "1 tsp"), (50, "1⅔ oz")])
    func readsAsBarMeasures(millilitres: Double, expected: String) {
        L10n.$override.withValue("en") {
            #expect(Serving.text(for: Amount(millilitres, .ml), ounces: true) == expected)
        }
    }

    @Test func scalesToppingUpAndSmallAmounts() {
        L10n.$override.withValue("zh-Hans") {
            #expect(Serving.text(for: Amount(22.5, .ml), servings: 3, ounces: true) == "2¼ oz")
            #expect(Serving.text(for: Amount(45, .ml), servings: 2, ounces: true) == "3 oz")
            #expect(Serving.text(for: Amount(120, .topUp), ounces: true) == "加满（约 4 oz）")
            #expect(Serving.text(for: Amount(5, .ml), ounces: true) == "1 茶匙")
            #expect(Serving.text(for: Amount(2.5, .ml), ounces: true) == "½ 茶匙")
            #expect(Serving.volume(0.8, ounces: true) == "⅛ 茶匙")
            // Units that are not millilitres stay as they are.
            #expect(Serving.text(for: Amount(2, .dash), ounces: true) == "2 抖")
            #expect(Serving.text(for: Amount(1, .barspoon), ounces: true) == "1 吧勺")
        }
    }

    @Test func unitPickerOffersOneOunce() {
        L10n.$override.withValue("zh-Hans") {
            #expect(Serving.unitLabel(.ml, ounces: true) == "1 oz")
            #expect(Serving.unitLabel(.ml, ounces: false) == "1 ml")
            #expect(Serving.unitLabel(.topUp, ounces: true) == "加满（约 1 oz）")
            #expect(Serving.unitLabel(.dash, ounces: true) == "1 抖")
        }
    }

    /// Amounts in the catalog's own words read like the amounts above them; a bottle keeps its label's millilitres.
    @Test func amountsInWordsReadInTheSameUnit() throws {
        #expect(Serving.inline("觉得太苦，可以把金巴利减到 20 ml。", ounces: true) == "觉得太苦，可以把金巴利减到 ⅔ oz。")
        #expect(Serving.inline("觉得太苦，可以把金巴利减到 20 ml。", ounces: false) == "觉得太苦，可以把金巴利减到 20 ml。")
        #expect(Serving.inline("缓缓浮在表面，约15 ml", ounces: true) == "缓缓浮在表面，约½ oz")
        #expect(Serving.inline("22,5 ml Honig-Ingwer-Sirup", ounces: true) == "¾ oz Honig-Ingwer-Sirup")
        #expect(Serving.inline("一瓶 750 ml 红酒大约做 5 杯", ounces: true) == "一瓶 750 ml 红酒大约做 5 杯")
        #expect(Serving.inline("一份浓缩兑 90 ml 热水，2 克冻干粉加 30 ml 热水", ounces: true) == "一份浓缩兑 3 oz 热水，2 克冻干粉加 1 oz 热水")
        #expect(Serving.inline("أضف 15 مل", ounces: true) == "أضف ½ oz")
        #expect(Serving.inline("Add 5 mls", ounces: true) == "Add 5 mls", "not a measure")
        // Arabic spoons and millimetres start with the same letters as its millilitres.
        #expect(Serving.inline("ابدأ بـ3 ملاعق صغيرة، 1 ملعقة، 75 ملم", ounces: true) == "ابدأ بـ3 ملاعق صغيرة، 1 ملعقة، 75 ملم")
        #expect(Serving.inline("シロップを15 mlに減らす", ounces: true) == "シロップを½ ozに減らす")
        // The catalog reads its tips, steps and notes this way.
        let catalog = Catalog.shared
        let gimlet = try #require(catalog.recipe("gimlet")), toddy = try #require(catalog.recipe("hot_toddy"))
        L10n.$override.withValue("en") {
            VolumeUnit.$override.withValue(.ounces) {
                #expect(gimlet.tips.contains { $0.hasSuffix("reduce the syrup to ½ oz.") })
                #expect(toddy.steps.contains { $0.contains("about 3 oz of hot water") })
                #expect(catalog["lime_juice"]?.note?.contains("¾ oz") == true)
                #expect(catalog.recipe("old_fashioned")?.items.contains { $0.displayNote(localized: true) == "Or 1 tsp of syrup" } == true)
            }
            VolumeUnit.$override.withValue(.millilitres) {
                #expect(gimlet.tips.contains { $0.hasSuffix("reduce the syrup to 15 ml.") })
            }
        }
    }

    /// Every language writes the catalog's amounts where ounces can find them ("30 ml", not Turkish "30'ar ml"): read in
    /// ounces, only a bottle's millilitres are left.
    @Test func everyLanguageLeavesOnlyBottlesInMillilitres() throws {
        let unit = try NSRegularExpression(pattern: #"(?<!\p{L})(?:ml|مل)(?!\p{L})"#)
        let bottle = try NSRegularExpression(pattern: #"\d{3,}\s?(?:ml|مل)(?!\p{L})"#)
        let sources = L10n.translations(for: "en").keys.filter { $0.range(of: #"\d\s?ml"#, options: .regularExpression) != nil }
        #expect(!sources.isEmpty)
        for language in L10n.languages.map(\.id) {
            let table = L10n.translations(for: language)
            for source in sources {
                let text = Serving.inline(table[source] ?? source, ounces: true)
                let range = NSRange(text.startIndex..., in: text)
                #expect(unit.numberOfMatches(in: text, range: range) == bottle.numberOfMatches(in: text, range: range), "\(language): \(text)")
            }
        }
    }

    /// VoiceOver hears the unit in words, in the language's grammar.
    @Test func spokenAmountsNameTheirUnit() {
        L10n.$override.withValue("en") {
            #expect(Serving.text(for: Amount(30, .ml), ounces: true, spoken: true) == "1 fluid ounce")
            #expect(Serving.text(for: Amount(45, .ml), ounces: true, spoken: true) == "1.5 fluid ounces")
            #expect(Serving.text(for: Amount(45, .ml), ounces: false, spoken: true) == "45 milliliters")
            #expect(Serving.text(for: Amount(5, .ml), ounces: true, spoken: true) == "1 tsp")
            #expect(Serving.text(for: Amount(2, .dash), ounces: true, spoken: true) == Serving.text(for: Amount(2, .dash), ounces: true))
        }
        L10n.$override.withValue("ru-RU") {
            #expect(Serving.text(for: Amount(45, .ml), ounces: false, spoken: true) == "45 миллилитров")
        }
    }

    @Test func automaticFollowsTheRegion() {
        #expect(VolumeUnit.automatic.showsOunces(in: Locale(identifier: "en_US")))
        #expect(!VolumeUnit.automatic.showsOunces(in: Locale(identifier: "en_GB")))
        #expect(!VolumeUnit.automatic.showsOunces(in: Locale(identifier: "zh_CN")))
        #expect(VolumeUnit.ounces.showsOunces(in: Locale(identifier: "zh_CN")))
        #expect(!VolumeUnit.millilitres.showsOunces(in: Locale(identifier: "en_US")))
        VolumeUnit.$override.withValue(.ounces) { #expect(Serving.text(for: Amount(30, .ml)) == "1 oz") }
        VolumeUnit.$override.withValue(.millilitres) { #expect(Serving.text(for: Amount(30, .ml)) == "30 ml") }
    }
}
