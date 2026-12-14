import Catalog
import Foundation

/// "尝一口": what to do when a drink tastes off just before it is served. A remedy never adds alcohol: syrup, citrus,
/// the drink's own mixer, or more time on the ice.
public enum TasteFix {
    public enum Verdict: String, CaseIterable, Hashable, Sendable {
        case tooSour, tooSweet, tooStrong, justRight
    }

    /// Where the drink is when it is tasted, which says how a remedy is worked in.
    public enum Vessel: Hashable, Sendable {
        case shaker, mixingGlass
        /// Built in the glass it is served in, each glass on its own.
        case glass
    }

    public enum Remedy: Hashable, Sendable {
        /// Pour in this much of an ingredient for each glass; the shaker or mixing glass takes it for all of them.
        case add(IngredientID, perGlass: Double)
        /// Back on the ice for longer, to soften a drink that is too strong.
        case mixLonger(seconds: Int)
    }

    public struct Fix: Hashable, Sendable {
        public let verdict: Verdict
        /// Nil for "just right".
        public let remedy: Remedy?

        public init(_ verdict: Verdict, _ remedy: Remedy?) {
            self.verdict = verdict
            self.remedy = remedy
        }
    }

    static let citrus: Set<IngredientID> = ["lime_juice", "lemon_juice", "grapefruit_juice"]
    /// Sweet and sour at once: adding it fixes neither.
    static let sweetAndSour: Set<IngredientID> = ["sour_mix"]

    /// What "尝一口" offers for a drink, in the order shown, ending with "just right". Empty for drinks that aren't tasted
    /// and adjusted on the way (layered, blended, dry-shaken, hot, with egg or cream, shots), and when nothing but "just
    /// right" would be left.
    public static func fixes(for recipe: Recipe, catalog: Catalog, vessel: Vessel) -> [Fix] {
        let kinds = recipe.items.map { catalog[$0.ingredient]?.kind }
        guard ![.layer, .blend, .whipShake].contains(recipe.method), recipe.ice != .hot, recipe.glass != .shot,
              !kinds.contains(.dairy) else { return [] }
        let liquid = recipe.items.filter { ($0.amount.unit == .ml || $0.amount.unit == .topUp)
            && catalog.alcoholFraction(of: $0.ingredient) == 0 }
        let sour = liquid.filter { item in item.amount.unit == .ml && catalog.lineage(of: item.ingredient).contains(where: citrus.contains) }
            .max { $0.amount.value < $1.amount.value }
        let sweet = liquid.filter { $0.amount.unit == .ml && catalog[$0.ingredient]?.kind == .syrup && !sweetAndSour.contains($0.ingredient) }
            .max { $0.amount.value < $1.amount.value }
        var fixes: [Fix] = []
        if let sour {
            // About a quarter more of its own sweetener, at least a teaspoon; plain syrup when a liqueur sweetens it.
            fixes.append(Fix(.tooSour, .add(sweet?.ingredient ?? "simple_syrup", perGlass: max(5, barMeasure((sweet?.amount.value ?? 0) / 4)))))
            fixes.append(Fix(.tooSweet, .add(sour.ingredient, perGlass: 5)))
        }
        if !recipe.isNonAlcoholic, let strong = strongRemedy(recipe, liquid: liquid, citrus: sour?.ingredient, catalog: catalog, vessel: vessel) {
            fixes.append(Fix(.tooStrong, strong))
        }
        return fixes.isEmpty ? [] : fixes + [Fix(.justRight, nil)]
    }

    /// Shaken or stirred, longer on the ice; in the glass, more of its own mixer, or a longer stir over ice.
    private static func strongRemedy(_ recipe: Recipe, liquid: [RecipeItem], citrus: IngredientID?, catalog: Catalog,
                                     vessel: Vessel) -> Remedy? {
        switch vessel {
        case .shaker: return .mixLonger(seconds: 5)
        case .mixingGlass: return .mixLonger(seconds: 10)
        case .glass:
            let lengtheners: Set<IngredientKind> = [.soda, .juice, .tea]
            if let mixer = liquid.filter({ $0.ingredient != citrus && catalog[$0.ingredient].map { lengtheners.contains($0.kind) } == true })
                .max(by: { $0.amount.value < $1.amount.value }) {
                return .add(mixer.ingredient, perGlass: 30)
            }
            return recipe.ice == .none ? nil : .mixLonger(seconds: 10)
        }
    }

