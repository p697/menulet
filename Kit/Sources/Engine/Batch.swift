import Catalog
import Foundation

/// A bottle is a serving plan, not a shelf-life or freezing guarantee. See docs/launch/batch-party-validation.md.
public enum Batch {
    public enum Container: Hashable, Sendable {
        case millilitres(Int)
        case servings(Int)
    }

    public enum Unavailable: Sendable {
        case dairy, technique, amount, capacity
    }

    public struct Line: Identifiable, Sendable {
        public let id: Int
        public let ingredient: IngredientID
        public let amount: Amount
        public let cumulativeML: Double
    }

    public struct Plan: Sendable {
        public let recipe: Recipe
        public let servings: Int
        public let lines: [Line]
        /// These amounts are per glass, never already multiplied by the bottle's servings.
        public let addAtServing: [RecipeItem]
        public let waterML: Double
        public let totalML: Double
        public let perGlassML: Double
        public let capacityML: Double
        public let shakeAtServing: Bool
        public let hasFreshJuice: Bool
        public let limited: Bool
        public let unavailable: Unavailable?
        public var canBatch: Bool { unavailable == nil && servings > 0 }
    }

    public static func plan(recipe: Recipe, container: Container, catalog: Catalog) -> Plan {
        let capacity: Double
        let requested: Int?
        switch container {
        case .millilitres(let ml): capacity = Double(min(max(ml, 0), 2_000)); requested = nil
        case .servings(let count): capacity = 2_000; requested = max(0, min(count, 200))
        }
        let fresh = recipe.items.contains { catalog[$0.ingredient]?.kind == .juice }
        func unavailable(_ reason: Unavailable) -> Plan {
            Plan(recipe: recipe, servings: 0, lines: [], addAtServing: [], waterML: 0, totalML: 0, perGlassML: 0,
                 capacityML: capacity, shakeAtServing: false, hasFreshJuice: fresh, limited: false, unavailable: reason)
        }
        guard !recipe.items.filter { !$0.optional }.isEmpty,
              recipe.items.allSatisfy({ $0.amount.value.isFinite && $0.amount.value > 0 && catalog[$0.ingredient] != nil }) else {
            return unavailable(.amount)
        }
        if recipe.items.contains(where: { item in
            catalog.lineage(of: item.ingredient).contains { catalog[$0]?.kind == .dairy || ["irish_cream", "cream_of_coconut"].contains($0.rawValue) }
        }) { return unavailable(.dairy) }
        if [.blend, .muddle, .layer, .whipShake].contains(recipe.method) || recipe.ice == .hot { return unavailable(.technique) }
        func atServing(_ item: RecipeItem) -> Bool {
            item.optional || sparkling(item.ingredient, catalog: catalog)
                || (item.amount.unit == .pinch && catalog[item.ingredient]?.kind == .pantry)
        }
        let later = recipe.items.filter(atServing)
        let inBottle = recipe.items.filter { !atServing($0) }
        // A solid, spoonful of sugar or an unmeasured ingredient cannot become a cumulative liquid mark.
        guard !inBottle.isEmpty, inBottle.allSatisfy({ item in
            item.amount.millilitres != nil && !(catalog[item.ingredient]?.kind == .pantry && !item.amount.unit.isMillilitres)
        }) else { return unavailable(.amount) }
        let rawML = inBottle.reduce(0.0) { $0 + ($1.amount.millilitres ?? 0) }
        guard rawML.isFinite, rawML >= 5 else { return unavailable(.amount) }
        let shakes = recipe.method == .shake
        // Estimate only the water that would otherwise arrive through stirring. Fresh/shaken mixes get finished over
        // ice at service, and fizzy drinks retain their original mixer ratio without extra pre-dilution.
        var liquidRecipe = recipe
        liquidRecipe.items = inBottle
        let estimate = StrengthEstimator(catalog: catalog).estimate(liquidRecipe)
        let predilute = recipe.method == .stir && later.allSatisfy(\.optional)
        if predilute && !estimate.isKnown { return unavailable(.amount) }
        let waterPerGlass = predilute ? max(0, estimate.volume - rawML) * (recipe.ice == .none ? 1 : 0.5) : 0
        let perGlass = rawML + waterPerGlass
        guard perGlass.isFinite, perGlass > 0 else { return unavailable(.amount) }
        // Leave 5% headspace in a measured vessel. No request can produce more than a two-litre batch.
        let maximum = Int(min(200, max(0, capacity * 0.95 / perGlass)).rounded(.down))
        let servings = max(0, min(requested ?? maximum, maximum))
        guard servings > 0 else { return unavailable(.capacity) }
        var total = 0.0
        let lines = inBottle.enumerated().map { index, item in
            let volume = (item.amount.millilitres ?? 0) * Double(servings)
            total += volume
            return Line(id: index, ingredient: item.ingredient, amount: Amount(volume, .ml), cumulativeML: total)
        }
        let water = waterPerGlass * Double(servings)
        return Plan(recipe: recipe, servings: servings, lines: lines, addAtServing: later, waterML: water,
                    totalML: total + water, perGlassML: perGlass, capacityML: capacity, shakeAtServing: shakes,
                    hasFreshJuice: fresh, limited: requested.map { servings < $0 } ?? false, unavailable: nil)
    }

    public static func sparkling(_ id: IngredientID, catalog: Catalog) -> Bool {
        catalog.lineage(of: id).contains {
            catalog[$0]?.kind == .soda || ["sparkling_wine", "moscato", "beer", "cider"].contains($0.rawValue)
        }
    }
}
