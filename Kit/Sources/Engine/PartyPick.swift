import Catalog

/// An evening's drinks chosen from what is at home: tastes, spirits and glasses as far apart as the shelf allows, light
/// before strong, and one without alcohol for whoever wants it.
public enum PartyPick {
    /// Fewer than this is not a menu yet; the shelf needs filling first.
    public static let fewest = 3
    public static let most = 7

    /// `ready` is what can be made now, house recipes and the reader's own alike. The same shelf and seed give the same evening.
    public static func drinks(from ready: [DrinkSummary], count: Int = 5, seed: UInt64) -> [Recipe] {
        var seen = Set<String>()
        let pool = ready.filter { $0.canMake && seen.insert($0.recipe.cocktailID).inserted }
        let gentle = pool.filter { $0.recipe.isNonAlcoholic }, strong = pool.filter { !$0.recipe.isNonAlcoholic }
        var random = SeededDraw(seed)
        // Names people know come first, by a little: enough to settle a tie, never enough to repeat a spirit.
        let leaning = strong.map { drink in
            random.next() * 1.5 + (Catalog.famousRank(of: drink.recipe.cocktailID) == nil ? 0 : 0.9) - Double(drink.recipe.difficulty) * 0.12
        }
        var chosen: [Int] = []
        while chosen.count < min(count - (gentle.isEmpty ? 0 : 1), strong.count) {
            let next = strong.indices.filter { !chosen.contains($0) }.max { a, b in
                score(strong[a].recipe, leaning[a], beside: chosen.map { strong[$0].recipe }) < score(strong[b].recipe, leaning[b], beside: chosen.map { strong[$0].recipe })
            }
            guard let next else { break }
            chosen.append(next)
        }
        var evening = chosen.map { strong[$0] }.sorted { ($0.strength.abv, $0.id) < ($1.strength.abv, $1.id) }.map(\.recipe)
        let zeros = gentle.map { drink in (drink.recipe, random.next() * 1.4 - likeness(drink.recipe, evening) ) }
        if let zero = zeros.max(by: { $0.1 < $1.1 }) { evening.append(zero.0) }
        return evening
    }

    private static func score(_ recipe: Recipe, _ leaning: Double, beside others: [Recipe]) -> Double {
        leaning - likeness(recipe, others)
    }

    private static func likeness(_ recipe: Recipe, _ others: [Recipe]) -> Double {
        others.reduce(0) { sum, other in
            sum + (recipe.base != nil && recipe.base == other.base ? 1.4 : 0) + (recipe.glass == other.glass ? 0.6 : 0)
                + Double(Set(recipe.flavors).intersection(other.flavors).count) * 0.45
        }
    }
}

private struct SeededDraw {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed }
    /// 0..<1 (SplitMix64).
    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((mixed ^ (mixed >> 31)) >> 11) / Double(1 << 53)
    }
}
