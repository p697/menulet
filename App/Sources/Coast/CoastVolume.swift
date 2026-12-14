import Catalog
import Engine
import Foundation

/// Keep the live gauge, numerical editor, card and recipe on the same scale.
/// Numeric strings with Latin units must stay together in Arabic sentences.
enum CoastVolume {
    static func isolated(_ text: String) -> String {
        L10n.isRTL ? "\u{2066}" + text + "\u{2069}" : text
    }

    static func label(_ ml: Double) -> String {
        if ml <= 0 { return isolated(VolumeUnit.showsOunces ? "0 oz" : "0 ml") }
        return isolated(Serving.volume(ml))
    }

    static func label(_ ml: Double, id: IngredientID, live: Bool = false) -> String {
        let amount = CoastCup.dose(id, ml: ml, in: .shared)
        if amount.unit == .dash { return Serving.text(for: amount) }
        return live ? Self.live(ml) : label(ml)
    }

    /// The slash belongs between the amount and limit, even in RTL paragraphs.
    static func capacity(_ cup: CoastCup, live: Bool = false) -> String {
        func measure(_ ml: Double) -> String { live ? Self.live(ml) : Self.label(ml) }
        return isolated(measure(cup.volume) + " / " + measure(cup.capacity))
    }

    static var arrow: String { L10n.isRTL ? " ← " : " → " }

    static func reading(_ ml: Double, ounces: Bool) -> String {
        let precision = ounces ? 3 : 2
        let value = ounces ? ml / Serving.millilitresPerOunce : ml
        return value.formatted(.number.grouping(.never).precision(.fractionLength(0...precision)).locale(L10n.locale))
    }

    /// The untouched rounded display represents the exact original measure.
    static func input(_ text: String, original: Double, ounces: Bool) -> Double? {
        if text == reading(original, ounces: ounces) { return original }
        guard let entered = L10n.decimal(text), entered >= 0 else { return nil }
        let ml = entered * (ounces ? Serving.millilitresPerOunce : 1)
        guard ml.isFinite, ml <= 430 else { return nil }
        return (ml * 1_000).rounded() / 1_000
    }

    static func live(_ ml: Double) -> String {
        let ounces = VolumeUnit.showsOunces
        let value = ounces ? ml / Serving.millilitresPerOunce : ml
        let digits = ounces ? (ml > 0 && ml < 1 ? 3 : 2) : (ml < 10 ? 2 : 0)
        let text = value.formatted(.number.grouping(.never).precision(.fractionLength(0...digits)).locale(L10n.locale))
        return isolated(text + (ounces ? " oz" : " ml"))
    }
}
