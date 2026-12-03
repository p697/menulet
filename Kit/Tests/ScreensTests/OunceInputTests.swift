import Catalog
import Engine
import Testing
@testable import Screens

/// Amounts typed in ounces are saved in millilitres, and an amount nobody touched keeps its exact millilitres.
struct OunceInputTests {
    @Test func numericFormattingAndTopUpChangesDoNotRoundSavedVolumes() {
        L10n.$override.withValue("en") {
            for (millilitres, typed) in [(45.0, "1.50"), (20, "0,670"), (5, "0.170")] {
                var measure = EditableMeasure(RecipeItem("gin", Amount(millilitres, .ml)), ounces: true)
                measure.amount = typed
                #expect(measure.item?.amount == Amount(millilitres, .ml))
                measure.unit = .topUp
                #expect(measure.item?.amount == Amount(millilitres, .topUp))
            }
            var measure = EditableMeasure(RecipeItem("gin", Amount(45, .ml)), ounces: true)
            measure.amount = "1.51"
            #expect(measure.item?.amount == Amount(44.7, .ml), "A genuinely changed amount still uses the number typed")
        }
    }

    @Test func untouchedAmountsKeepTheirMillilitres() {
        L10n.$override.withValue("en") {
            for (millilitres, shown) in [(45.0, "1.5"), (22.5, "0.75"), (20, "0.67"), (5, "0.17"), (60, "2")] {
                let measure = EditableMeasure(RecipeItem("gin", Amount(millilitres, .ml)), ounces: true)
                #expect(measure.amount == shown)
                #expect(measure.item?.amount == Amount(millilitres, .ml))
            }
        }
    }

    @Test func typedOuncesAreSavedAsMillilitres() {
        L10n.$override.withValue("en") {
            var measure = EditableMeasure(RecipeItem("gin", Amount(45, .ml)), ounces: true)
            measure.amount = "2"
            #expect(measure.item?.amount == Amount(59.1, .ml))
            #expect(measure.item.map { Serving.text(for: $0.amount, ounces: true) } == "2 oz")
            // Another unit takes the number as it is; going back to the loaded unit and text restores the exact amount.
            measure.unit = .dash
            #expect(measure.item?.amount == Amount(2, .dash))
            measure.unit = .ml
            measure.amount = "1.5"
            #expect(measure.item?.amount == Amount(45, .ml))

            var topUp = EditableMeasure(RecipeItem("soda_water", Amount(120, .topUp)), ounces: true)
            #expect(topUp.amount == "4")
            topUp.amount = "3"
            #expect(topUp.item?.amount == Amount(88.7, .topUp))

            var fresh = EditableMeasure(ingredient: "gin", ounces: true)
            #expect(fresh.amount == "1")
            fresh.amount = "1,5"
            #expect(fresh.item?.amount == Amount(44.4, .ml))
        }
    }

    /// Under a quarter ounce the page reads teaspoons, so the editor says so beside the number typed.
    @Test func smallAmountsSayHowTheyRead() {
        L10n.$override.withValue("en") {
            var lime = EditableMeasure(RecipeItem("lime_juice", Amount(5, .ml)), ounces: true)
            #expect(lime.amount == "0.17")
            #expect(lime.reading == "≈ 1 tsp")
            lime.amount = "1"
            #expect(lime.reading == nil)
            #expect(EditableMeasure(RecipeItem("gin", Amount(45, .ml)), ounces: true).reading == nil)
            #expect(EditableMeasure(RecipeItem("lime_juice", Amount(5, .ml)), ounces: false).reading == nil)
        }
    }

    /// A line keeps the unit it was opened in, whatever the region or the setting says meanwhile.
    @Test func aLineKeepsItsOwnUnit() {
        L10n.$override.withValue("zh-Hans") {
            let measure = EditableMeasure(RecipeItem("gin", Amount(45, .ml)), ounces: true)
            VolumeUnit.$override.withValue(.millilitres) {
                #expect(measure.unitLabel(.ml) == "1 oz")
                #expect(EditableMeasure(ingredient: "gin", ounces: false).unitLabel(.ml) == "1 ml")
            }
        }
    }

    @Test func millilitreInputIsUnchanged() {
        L10n.$override.withValue("zh-Hans") {
            var measure = EditableMeasure(RecipeItem("gin", Amount(22.5, .ml)), ounces: false)
            #expect(measure.amount == "22.5")
            measure.amount = "30"
            #expect(measure.item?.amount == Amount(30, .ml))
            #expect(EditableMeasure(ingredient: "gin", ounces: false).amount == "30")
            // Non-volume units are never converted.
            let dashes = EditableMeasure(RecipeItem("angostura_bitters", Amount(2, .dash)), ounces: true)
            #expect(dashes.amount == "2")
            #expect(dashes.item?.amount == Amount(2, .dash))
        }
    }

    @Test func barMeasuresAreExplainedUnderTheList() throws {
        let catalog = Catalog.shared
        let oldFashioned = try #require(catalog.recipe("old_fashioned"))
        let negroni = try #require(catalog.recipe("negroni"))
        L10n.$override.withValue("zh-Hans") {
            VolumeUnit.$override.withValue(.millilitres) {
                #expect(RecipeDetailScreen.measureNote(for: oldFashioned.items) == "\u{2068}1 抖 ≈ 0.8 ml\u{2069}")
                let both = oldFashioned.items + [RecipeItem("simple_syrup", Amount(1, .barspoon))]
                #expect(RecipeDetailScreen.measureNote(for: both) == "\u{2068}1 抖 ≈ 0.8 ml\u{2069} · \u{2068}1 吧勺 ≈ 5 ml\u{2069}")
            }
            VolumeUnit.$override.withValue(.ounces) {
                #expect(RecipeDetailScreen.measureNote(for: oldFashioned.items) == "\u{2068}1 抖 ≈ ⅛ 茶匙\u{2069}")
            }
            #expect(RecipeDetailScreen.measureNote(for: negroni.items) == nil)
        }
    }
}
