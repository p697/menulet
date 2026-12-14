import Catalog

/// Estimated strength of a finished drink.
public struct Strength: Sendable, Hashable {
    /// Final alcohol by volume after dilution, as a fraction.
    public let abv: Double
    /// Grams of pure alcohol in one serving.
    public let alcoholGrams: Double
    /// Final liquid volume in millilitres, including melted ice.
    public let volume: Double

    /// False if an ingredient has no usable strength. The partial numerical
    /// estimate must never be displayed as a measured zero.
    public let isKnown: Bool

    /// Normal rounded percentages keep the app's existing localization.
    /// Never round a trace of alcohol down to a displayed zero.
    public var label: String {
        if !isKnown { return L10n.tr("酒精度待确认") }
        return isTrace ? "<1%" : L10n.tr("约 {0}%", percent)
    }

    public var spokenLabel: String {
        if !isKnown || isTrace { return label }
        return L10n.tr("约 {0}% 酒精度", percent)
    }

    public var compactLabel: String {
        if !isKnown { return "—" }
        return isTrace ? "<1%" : "\(percent)%"
    }

    public var isTrace: Bool { isKnown && abv > 0 && abv < 0.01 }

    /// The small readout on the mixing bench and its share card.
    public var reading: String {
        guard isKnown else { return L10n.tr("酒精度待确认") }
        return isTrace ? compactLabel : "≈ " + compactLabel
    }

    /// Rounded percentage for comparisons. Use a label above for display.
    public var percent: Int { Int((abv * 100).rounded()) }

    public enum Level: Sendable { case gentle, medium, strong }

    public var level: Level {
        switch abv {
        case ..<0.1: .gentle
        case ..<0.2: .medium
        default: .strong
        }
    }
}

/// Estimates ABV using Dave Arnold's dilution models (Liquid Intelligence) for shaken and stirred drinks,
/// and simple constants for built, blended and layered drinks.
public struct StrengthEstimator: Sendable {
    public let catalog: Catalog

    public init(catalog: Catalog) { self.catalog = catalog }

    public func estimate(_ recipe: Recipe) -> Strength {
        var alcohol = 0.0
        var volume = 0.0
        var known = true
        for item in recipe.items {
            let fraction = catalog.alcoholFraction(of: item.ingredient)
            if fraction == nil { known = false }
            // Spoons of sugar or salt are solids, not liquid volume.
            if catalog[item.ingredient]?.kind == .pantry, item.amount.unit != .ml, item.amount.unit != .topUp { continue }
            guard let ml = item.amount.millilitres, ml.isFinite, ml > 0 else {
                if let fraction, fraction > 0 { known = false }
                continue
            }
            volume += ml
            alcohol += ml * (fraction ?? 0)
        }
        return Self.finished(alcohol: alcohol, volume: volume, method: recipe.method, ice: recipe.ice, known: known)
    }

    static func finished(alcohol: Double, volume: Double, method: Method, ice: Ice, known: Bool) -> Strength {
        guard volume > 0, volume.isFinite, alcohol.isFinite else {
            return Strength(abv: 0, alcoholGrams: 0, volume: 0, isKnown: false)
        }
        let dilution = Self.dilution(method: method, ice: ice, startingABV: alcohol / volume)
        let finalVolume = volume * (1 + dilution)
        return Strength(abv: alcohol / finalVolume, alcoholGrams: alcohol * 0.789, volume: finalVolume, isKnown: known)
    }

    /// Water added during preparation as a fraction of the starting volume.
    static func dilution(method: Method, ice: Ice, startingABV x: Double) -> Double {
        switch method {
        case .shake, .whipShake:
            method == .whipShake ? 0.1 : 1.567 * x * x + 1.742 * x + 0.203
        case .stir:
            -1.21 * x * x + 1.246 * x + 0.145
        case .blend:
            0.5
        case .build, .muddle:
            ice == .none || ice == .hot ? 0 : 0.12
        case .layer:
            0
        }
    }
}
