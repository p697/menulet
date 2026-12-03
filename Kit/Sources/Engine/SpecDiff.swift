import Catalog
import enum Catalog.Method
import Foundation

/// Differences in one glass, independent of the number made. Frozen baselines keep catalog updates from rewriting
/// history; callers explicitly label comparisons made against today's recipe for old snapshots.
public enum SpecDiff {
    public enum Change: Hashable, Sendable {
        case amount(IngredientID, before: Amount?, after: Amount?)
        case brand(IngredientID, before: String?, after: String?)
        case method(before: Method, after: Method)
        case ice(before: Ice, after: Ice)
    }

    public struct Report: Hashable, Sendable {
        public var changes: [Change]
        public var unchangedIngredients: Int
        public var isEmpty: Bool { changes.isEmpty }
    }

    public static func diff(base: RecipeBaseline, actual: RecipeSnapshot) -> Report {
        var unused = Set(base.recipe.items.indices)
        var changes: [Change] = []
        var unchanged = 0
        for item in actual.recipe.items {
            let candidates = unused.sorted().filter { base.recipe.items[$0].ingredient == item.ingredient }
            // Repeated materials keep their closest matching line; changing list order alone creates no fake changes.
            let index = candidates.first(where: { equal(base.recipe.items[$0].amount, item.amount) })
                ?? candidates.first(where: { base.recipe.items[$0].amount.unit == item.amount.unit }) ?? candidates.first
            guard let index else { changes.append(.amount(item.ingredient, before: nil, after: item.amount)); continue }
            unused.remove(index)
            let before = base.recipe.items[index].amount
            if equal(before, item.amount) { unchanged += 1 }
            else { changes.append(.amount(item.ingredient, before: before, after: item.amount)) }
        }
        for index in unused.sorted() {
            let item = base.recipe.items[index]
            changes.append(.amount(item.ingredient, before: item.amount, after: nil))
        }
        // Cabinet snapshots may include unrelated bottles; compare only the ingredients present in this drink.
        let ingredients = Set(base.recipe.items.map(\.ingredient) + actual.recipe.items.map(\.ingredient))
        for id in ingredients.sorted() {
            let before = brand(base.brands[id.rawValue]), after = brand(actual.brands[id.rawValue])
            if before != after { changes.append(.brand(id, before: before, after: after)) }
        }
        if base.recipe.method != actual.recipe.method { changes.append(.method(before: base.recipe.method, after: actual.recipe.method)) }
        if base.recipe.ice != actual.recipe.ice { changes.append(.ice(before: base.recipe.ice, after: actual.recipe.ice)) }
        return Report(changes: changes, unchangedIngredients: unchanged)
    }

    /// A personal version refers to its specific source, never to itself. Legacy personal recipes know only a group.
    public static func reference(for recipe: Recipe, in catalog: Catalog) -> Recipe? {
        guard recipe.isPersonal else { return catalog.recipe(recipe.id) }
        if let id = recipe.sourceRecipeID, id != recipe.id { return catalog.recipe(id) }
        if recipe.cocktailID != recipe.id {
            return catalog.versions(of: recipe.cocktailID).first { !$0.isPersonal }
        }
        return catalog.recipe(recipe.id)
    }

    private static func brand(_ text: String?) -> String? {
        let value = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    private static func equal(_ lhs: Amount, _ rhs: Amount) -> Bool {
        // Top-up and a measured pour have different meaning even when the guide volumes happen to match.
        if lhs.unit == .topUp || rhs.unit == .topUp { return lhs.unit == rhs.unit && abs(lhs.value - rhs.value) < 0.0001 }
        // A dash/drop has an estimated volume for strength calculations, not an exact conversion for a recipe.
        if [.dash, .drop].contains(lhs.unit) || [.dash, .drop].contains(rhs.unit) {
            return lhs.unit == rhs.unit && abs(lhs.value - rhs.value) < 0.0001
        }
        if let a = lhs.millilitres, let b = rhs.millilitres { return abs(a - b) < 0.0001 }
        return lhs.unit == rhs.unit && abs(lhs.value - rhs.value) < 0.0001
    }
}
