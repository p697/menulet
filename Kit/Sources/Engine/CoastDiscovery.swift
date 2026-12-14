import Catalog

/// An optional clue for the freestyle counter. A match describes liquid
/// ingredients only. Ice, glass, appearance and technique still belong to the player.
public struct CoastDiscovery: Equatable, Sendable {
    public let recipe: Recipe
    public let addition: Addition?
    public let sameRatio: Bool
    public private(set) var finishing: CoastCup.Move?

    public struct Addition: Equatable, Sendable {
        public let id: IngredientID
        public let ml: Double
    }

    /// Resolve once per committed edit, not while pouring. Only the bundled
    /// recipes enter the index. A private recipe never becomes a public clue.
    public static func recognize(_ cup: CoastCup) -> Self? {
        guard cup.mint == nil, cup.sugar == nil, (2...6).contains(cup.measures.count), cup.volume > 0 else { return nil }
        let catalog = Catalog.shared
        let hasSpirit = cup.measures.contains { catalog.containsAlcohol($0.id) }
        let amounts = Dictionary(cup.measures.map { ($0.id, $0.ml) }, uniquingKeysWith: +)
        guard amounts.count == cup.measures.count else { return nil }

        var best: Self?
        var bestScore = Double.infinity
        for id in CoastOrder.discoveries(for: Array(amounts.keys)).prefix(12) {
            guard let recipe = catalog.recipe(id), recipe.items.count <= 48,
                  hasSpirit || recipe.isNonAlcoholic else { continue }
            let required = recipe.items.filter { !$0.optional }
            guard required.count == amounts.count || required.count == amounts.count + 1 else { continue }
            var missing: RecipeItem?
            var reference = 0.0
            var found = 0
            for item in required {
                guard let ml = item.amount.millilitres, ml.isFinite, ml > 0,
                      let ingredient = catalog[item.ingredient], CoastCup.accepts(ingredient) else { break }
                if amounts[item.ingredient] == nil {
                    guard missing == nil else { break }
                    missing = item
                } else {
                    found += 1
                    reference += ml
                }
            }
            guard reference > 0, found == amounts.count,
                  found + (missing == nil ? 0 : 1) == required.count else { continue }
            let scale = cup.volume / reference
            var error = 0.0
            for item in required {
                if let measured = amounts[item.ingredient], let ml = item.amount.millilitres {
                    error = max(error, abs(measured / (ml * scale) - 1))
                }
            }
            var addition: Addition?
            if let missing, let base = missing.amount.millilitres {
                // Keep the player's existing proportions, never change past pours.
                let ml = (base * scale * 10).rounded() / 10
                guard error <= 0.45, ml >= 0.1, ml <= cup.remaining, ml <= base * 1.5 else { continue }
                addition = Addition(id: missing.ingredient, ml: ml)
            }
            // An exact set always outranks a missing ingredient. Ties retain
            // editorial order so undoing a pour brings back the very same hint.
            if best != nil, best?.addition == nil, addition != nil { continue }
            if (best?.addition == nil) == (addition == nil), error >= bestScore - 0.000001 { continue }
            best = Self(recipe: recipe, addition: addition, sameRatio: addition == nil && error <= 0.025)
            bestScore = error
        }
        if let match = best, match.sameRatio {
            best?.finishing = finish(match.recipe, cup: cup)
        }
        return best
    }

    /// Offer a single non-destructive finishing touch, never a different pour.
    /// Keep a float intact, don't displace existing ice or fruit and don't
    /// suggest shaking after a top-up. The player can stop at any point.
    private static func finish(_ recipe: Recipe, cup: CoastCup) -> CoastCup.Move? {
        let catalog = Catalog.shared
        guard let practice = CoastPractice(recipe, catalog: catalog), !practice.simplified, !practice.half else { return nil }
        let target = practice.target
        let ice = cup.hasIce ? cup.ice : target.ice
        guard (!cup.hasIce || CoastCup.acceptsIce(target.glass)),
              cup.volume <= CoastCup.capacity(target.glass, ice) else { return nil }
        if cup.glass != target.glass { return .glass(target.glass) }
        if !cup.hasIce, target.hasIce, target.technique != .shake, cup.layer == nil { return .ice(target.ice) }
        if let method = target.technique, cup.technique == nil,
           cup.layer == nil, target.layer == nil, cup.garnishes.isEmpty,
           target.mixedCount == target.measures.count,
           method != .shake || (!cup.hasIce && !cup.hasBubbles(in: catalog)) {
            return .mix(method)
        }
        if !cup.hasIce, target.hasIce, cup.technique == .shake { return .ice(target.ice) }
        for fruit in target.garnishes where !cup.garnishes.contains(fruit) {
            if fruit == .saltRim || fruit == .sugarRim { continue }
            var test = cup
            let move = CoastCup.Move.garnish(fruit)
            if (try? test.apply(move, in: catalog)) != nil && test.garnishes.count == cup.garnishes.count + 1 {
                return move
            }
        }
        return nil
    }
}
