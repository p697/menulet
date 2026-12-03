import Catalog
import Foundation

/// Small, local entry points into the complete ingredient library. Inventory means an exact cabinet entry,
/// not a substitute or an assumed kitchen staple. No user data is written into the catalog.
public struct RecipeIngredientDiscovery {
    public let catalog: Catalog
    public let owned: Set<IngredientID>
    public let recent: [Ingredient]
    public let common: [Ingredient]
    public let cabinet: [Ingredient]
    let categories: [IngredientKind]
    private let ordered: [Ingredient]
    private let brandTerms: [IngredientID: [String]]

    public init(catalog: Catalog, owned: Set<IngredientID>, recentJSON: String) {
        self.catalog = catalog
        self.owned = owned
        var frequency: [IngredientID: Int] = [:]
        for recipe in catalog.drinks where !recipe.isPersonal {
            for id in Set(recipe.items.map(\.ingredient)) { frequency[id, default: 0] += 1 }
        }
        let ordered = catalog.ingredients.values.sorted { lhs, rhs in
            let a = frequency[lhs.id, default: 0], b = frequency[rhs.id, default: 0]
            if a != b { return a > b }
            let comparison = lhs.name.compare(rhs.name, options: [.caseInsensitive, .diacriticInsensitive, .numeric], locale: L10n.locale)
            return comparison == .orderedSame ? lhs.id < rhs.id : comparison == .orderedAscending
        }
        self.ordered = ordered
        recent = Self.recentIDs(recentJSON).compactMap { catalog[$0] }
        let recentIDs = Set(recent.map(\.id))
        let staples = Set(Catalog.staples.map(\.id))
        common = Array(ordered.filter { !recentIDs.contains($0.id) && !staples.contains($0.id) && frequency[$0.id, default: 0] > 0 }.prefix(12))
        cabinet = ordered.filter { owned.contains($0.id) }
        categories = IngredientKind.allCases.sorted { $0.shelfRank < $1.shelfRank }
            .filter { kind in ordered.contains { $0.kind == kind } }
        var brands: [IngredientID: [String]] = [:]
        for product in catalog.products {
            brands[product.ingredient, default: []] += ([product.brand, product.canonicalBrand, product.brandEn] + product.keywords).map(L10n.searchKey)
        }
        brandTerms = brands
    }

    func ingredients(in kind: IngredientKind) -> [Ingredient] { ordered.filter { $0.kind == kind } }

    /// Search is always global, including when opened from a category or an empty cabinet.
    func search(_ query: String) -> [Ingredient] {
        let needle = L10n.searchKey(query)
        guard !needle.isEmpty else { return [] }
        let names = PickerSearch.search(query, in: catalog).items
        let matched = Set(names.map(\.id))
        return names + ordered.filter {
            !matched.contains($0.id) && brandTerms[$0.id, default: []].contains { $0.contains(needle) }
        }
    }

    public static func recording(_ id: IngredientID, in json: String) -> String {
        let ids = Array(([id] + recentIDs(json).filter { $0 != id }).prefix(12))
        guard let data = try? JSONEncoder().encode(ids), let value = String(data: data, encoding: .utf8) else { return json }
        return value
    }

    private static func recentIDs(_ json: String) -> [IngredientID] {
        guard let data = json.data(using: .utf8), let ids = try? JSONDecoder().decode([IngredientID].self, from: data) else { return [] }
        var seen = Set<IngredientID>()
        return Array(ids.filter { seen.insert($0).inserted }.prefix(12))
    }
}
