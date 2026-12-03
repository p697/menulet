import Catalog

// Wording and display lookups the cabinet pages share.

extension Ingredient {
    /// "买一瓶甜味美思", "买一把薄荷叶" — the measure word follows what it comes in.
    var purchasePhrase: String {
        switch vessel {
        case .can, .jar: L10n.tr("买一罐{0}", name)
        case .carton: L10n.tr("买一盒{0}", name)
        case .fruit, .egg: L10n.tr("买几个{0}", name)
        case .leaf: L10n.tr("买一把{0}", name)
        default: L10n.tr("买一瓶{0}", name)
        }
    }

    /// "40%" or "无酒精".
    var strengthText: String {
        guard let abv, abv > 0 else { return L10n.tr("无酒精") }
        return "\(Int((abv * 100).rounded()))%"
    }

    var whereToBuy: String {
        if convenienceStore { return L10n.tr("便利店") }
        return abv == nil ? L10n.tr("超市或网购") : L10n.tr("酒行或网购")
    }
}

extension Catalog {
    /// A brand people will recognise in the shop, for this ingredient or any variety of it.
    func commonBrand(for id: IngredientID) -> String? {
        let product = products.first { $0.ingredient == id } ?? products.first { lineage(of: $0.ingredient).contains(id) }
        // "金巴利" for 金巴利 says nothing new.
        return product.map(\.brand).flatMap { $0 == self[id]?.name ? nil : $0 }
    }

}
