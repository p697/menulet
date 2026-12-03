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
        let words = (category + " " + product + " " + labelText).lowercased()
        let isSyrup = words.contains("syrup") || words.contains("sirop") || words.contains("糖浆")
        // Brand aliases must never turn a nonalcoholic Monin syrup into a liqueur.
        if isSyrup && (words.contains("curacao") || words.contains("curaçao") || words.contains("蓝柑")) {
            return catalog["blue_curacao_syrup"]?.id
        }
        let categoryKey = Self.key(category)
        let exact = catalog.ingredients.values.sorted(by: { $0.id < $1.id }).first(where: {
            $0.searchNames.contains { Self.key($0) == categoryKey }
        })
        let matches = LabelMatcher(catalog: catalog).match([brand + " " + product, category, labelText])
        let candidates = matches.filter {
            guard let ingredient = catalog[$0.ingredient] else { return false }
            return !isSyrup || ingredient.kind == .syrup
        }
        if let exact {
            let specific = candidates.filter { catalog.lineage(of: $0.ingredient).contains(exact.id) }
                .sorted { catalog.lineage(of: $0.ingredient).count > catalog.lineage(of: $1.ingredient).count }
            if let best = specific.first { return best.ingredient }
            // A contradictory known product/category needs a manual choice.
            if candidates.contains(where: { $0.product != nil && $0.ingredient != exact.id }) { return nil }
            return exact.id
        }
        return candidates.first?.ingredient
    }

    private static func key(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .filter { $0.isLetter || $0.isNumber }
    }
}

public struct CloudRecognition: Codable, Sendable {
    public var bottles: [BottleObservation]
    public var note: String
    public var model: String?
}
