import Catalog
import Engine

/// A published version is matched before deduplicating its cocktail. Keep the
/// exact winning version so the printed ingredients always agree with the match.
struct RecipeShelf: Sendable {
    enum Band: String, CaseIterable, Sendable {
        case zero, light, medium, strong

        init?(_ recipe: Recipe, _ strength: Strength) {
            if recipe.isNonAlcoholic { self = .zero; return }
            guard strength.isKnown, strength.abv > 0 else { return nil }
            self = strength.abv < 0.10 ? .light : strength.abv <= 0.20 ? .medium : .strong
        }

        var title: String {
            switch self {
            case .zero: L10n.tr("无酒精")
            case .light: "< 10%"
            case .medium: "10–20%"
            case .strong: "> 20%"
            }
        }
    }

    struct Filter: Equatable, Sendable {
        var flavor: Flavor?
        var band: Band?
        var method: Method?
        var beginner: Bool?

        func includes(_ row: Row) -> Bool {
            (flavor == nil || row.recipe.flavors.contains { $0 == flavor }) &&
            (band == nil || row.band == band) &&
            (method == nil || row.recipe.method == method || (method == .shake && row.recipe.method == .whipShake)) &&
            (beginner == nil || (row.recipe.difficulty == 1) == beginner)
        }
    }

    struct Row: Sendable {
        let recipe: Recipe
        let family: DrinkFamily
        let band: Band?
        let required: [IngredientID]
    }

    struct Match {
        var ready: [Recipe] = []
        var near: [Recipe] = []
        var missing: [String: IngredientID] = [:]
    }

    static let quick: [IngredientID] = ["gin", "tonic_water", "lime_juice", "white_rum", "soda_water",
                                        "mint", "orange_juice", "lemon_juice", "simple_syrup", "campari"]
    static let light = ["mojito", "spritz", "gin_tonic"]
    static let prelude = ["negroni", "mojito", "spritz", "espresso_martini", "daiquiri", "tequila_sunrise",
                          "gin_tonic", "ramos_gin_fizz", "margarita", "dry_martini", "clover_club", "old_fashioned",
                          "whiskey_sour", "cosmopolitan", "paloma", "pina_colada", "blue_lagoon", "cuba_libre",
                          "boulevardier", "mai_tai"]
    static let order: [DrinkFamily] = [.gin, .rum, .whiskey, .vodka, .agave, .brandy, .aperitif, .liqueur, .other]
    static let edition = RecipeShelf(catalog: .shared)
    let rows: [Row]
    let ingredients: [IngredientID]

    init(catalog: Catalog) {
        let estimator = StrengthEstimator(catalog: catalog)
        let leading = Set(Self.prelude)
        let ordered = Self.prelude.compactMap(catalog.recipe) + catalog.recipes.filter { !leading.contains($0.id) }
        rows = ordered.map { recipe in
            var seen = Set<IngredientID>()
            let required = recipe.items.compactMap { item -> IngredientID? in
                guard !item.optional, item.ingredient != "ice", seen.insert(item.ingredient).inserted else { return nil }
                return item.ingredient
            }
            return Row(recipe: recipe, family: .of(recipe, in: catalog),
                       band: Band(recipe, estimator.estimate(recipe)), required: required)
        }
        ingredients = Set(rows.flatMap(\.required)).sorted()
    }

    func select(_ filter: Filter, family: DrinkFamily?, includingZero: Bool) -> [Recipe] {
        var seen = Set<String>()
        let matches = rows.compactMap { row -> Recipe? in
            guard includingZero || filter.band == .zero || !row.recipe.isNonAlcoholic,
                  family == nil || family == row.family, filter.includes(row),
                  seen.insert(row.recipe.cocktailID).inserted else { return nil }
            return row.recipe
        }
        if family == nil && filter == Filter() && matches.count >= 12 {
            return Array(matches[4..<12] + matches.prefix(4) + matches.dropFirst(12))
        }
        return matches
    }

    func match(_ picked: Set<IngredientID>) -> Match {
        guard !picked.isEmpty else { return Match() }
        var result = Match()
        var ready = Set<String>(), almost = Set<String>()
        for row in rows where !row.required.isEmpty {
            var missing: IngredientID?
            var skip = false
            for id in row.required where !picked.contains(id) {
                if missing != nil { skip = true; break }
                missing = id
            }
            if skip { continue }
            let key = row.recipe.cocktailID
            if let missing {
                if row.required.count > 1, almost.insert(key).inserted {
                    result.near.append(row.recipe)
                    result.missing[row.recipe.id] = missing
                }
            } else if ready.insert(key).inserted { result.ready.append(row.recipe) }
        }
        result.near.removeAll { ready.contains($0.cocktailID) }
        return result
    }
}
