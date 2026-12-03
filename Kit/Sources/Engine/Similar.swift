import Catalog
import Foundation

/// "More like this" under a recipe: the drinks that share its telling ingredients and its taste.
public enum SimilarDrinks {
    /// How many of the closest drinks the makeable ones are picked from, ahead of closer ones that are not.
    static let shortlist = 6
    /// Below this a drink shares too little to be called similar.
    static let threshold = 0.2

    /// Up to `limit` drinks like `recipe` from `drinks` (one summary per drink, e.g. the whole menu with its alcohol-free
    /// drinks), makeable ones first among the closest few. Other versions of the same drink are left out, and an
    /// alcohol-free drink is only matched with alcohol-free ones, an alcoholic one only with alcoholic ones.
    public static func pick(for recipe: Recipe, among drinks: [DrinkSummary], catalog: Catalog, limit: Int = 3) -> [DrinkSummary] {
        // A drink's editorial default says whether it is alcohol-free, so a personal version counts as its drink.
        func isAlcoholFree(_ recipe: Recipe) -> Bool { (catalog.recipe(recipe.cocktailID) ?? recipe).isNonAlcoholic }
        let alcoholFree = isAlcoholFree(recipe)
        let pool = drinks.filter { $0.recipe.cocktailID != recipe.cocktailID && isAlcoholFree($0.recipe) == alcoholFree }
        let made = pool.map { families(of: $0.recipe, catalog: catalog) }
        // What many drinks share (lime, syrup, gin) says less than what few do (Campari, sweet vermouth).
        var counts: [IngredientID: Int] = [:]
        for set in made { for id in set { counts[id, default: 0] += 1 } }
        let total = Double(pool.count + 1)
        func weight(_ id: IngredientID) -> Double { log(total / Double(counts[id, default: 0] + 1)) + 0.1 }

        let mine = families(of: recipe, catalog: catalog)
        let flavors = Set(recipe.flavors)
        let scored = zip(pool, made).compactMap { drink, theirs -> (drink: DrinkSummary, score: Double)? in
            let shared = mine.intersection(theirs)
            guard !shared.isEmpty else { return nil }
            let ingredients = shared.reduce(0) { $0 + weight($1) } / mine.union(theirs).reduce(0) { $0 + weight($1) }
            let taste = jaccard(flavors, Set(drink.recipe.flavors))
            let score = 0.75 * ingredients + 0.25 * taste
            return score >= threshold ? (drink, score) : nil
        }
        let ranked = scored.sorted { a, b in a.score != b.score ? a.score > b.score : a.drink.id < b.drink.id }
        let closest = ranked.prefix(shortlist).map(\.drink)
        return Array((closest.filter(\.canMake) + closest.filter { !$0.canMake }).prefix(limit))
    }

    /// The families a drink is made from (bourbon and rye both count as whiskey), leaving out optional touches and
    /// the water and ice every drink has.
    static func families(of recipe: Recipe, catalog: Catalog) -> Set<IngredientID> {
        Set(recipe.items.filter { !$0.optional && !staples.contains($0.ingredient) }.map { catalog.root(of: $0.ingredient) })
    }

    private static let staples = Set(Catalog.staples.map(\.id))

    private static func jaccard<T>(_ a: Set<T>, _ b: Set<T>) -> Double {
        let union = a.union(b).count
        return union == 0 ? 0 : Double(a.intersection(b).count) / Double(union)
    }
}