    /// To the nearest half bar spoon (2.5 ml).
    private static func barMeasure(_ millilitres: Double) -> Double { (millilitres / 2.5).rounded() * 2.5 }

    /// How each line changed from `base` to `made`: a new amount, or a line that wasn't there.
    public static func changes(from base: [RecipeItem], to made: [RecipeItem]) -> [(ingredient: IngredientID, from: Amount?, to: Amount)] {
        // Water can have separate lines for steeping and serving. Compare
        // each occurrence once, in order, even when a recipe repeats it.
        var remaining = Dictionary(grouping: base.reversed(), by: \.ingredient)
        return made.compactMap { item in
            let before = remaining[item.ingredient]?.popLast()
            return before?.amount == item.amount ? nil : (item.ingredient, before?.amount, item.amount)
        }
    }
}

public extension Recipe {
    /// A name or description copied from a zero-proof original cannot
    /// advertise its old contents after an ingredient substitution. Leave
    /// anything the user wrote (including names of their own recipes) alone.
    mutating func updateComposition(from original: Recipe?, in catalog: Catalog) {
        coastMix = original?.retainedMix(for: self)
        isNonAlcoholic = catalog.isAlcoholFree(items)
        guard let original, !original.isPersonal, original.isNonAlcoholic, !isNonAlcoholic else { return }
        if name == original.name { name = CoastOrder.tr("我的特调") }
        if nameEn == original.nameEn { nameEn = "" }
        if tagline == original.tagline {
            tagline = items.prefix(3).compactMap { catalog[$0.ingredient]?.name }.joined(separator: " · ")
        }
        if story == original.story { story = nil }
        if aliases == original.aliases { aliases = [] }
        if tips == original.tips { tips = [] }
    }
}

extension RecipeSnapshot {
    /// The same drink made with other measures this time; the version name says so.
    public func with(items: [RecipeItem], catalog: Catalog) -> RecipeSnapshot {
        guard items != recipe.items else { return self }
        var made = recipe
        made.items = items
        made.markVersionAdjusted()
        let known = self.catalog(merging: catalog)
        made.updateComposition(from: recipe, in: known)
        return RecipeSnapshot(recipe: made, servings: servings, brands: brands, ingredients: items.compactMap { known[$0.ingredient] }, baseline: baseline)
    }

    /// The drink as it went into the glass after "尝一口": each remedy poured in is added to its line, or a line of its
    /// own when the recipe didn't have it.
    public func tasted(_ remedies: [TasteFix.Remedy], catalog: Catalog) -> RecipeSnapshot {
        with(items: recipe.afterTasting(remedies).items, catalog: catalog)
    }
}

extension Recipe {
    /// One serving. The journal keeps the measures, the guide also shows
    /// the rise above the illustrated level. Extra time over ice isn't a pour.
    public func afterTasting(_ remedies: [TasteFix.Remedy]) -> Recipe {
        var pour = self
        var items = pour.items
        var added = 0.0
        for case let .add(id, perGlass) in remedies where perGlass.isFinite && perGlass > 0 {
            added += perGlass
            if let index = items.firstIndex(where: { $0.ingredient == id && ($0.amount.unit == .ml || $0.amount.unit == .topUp) }) {
                let item = items[index]
                items[index] = RecipeItem(id, Amount(item.amount.value + perGlass, item.amount.unit), optional: item.optional, note: item.note)
            } else {
                items.append(RecipeItem(id, Amount(perGlass, .ml)))
            }
        }
        guard added > 0 else { return self }
        pour.items = items
        let rise = 0.90 * added / CoastCup.capacity(glass, ice)
        let level = max(look.fill, min(0.95, look.fill + rise))
        pour.look = DrinkLook(colors: look.colors, layered: look.layered, opacity: look.opacity, foam: look.foam,
                              bubbles: look.bubbles, fill: level, foamRise: look.foamRise, straw: look.straw,
                              garnishSides: look.garnishSides, muddled: look.muddled)
        return pour
    }
}
