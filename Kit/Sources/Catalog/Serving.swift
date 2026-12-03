import Foundation

/// How liquid amounts read. Recipes always store millilitres; this only changes what is shown and typed.
public enum VolumeUnit: String, CaseIterable, Identifiable, Sendable {
    /// Ounces where the region measures in US units, millilitres everywhere else.
    case automatic = "auto"
    case millilitres = "ml"
    case ounces = "oz"

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .automatic: L10n.tr("自动")
        case .millilitres: L10n.tr("毫升")
        case .ounces: L10n.tr("盎司")
        }
    }

    public static let preferenceKey = "volumeUnit"
    /// Tests and design renders pick a unit without touching the saved preference.
    @TaskLocal public static var override: VolumeUnit?

    /// What the user picked in 设置.
    public static var preference: VolumeUnit {
        VolumeUnit(rawValue: L10n.defaults.string(forKey: preferenceKey) ?? "") ?? .automatic
    }

    /// Whether amounts read in ounces right now.
    public static var showsOunces: Bool { (override ?? preference).showsOunces(in: .current) }

    /// Automatic follows the region's measurement system, as set in the system's Language & Region.
    public func showsOunces(in locale: Locale) -> Bool {
        switch self {
        case .automatic: locale.measurementSystem == .us
        case .millilitres: false
        case .ounces: true
        }
    }
}

extension AmountUnit {
    /// Amounts in this unit are millilitres (plain, or the guide volume of a top-up), so they read in ounces too.
    public var isMillilitres: Bool { self == .ml || self == .topUp }
}

/// Formats recipe amounts for display, scaled to a number of servings.
public enum Serving {
    public static let millilitresPerOunce = 29.5735
    /// A US teaspoon, what small amounts read in when the rest is in ounces.
    static let millilitresPerTeaspoon = 4.92892

    /// Human-friendly amount text, e.g. "45 ml" or "1½ oz", "2 抖", "加满（约 120 ml）". `spoken` writes volumes out for
    /// VoiceOver in the language's own words and grammar ("45 milliliters", "1 fluid ounce").
    public static func text(for amount: Amount, servings: Int = 1, ounces: Bool = VolumeUnit.showsOunces, spoken: Bool = false) -> String {
        let count = max(servings, 1)
        let value = amount.value * Double(count)
        // Scale the stored value first, then format once: millilitres read exactly, ounces as the nearest bar measure.
        switch amount.unit {
        case .ml: return volume(value, ounces: ounces, spoken: spoken)
        case .topUp: return L10n.tr("加满（约 {0}）", volume(value, ounces: ounces, spoken: spoken))
        case .drop: return L10n.plural("{0} 滴", count: value, number(value))
        case .scoop: return L10n.plural("{0} 球", count: value, fraction(value))
        case .cm: return L10n.plural("{0} 厘米", count: value, number(value))
        case .dash: return L10n.plural("{0} 抖", count: value, fraction(value))
        case .barspoon: return L10n.plural("{0} 吧勺", count: value, fraction(value))
        case .tsp: return L10n.plural("{0} 茶匙", count: value, fraction(value))
        case .piece: return L10n.plural("{0} 个", count: value, fraction(value))
        case .slice: return L10n.plural("{0} 片", count: value, fraction(value))
        case .wedge: return L10n.plural("{0} 角", count: value, fraction(value))
        case .leaf: return L10n.plural("{0} 片", count: value, fraction(value))
        case .sprig: return L10n.plural("{0} 枝", count: value, fraction(value))
        case .pinch: return L10n.plural("{0} 撮", count: value, fraction(value))
        case .cube: return L10n.plural("{0} 块", count: value, fraction(value))
        }
    }

    /// A volume in millilitres, as the reader measures it: "45 ml", or the nearest bar measure in ounces ("1½ oz",
    /// "⅔ oz"). Under a quarter ounce no jigger line fits, so it reads in teaspoons ("1 tsp").
    public static func volume(_ millilitres: Double, ounces: Bool = VolumeUnit.showsOunces, spoken: Bool = false) -> String {
        guard ounces else { return spoken ? said(millilitres, .milliliters) : "\(number(millilitres)) ml" }
        let oz = millilitres / millilitresPerOunce
        guard oz < 0.25 else { return spoken ? said(barMeasure(oz).value, .fluidOunces) : "\(barMeasure(oz).text) oz" }
        let teaspoons = millilitres / millilitresPerTeaspoon
        // A measuring-spoon set stops at ⅛; anything smaller still reads as a pinch of that.
        if teaspoons < 0.1875 { return L10n.plural("{0} 茶匙", count: 0.125, "⅛") }
        let measured = (teaspoons * 4).rounded() / 4
        return L10n.plural("{0} 茶匙", count: measured, fraction(measured))
    }

