import Catalog
import Foundation

/// Untrusted observations, never inventory mutations. The review UI requires explicit confirmation.
public struct BottleObservation: Codable, Sendable, Hashable {
    public var displayName: String?
    public var brand: String
    public var product: String
    public var category: String
    public var labelText: String
    public var needsReview: Bool

    public init(brand: String, product: String, category: String, labelText: String, needsReview: Bool, displayName: String? = nil) {
        self.displayName = displayName
        self.brand = brand; self.product = product; self.category = category; self.labelText = labelText; self.needsReview = needsReview
    }

    public func suggestedIngredient(in catalog: Catalog) -> IngredientID? {
        var lookup = BottleLookup(catalog: catalog, bottles: [self])
        return suggestedIngredient(using: &lookup)
    }

    fileprivate func suggestedIngredient(using lookup: inout BottleLookup) -> IngredientID? {
        let catalog = lookup.catalog
        let words = (category + " " + product + " " + labelText).lowercased()
        let isSyrup = words.contains("syrup") || words.contains("sirop") || words.contains("糖浆")
        // Brand aliases must never turn a nonalcoholic Monin syrup into a liqueur.
        if isSyrup && (words.contains("curacao") || words.contains("curaçao") || words.contains("蓝柑")) {
            return catalog["blue_curacao_syrup"]?.id
        }
        let exact = lookup.categories[Self.key(category)]
        let matches = lookup.labels.match([brand + " " + product, category, labelText])
        let candidates = matches.filter {
            guard let ingredient = catalog[$0.ingredient] else { return false }
            return !isSyrup || ingredient.kind == .syrup
        }
        if let exact {
            let specific = candidates.filter { catalog.lineage(of: $0.ingredient).contains(exact) }
                .sorted { catalog.lineage(of: $0.ingredient).count > catalog.lineage(of: $1.ingredient).count }
            if let best = specific.first { return best.ingredient }
            // A contradictory known product/category needs a manual choice.
            if candidates.contains(where: { $0.product != nil && $0.ingredient != exact }) { return nil }
            return exact
        }
        return candidates.first?.ingredient
    }

    fileprivate static func key(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .filter { $0.isLetter || $0.isNumber }
    }
}

/// One index per response, so custom ingredients and the current language never go stale.
/// Empty responses and syrup-only shortcuts need no vocabulary.
private struct BottleLookup {
    let catalog: Catalog
    let bottles: [BottleObservation]
    lazy var labels = LabelMatcher(catalog: catalog)
    lazy var categories: [String: IngredientID] = {
        var pending = Set(bottles.map { BottleObservation.key($0.category) })
        var result: [String: IngredientID] = [:]
        // The original search took the lowest ingredient ID for shared aliases.
        for ingredient in catalog.ingredients.values.sorted(by: { $0.id < $1.id }) {
            for name in ingredient.searchNames {
                let key = BottleObservation.key(name)
                if pending.remove(key) != nil { result[key] = ingredient.id }
            }
            if pending.isEmpty { break }
        }
        return result
    }()
}

public struct CloudRecognition: Codable, Sendable {
    public var bottles: [BottleObservation]
    public var note: String
    public var model: String?

    /// Keep the service order, including unresolved bottles the user can identify manually.
    @concurrent public func matchedBottles(in catalog: Catalog) async -> [(observation: BottleObservation, ingredient: Ingredient?)] {
        var lookup = BottleLookup(catalog: catalog, bottles: bottles)
        return bottles.map { bottle in
            let id = bottle.suggestedIngredient(using: &lookup)
            return (bottle, id.flatMap { catalog[$0] })
        }
    }
}
