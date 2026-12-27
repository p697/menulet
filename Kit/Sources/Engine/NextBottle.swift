import Catalog

/// A purchase suggestion: buy `ingredient`, and these drinks become makeable.
public struct BottleSuggestion: Sendable, Hashable, Identifiable {
    public let ingredient: IngredientID
    /// Recipes that become fully makeable after buying it.
    public let unlocks: [Recipe]
    /// Recipes that get one step closer (still missing exactly one other thing afterwards).
    public let nearer: [Recipe]

    public var id: IngredientID { ingredient }
}

/// Answers "which single bottle should I buy next?" by simulating each realistic purchase.
public struct NextBottleAdvisor: Sendable {
    public let catalog: Catalog
    private let matcher: Matcher

    public init(catalog: Catalog) {
        self.catalog = catalog
        matcher = Matcher(catalog: catalog)
    }

    /// Ranked suggestions, best first. `weight` lets callers favour recipes matching the user's taste (default 1).
    /// Like the main menu, alcohol-free drinks count only when `includesNonAlcoholic` is set.
    public func suggestions(
        for pantry: Pantry,
        limit: Int = 5,
        includesNonAlcoholic: Bool = false,
        weight: (Recipe) -> Double = { _ in 1 }
    ) -> [BottleSuggestion] {
        let offMenu = includesNonAlcoholic ? [] : Set(catalog.drinks.filter(\.isNonAlcoholic).map(\.cocktailID))
        let current = matcher.matchAll(pantry: pantry).filter { !offMenu.contains($0.recipe.cocktailID) }
        let alreadyMakeable = Set(current.filter(\.canMake).map { $0.recipe.cocktailID })
        let reachable = current.filter { !$0.lines.contains(where: { $0.status.needsConfirmation }) && (1...2).contains($0.missingCount) && !alreadyMakeable.contains($0.recipe.cocktailID) }
        // Each candidate remembers which requirement(s) it would fill, so varieties can fold back into them.
        var requested: [IngredientID: Set<IngredientID>] = [:]
        var affected: [IngredientID: [Int]] = [:]
        for (offset, match) in reachable.enumerated() {
            for id in match.missing {
                for candidate in purchasable(for: id) { requested[candidate, default: []].insert(id) }
                affected[id, default: []].append(offset)
                for substitute in catalog[id]?.substitutes ?? [] {
                    affected[substitute.id, default: []].append(offset)
                }
            }
        }
        let candidates = Set(requested.keys)
        let scored: [(suggestion: BottleSuggestion, score: Double)] = candidates.compactMap { candidate in
            var extended = pantry
            extended.owned.insert(candidate)
            let index = matcher.index(for: extended)
            // A purchase can help only if it covers a missing line or one of its substitutes.
            // Use the pantry's actual coverage (including ancestors and provided ingredients).
            var offsets = Set<Int>()
            for (id, owned) in index.cover where owned == candidate {
                if let matches = affected[id] { offsets.formUnion(matches) }
            }
            var unlocks: [Recipe] = []
            var nearer: [Recipe] = []
            // Recheck whole recipes in catalog order: a new generic bottle can also turn a
            // substitution into a line that needs confirmation.
            for offset in offsets.sorted() {
                let match = reachable[offset]
                let after = matcher.match(match.recipe, index: index).missingCount
                if after == 0 { unlocks.append(match.recipe) } else if after < match.missingCount { nearer.append(match.recipe) }
            }
            var unlocked = Set<String>()
            unlocks = unlocks.filter { unlocked.insert($0.cocktailID).inserted }
            var closer = Set<String>()
            nearer = nearer.filter { !unlocked.contains($0.cocktailID) && closer.insert($0.cocktailID).inserted }
            guard !unlocks.isEmpty else { return nil }
            let score = unlocks.reduce(0) { $0 + weight($1) } + 0.25 * nearer.reduce(0) { $0 + weight($1) }
            return (BottleSuggestion(ingredient: candidate, unlocks: unlocks, nearer: nearer), score)
        }
        return Self.collapsingVarieties(scored, requested: requested, catalog: catalog)
            .sorted { lhs, rhs in
                lhs.score != rhs.score ? lhs.score > rhs.score : lhs.suggestion.ingredient < rhs.suggestion.ingredient
            }
            .prefix(limit)
            .map(\.suggestion)
    }

    /// When several varieties fill the same requirement and unlock the same drinks (any whiskey would do),
    /// suggest the most general of them once instead of crowding the list with each variety.
    static func collapsingVarieties(_ scored: [(suggestion: BottleSuggestion, score: Double)],
                                    requested: [IngredientID: Set<IngredientID>], catalog: Catalog)
        -> [(suggestion: BottleSuggestion, score: Double)] {
        Dictionary(grouping: scored) { $0.suggestion.unlocks.map(\.cocktailID).sorted().joined(separator: ",") }.values.flatMap { members in
            guard members.count > 1, let first = members.first else { return members }
            let shared = members.dropFirst().reduce(requested[first.suggestion.ingredient] ?? []) {
                $0.intersection(requested[$1.suggestion.ingredient] ?? [])
            }
            // The most general requirement they all fill that is one of them too, e.g. whiskey rather than scotch: buying it
            // makes exactly what the row promises, where plain whiskey would not make an Old Fashioned that asks for bourbon.
            let generality = { (id: IngredientID) in (catalog.lineage(of: id).count, id) }
            guard let target = members.filter({ shared.contains($0.suggestion.ingredient) })
                .min(by: { generality($0.suggestion.ingredient) < generality($1.suggestion.ingredient) })
            else { return members }
            return [target]
        }
    }

    /// Both an ordinary material and its more specific varieties remain purchase candidates.
    func purchasable(for id: IngredientID) -> [IngredientID] {
        // The user's own custom bottles are not something to go and buy.
        ([id] + catalog.descendants(of: id)).filter { !$0.isCustom }
    }
}
