import Catalog

/// What circling one more kitchen item would do.
public enum KitchenHint: Sendable, Hashable {
    /// On its own it makes this many more drinks.
    case adds(Int)
    /// On its own it makes nothing more, but circled with `partner` the two make this many more.
    case pairs(with: IngredientID, adds: Int)
}

/// Answers "what in the kitchen would make more drinks tonight?" for 翻翻冰箱: like `NextBottleAdvisor` with a purchase,
/// it adds each kitchen item to the cabinet, and each pair of them, and matches again. Counts drinks, not versions, and
/// like the menu leaves alcohol-free drinks out unless asked; swaps count, as on 今晚能调 (sugar for syrup is the usual one).
public struct KitchenAdvisor: Sendable {
    public struct Advice: Sendable, Hashable {
        /// Drinks the cabinet makes with the circled items that it doesn't make alone.
        public var gained: Int
        /// What circling each item not yet circled would do; nothing for one that wouldn't help.
        public var hints: [IngredientID: KitchenHint]
    }

    /// The kitchen items not already in the cabinet, in the order given.
    public let items: [IngredientID]
    private let pantry: Pantry
    private let matcher: Matcher
    private let recipes: [Recipe]
    /// Drinks the cabinet makes on its own.
    private let made: Set<String>

    public init(catalog: Catalog, pantry: Pantry, items: [IngredientID] = Kitchen.items(), includesNonAlcoholic: Bool = false) {
        self.pantry = pantry
        self.items = items.filter { catalog[$0] != nil && !pantry.owned.contains($0) }
        let matcher = Matcher(catalog: catalog)
        let offMenu = includesNonAlcoholic ? [] : Set(catalog.drinks.filter(\.isNonAlcoholic).map(\.cocktailID))
        let recipes = catalog.recipes.filter { !offMenu.contains($0.cocktailID) }
        let index = matcher.index(for: pantry)
        self.matcher = matcher
        self.recipes = recipes
        made = Set(recipes.filter { matcher.match($0, index: index).canMake }.map(\.cocktailID))
    }

    public func advice(circling circled: Set<IngredientID>) -> Advice {
        let base = pantry.owned.union(circled)
        let index = matcher.index(for: Pantry(owned: base))
        let makes = Set(recipes.filter { matcher.match($0, index: index).canMake }.map(\.cocktailID))
        let rest = items.filter { !circled.contains($0) }
        // Only what the whole kitchen could finish is worth trying item by item.
        let everything = matcher.index(for: Pantry(owned: base.union(rest)))
        let open = recipes.filter { !makes.contains($0.cocktailID) && matcher.match($0, index: everything).canMake }

        var tried: [Set<IngredientID>: Int] = [:]
        func adds(_ extra: Set<IngredientID>) -> Int {
            if let known = tried[extra] { return known }
            let index = matcher.index(for: Pantry(owned: base.union(extra)))
            let count = Set(open.filter { matcher.match($0, index: index).canMake }.map(\.cocktailID)).count
            tried[extra] = count
            return count
        }

        var hints: [IngredientID: KitchenHint] = [:]
        for item in rest {
            let alone = adds([item])
            if alone > 0 {
                hints[item] = .adds(alone)
                continue
            }
            // The partner this one helps most, beyond what the partner makes alone; then the bigger total, then list order.
            var best: (partner: IngredientID, adds: Int, gain: Int)?
            for partner in rest where partner != item {
                let both = adds([item, partner])
                let gain = both - adds([partner])
                if gain > 0, gain > best?.gain ?? 0 || (gain == best?.gain && both > best?.adds ?? 0) {
                    best = (partner, both, gain)
                }
            }
            if let best { hints[item] = .pairs(with: best.partner, adds: best.adds) }
        }
        return Advice(gained: makes.subtracting(made).count, hints: hints)
    }
}
