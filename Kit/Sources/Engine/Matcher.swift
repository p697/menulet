import Catalog

/// What the user has at home: ingredient ids they own, plus staples assumed always available.
public struct Pantry: Sendable, Hashable {
    public var owned: Set<IngredientID>
    public var includesStaples: Bool

    /// Things every kitchen has; never block a recipe.
    public static let staples: Set<IngredientID> = Set(Catalog.staples.map(\.id))

    public init(owned: Set<IngredientID> = [], includesStaples: Bool = true) {
        self.owned = owned; self.includesStaples = includesStaples
    }

    public func contains(_ id: IngredientID) -> Bool { owned.contains(id) || (includesStaples && Self.staples.contains(id)) }
}

/// How a single recipe line is covered by the pantry.
public enum LineStatus: Sendable, Hashable {
    /// Owned exactly, or in a more specific form.
    case have(IngredientID)
    /// Not owned, but a reasonable stand-in is. `note` explains the trade-off.
    case substitute(with: IngredientID, note: String?)
    case uncertain(IngredientID)
    case missing
    /// Missing, but the line is optional (garnish, finishing touch).
    case optionalMissing

    public var needsConfirmation: Bool { if case .uncertain = self { true } else { false } }
    public var blocksMaking: Bool { self == .missing || needsConfirmation }

    public var isSatisfied: Bool {
        switch self {
        case .have, .substitute, .optionalMissing: true
        case .missing, .uncertain: false
        }
    }
}

public struct LineMatch: Sendable, Hashable {
    public let item: RecipeItem
    public let status: LineStatus
}

public struct RecipeMatch: Sendable, Hashable, Identifiable {
    public let recipe: Recipe
    public let lines: [LineMatch]

    public var id: String { recipe.id }
    public var missing: [IngredientID] { lines.filter { $0.status.blocksMaking }.map(\.item.ingredient) }
    public var missingCount: Int { lines.reduce(0) { $0 + ($1.status.blocksMaking ? 1 : 0) } }
    public var canMake: Bool { missingCount == 0 }
    public var usesSubstitute: Bool {
        lines.contains { if case .substitute = $0.status { true } else { false } }
    }
}

/// Precomputed answers to "is this ingredient covered, and by what?" for one pantry.
///
/// Built once per pantry so matching a recipe line is a couple of dictionary lookups.
public struct PantryIndex: Sendable {
    public let pantry: Pantry
    /// Ingredient → the owned ingredient that covers it (same thing at any level of specificity).
    let cover: [IngredientID: IngredientID]
    let uncertain: [IngredientID: IngredientID]

    public init(pantry: Pantry, catalog: Catalog) {
        self.pantry = pantry
        var cover: [IngredientID: IngredientID] = [:]
        var uncertain: [IngredientID: IngredientID] = [:]
        let bottles = pantry.owned.sorted()
        for owned in bottles {
            cover[owned] = owned
        }
        // One-way "gives you": a lemon covers lemon juice (and anything under it).
        for owned in bottles {
            for provided in catalog[owned]?.provides ?? [] {
                for id in [provided] + catalog.descendants(of: provided) where cover[id] == nil { cover[id] = owned }
            }
        }
        for owned in bottles {
            // A generic rum entry does not prove that a specific style is present.
            for descendant in catalog.descendants(of: owned) where uncertain[descendant] == nil { uncertain[descendant] = owned }
            // … and owning something specific covers its more general forms.
            for ancestor in catalog.lineage(of: owned).dropFirst() {
                if cover[ancestor] == nil { cover[ancestor] = owned }
            }
        }
        if pantry.includesStaples { for staple in Pantry.staples { cover[staple] = staple } }
        self.cover = cover
        self.uncertain = uncertain
    }

    public func covering(_ id: IngredientID) -> IngredientID? { cover[id] }
}

/// Decides, line by line, whether the pantry can make a recipe.
///
/// Rules, in order:
/// Specific varieties cover general requirements; generic inventory needs confirmation for a specific style.
/// Only substitutions explicitly listed on the required ingredient are offered, and never one with alcohol for an
/// alcohol-free drink.
public struct Matcher: Sendable {
    public let catalog: Catalog

    public init(catalog: Catalog) { self.catalog = catalog }

    public func index(for pantry: Pantry) -> PantryIndex { PantryIndex(pantry: pantry, catalog: catalog) }

    public func match(_ recipe: Recipe, pantry: Pantry) -> RecipeMatch { match(recipe, index: index(for: pantry)) }

    public func match(_ recipe: Recipe, index: PantryIndex) -> RecipeMatch {
        RecipeMatch(recipe: recipe, lines: recipe.items.map {
            LineMatch(item: $0, status: status(of: $0, index: index, alcoholFree: recipe.isNonAlcoholic))
        })
    }

    public func matchAll(pantry: Pantry) -> [RecipeMatch] {
        let index = index(for: pantry)
        return catalog.recipes.map { match($0, index: index) }
    }

    /// `alcoholFree`: the line belongs to an alcohol-free drink, so a stand-in with alcohol is never offered.
    public func status(of item: RecipeItem, index: PantryIndex, alcoholFree: Bool = false) -> LineStatus {
        if let owned = index.covering(item.ingredient), !alcoholFree || catalog.alcoholFraction(of: owned) == 0 {
            return .have(owned)
        }
        if !item.optional, let generic = index.uncertain[item.ingredient],
           !alcoholFree || catalog.alcoholFraction(of: generic) == 0 { return .uncertain(generic) }
        if let sub = substitute(for: item.ingredient, index: index, alcoholFree: alcoholFree) {
            return .substitute(with: sub.id, note: sub.note)
        }
        return item.optional ? .optionalMissing : .missing
    }

    func substitute(for id: IngredientID, index: PantryIndex, alcoholFree: Bool = false) -> Substitute? {
        // Substitutions must be explicitly approved for this requirement, never inferred from a sibling category.
        for candidate in catalog[id]?.substitutes ?? [] {
            guard let owned = index.covering(candidate.id) else { continue }
            if alcoholFree && (catalog.alcoholFraction(of: candidate.id) != 0 || catalog.alcoholFraction(of: owned) != 0) { continue }
            return Substitute(id: owned, note: candidate.note)
        }
        return nil
    }
}
