import Foundation

/// The bundled, read-only knowledge base: ingredients, products and recipes.
public struct Catalog: Sendable {
    public let ingredients: [IngredientID: Ingredient]
    public let products: [Product]
    public let recipes: [Recipe]

    private let recipeIndex: [String: Int]
    private let drinkIndices: [Int]
    private let versionIndices: [String: [Int]]
    private let childrenIndex: [IngredientID: [IngredientID]]
    private let lineageIndex: [IngredientID: [IngredientID]]
    private let descendantsIndex: [IngredientID: [IngredientID]]
    private let alcoholIndex: [IngredientID: Double]

    /// Things every kitchen has. Recipes may use them without the cabinet listing them.
    public static let staples: [Ingredient] = [
        Ingredient(id: "water", name: "水", nameEn: "Water", kind: .pantry, note: "常温或热水，按配方说的来", vessel: .jar, color: "#DCEBF0"),
        Ingredient(id: "ice", name: "冰块", nameEn: "Ice", kind: .pantry, vessel: .jar, color: "#E6F2F5"),
    ]

    public init(ingredients: [Ingredient], products: [Product], recipes: [Recipe]) {
        var all = Dictionary(ingredients.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for staple in Self.staples where all[staple.id] == nil { all[staple.id] = staple }
        self.ingredients = all
        self.products = products
        self.recipes = recipes
        recipeIndex = Dictionary(recipes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Index offsets, not copies of the recipes. Without an editorial version the first
        // one in the source is the default, even if another version sorts ahead of it.
        let groups = Dictionary(grouping: recipes.indices) { recipes[$0].cocktailID }
        drinkIndices = groups.keys.sorted().compactMap { id in
            groups[id]?.first { recipes[$0].id == id } ?? groups[id]?.first
        }
        versionIndices = groups.mapValues { indices in
            indices.sorted { lhs, rhs in
                let a = recipes[lhs], b = recipes[rhs]
                if (a.id == a.cocktailID) != (b.id == b.cocktailID) { return a.id == a.cocktailID }
                return a.id < b.id
            }
        }
        var children: [IngredientID: [IngredientID]] = [:]
        for ingredient in all.values {
            if let parent = ingredient.parent { children[parent, default: []].append(ingredient.id) }
        }
        childrenIndex = children.mapValues { $0.sorted() }

        // Lineage and descendants are asked for constantly while matching; compute them once.
        let byID = self.ingredients
        var lineages: [IngredientID: [IngredientID]] = [:]
        var descendants: [IngredientID: [IngredientID]] = [:]
        for id in byID.keys {
            var chain = [id]
            var current = id
            while let parent = byID[current]?.parent, !chain.contains(parent) {
                chain.append(parent)
                current = parent
            }
            lineages[id] = chain
            for ancestor in chain.dropFirst() { descendants[ancestor, default: []].append(id) }
        }
        lineageIndex = lineages
        descendantsIndex = descendants.mapValues { $0.sorted() }
        // Resolve inherited values once. Pouring and recommendation updates
        // only need one dictionary lookup per ingredient.
        alcoholIndex = lineages.compactMapValues { Self.alcoholFraction(in: $0, ingredients: byID) }
    }

    /// A snapshot exposes just its recorded recipe, even when all its ingredients are current.
    init(snapshot recipe: Recipe, sharingIngredientsOf current: Catalog) {
        ingredients = current.ingredients
        products = current.products
        childrenIndex = current.childrenIndex
        lineageIndex = current.lineageIndex
        descendantsIndex = current.descendantsIndex
        alcoholIndex = current.alcoholIndex
        recipes = [recipe]
        recipeIndex = [recipe.id: 0]
        drinkIndices = [0]
        versionIndices = [recipe.cocktailID: [0]]
    }

    public subscript(id: IngredientID) -> Ingredient? { ingredients[id] }

    public func recipe(_ id: String) -> Recipe? { recipeIndex[id].map { recipes[$0] } }

    public func index(ofRecipe id: String) -> Int? { recipeIndex[id] }

    /// Exactly one editorial default per drink. Extra versions never inflate the drink count.
    public var drinks: [Recipe] { drinkIndices.map { recipes[$0] } }

    public func versions(of cocktailID: String) -> [Recipe] {
        (versionIndices[cocktailID] ?? []).map { recipes[$0] }
    }

    /// `id` followed by each more general ancestor, e.g. `london_dry_gin`, `gin`.
    public func lineage(of id: IngredientID) -> [IngredientID] { lineageIndex[id] ?? [id] }

    public func children(of id: IngredientID) -> [IngredientID] { childrenIndex[id] ?? [] }

    /// Every ingredient below `id` in the hierarchy (not including `id`).
    public func descendants(of id: IngredientID) -> [IngredientID] { descendantsIndex[id] ?? [] }

    /// Root category of an ingredient (top of its lineage).
    public func root(of id: IngredientID) -> IngredientID { lineage(of: id).last ?? id }

    /// A missing ABV on a spirit is different from zero. Prefer an explicit
    /// measurement, then an inherited one. Keep unknown and contradictory
    /// values out of alcohol-free labels, filters and substitutions.
    public func alcoholFraction(of id: IngredientID) -> Double? { alcoholIndex[id] }

    private static func alcoholFraction(in chain: [IngredientID], ingredients: [IngredientID: Ingredient]) -> Double? {
        var requiresMeasurement = false
        for level in chain {
            guard let ingredient = ingredients[level] else { return nil }
            if let value = ingredient.abv {
                guard value.isFinite, (0...1).contains(value) else { return nil }
                if value == 0 && chain.contains(where: { id in
                    guard let item = ingredients[id] else { return true }
                    return (item.abv ?? 0) > 0 || item.kind == .bitters
                }) { return nil }
                return value
            }
            switch ingredient.kind {
            case .spirit, .liqueur, .wine, .bitters: requiresMeasurement = true
            default: break
            }
        }
        return requiresMeasurement ? nil : 0
    }

    public func isAlcoholFree(_ items: [RecipeItem]) -> Bool {
        !items.isEmpty && items.allSatisfy { alcoholFraction(of: $0.ingredient) == 0 }
    }

    /// Whether `id` brings any alcohol: an ABV anywhere up its lineage, or bitters, which are alcohol-based even where
    /// no ABV is listed. Alcohol-free drinks may use none of these.
    public func containsAlcohol(_ id: IngredientID) -> Bool {
        lineage(of: id).contains { level in
            guard let ingredient = self[level] else { return false }
            return (ingredient.abv ?? 0) > 0 || ingredient.kind == .bitters
        }
    }
}

public enum CatalogError: Error, CustomStringConvertible {
    case missingResource(String)
    case decoding(file: String, underlying: Error)

    public var description: String {
        switch self {
        case .missingResource(let name): "Missing catalog resource \(name)"
        case .decoding(let file, let underlying): "Failed to decode \(file): \(underlying)"
        }
    }
}

extension Catalog {
    /// Loads the catalog bundled with this module.
    public static func bundled() throws -> Catalog {
        try load(from: Bundle.module)
    }

    /// The bundled catalog, loaded once. Crashes only if the shipped JSON is malformed, which tests guard against.
    public static let shared: Catalog = {
        do { return try bundled() } catch { fatalError("Bundled catalog is invalid: \(error)") }
    }()

    static func load(from bundle: Bundle) throws -> Catalog {
        let decoder = JSONDecoder()
        func decode<T: Decodable>(_ type: T.Type, _ url: URL) throws -> T {
            do { return try decoder.decode(type, from: Data(contentsOf: url)) } catch {
                throw CatalogError.decoding(file: url.lastPathComponent, underlying: error)
            }
        }
        let jsonFiles = bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        guard let ingredientsURL = jsonFiles.first(where: { $0.lastPathComponent == "ingredients.json" }) else {
            throw CatalogError.missingResource("ingredients.json")
        }
        let productsURL = jsonFiles.first(where: { $0.lastPathComponent == "products.json" })
        let recipeURLs = jsonFiles.filter { $0.lastPathComponent.hasPrefix("recipes") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let ingredients = try decode([Ingredient].self, ingredientsURL)
        let products = try productsURL.map { try decode([Product].self, $0) } ?? []
        let recipes = try recipeURLs.flatMap { try decode([Recipe].self, $0) }
        return Catalog(ingredients: ingredients, products: products, recipes: recipes)
    }
}