    /// A comparison must not say “½ oz → ½ oz” when a small adjustment crossed no jigger mark. Keep normal bar
    /// measures, adding the stored ml only when rounding would hide the actual before/after difference.
    public static func comparison(_ amount: Amount, against other: Amount?, ounces: Bool = VolumeUnit.showsOunces,
                                  spoken: Bool = false) -> String {
        let shown = text(for: amount, ounces: ounces, spoken: spoken)
        guard ounces, amount.unit.isMillilitres, let other, other.unit.isMillilitres,
              amount != other, text(for: amount, ounces: true) == text(for: other, ounces: true) else { return shown }
        return shown + " (" + volume(amount.value, ounces: false, spoken: spoken) + ")"
    }

    /// Amounts written into the catalog's own words ("糖浆减到 15 ml", "reduce the syrup to 15 ml"), in the units the
    /// recipe's amounts read in: in ounces "½ oz", like the line above them. A bottle (500 ml and up) keeps the
    /// millilitres its label says. Ranges are not written in ml (`validate-catalog.py`), so every number stands alone.
    public static func inline(_ text: String, ounces: Bool = VolumeUnit.showsOunces) -> String {
        guard ounces, text.contains("ml") || text.contains("مل") else { return text }
        let source = text as NSString
        var result = "", start = 0
        for match in inlineVolume.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            let number = source.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: ".")
            guard let millilitres = Double(number), millilitres < 500 else { continue }
            result += source.substring(with: NSRange(location: start, length: match.range.location - start))
            result += volume(millilitres, ounces: true)
            start = NSMaxRange(match.range)
        }
        return result + source.substring(from: start)
    }

    /// "15 ml", "22,5 ml", "15ml", "15 مل", "15 mlに"; not the start of a longer word in the unit's script ("5 mls",
    /// Arabic "3 ملاعق", three spoons).
    private static let inlineVolume = try! NSRegularExpression(pattern: #"(?<![\d.,])(\d+(?:[.,]\d+)?)\s?(?:ml(?![A-Za-z])|مل(?!\p{Arabic}))"#)

    /// One of a unit, as a unit picker lists it: "1 ml" or "1 oz", "1 抖", "加满（约 1 oz）".
    public static func unitLabel(_ unit: AmountUnit, ounces: Bool = VolumeUnit.showsOunces) -> String {
        text(for: Amount(unit.isMillilitres && ounces ? millilitresPerOunce : 1, unit), ounces: ounces)
    }

    /// A volume as VoiceOver says it, its unit in words: "45 milliliters", "1 fluid ounce", "45 миллилитров".
    private static func said(_ value: Double, _ unit: UnitVolume) -> String {
        Measurement(value: value, unit: unit)
            .formatted(.measurement(width: .wide, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...2))).locale(L10n.locale))
    }

    /// The fractions a jigger is marked in.
    private static let barFractions: [(value: Double, glyph: String)] = [
        (0, ""), (1.0 / 4, "¼"), (1.0 / 3, "⅓"), (1.0 / 2, "½"), (2.0 / 3, "⅔"), (3.0 / 4, "¾"), (1, ""),
    ]

    /// The nearest whole-and-fraction a bartender pours, as its value and its text: 1.52 → (1.5, "1½").
    public static func barMeasure(_ ounces: Double) -> (value: Double, text: String) {
        let whole = ounces.rounded(.down)
        let part = barFractions.min { abs(whole + $0.value - ounces) < abs(whole + $1.value - ounces) }!
        let total = Int(whole) + (part.value == 1 ? 1 : 0)
        let text = part.glyph.isEmpty ? String(total) : total == 0 ? part.glyph : "\(total)\(part.glyph)"
        return (whole + part.value, text)
    }

    static func number(_ value: Double) -> String {
        if value.rounded() == value { return String(Int(value)) }
        return value.formatted(.number.grouping(.never).precision(.fractionLength(0...3)).locale(L10n.locale))
    }

    /// Keep what the recipe actually asks for: half a dash, a third of a fruit, or a decimal measure. Displaying
    /// these as whole items silently changed personal recipes and hid small changes in the journal.
    static func fraction(_ value: Double) -> String {
        let whole = value.rounded(.down)
        let fractions: [(Double, String)] = [(0, ""), (0.125, "⅛"), (0.25, "¼"), (1.0 / 3, "⅓"),
                                           (0.5, "½"), (2.0 / 3, "⅔"), (0.75, "¾")]
        guard let (_, glyph) = fractions.first(where: { abs(whole + $0.0 - value) < 0.0001 }) else { return number(value) }
        if glyph.isEmpty { return number(whole) }
        return whole == 0 ? glyph : number(whole) + glyph
    }
}
