import Catalog

// Wording and display lookups the ingredient's page uses.

extension Ingredient {
    func strengthText(in catalog: Catalog) -> String {
        guard let fraction = catalog.alcoholFraction(of: id) else { return L10n.tr("酒精度待确认") }
        if fraction == 0 { return L10n.tr("无酒精") }
        return fraction < 0.01 ? "<1%" : "\(Int((fraction * 100).rounded()))%"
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

extension IngredientKind {
    /// Short family name for a fact column, e.g. "利口酒". Vermouth, sparkling and still wine are all wines.
    var shortName: String {
        switch self {
        case .spirit: L10n.tr("基酒")
        case .liqueur: L10n.tr("利口酒")
        case .wine: L10n.tr("葡萄酒类")
        case .bitters: L10n.tr("苦精")
        case .soda: L10n.tr("汽水")
        case .juice: L10n.tr("果汁")
        case .tea: L10n.tr("茶饮")
        case .syrup: L10n.tr("糖浆")
        case .dairy: L10n.tr("奶与蛋")
        case .fruit: L10n.tr("水果")
        case .herb: L10n.tr("香草")
        case .pantry: L10n.tr("厨房常备")
        }
    }

    /// Like things stand together within a shelf: sodas next to sodas, juices next to juices.
    var shelfRank: Int { Self.shelfOrder.firstIndex(of: self) ?? Self.shelfOrder.count }

    private static let shelfOrder: [IngredientKind] = [.spirit, .liqueur, .wine, .bitters, .soda, .juice, .tea, .syrup,
                                                       .dairy, .fruit, .herb, .pantry]
}

/// The four shelves of the home bar, in the order a bartender would lay them out.
enum ShelfTier: Int, CaseIterable, Sendable {
    case spirits, liqueursAndWine, mixers, fridgeAndPantry

    var name: String {
        switch self {
        case .spirits: L10n.tr("基酒")
        case .liqueursAndWine: L10n.tr("利口酒、葡萄酒与苦精")
        case .mixers: L10n.tr("汽水、果汁与糖浆")
        case .fridgeAndPantry: L10n.tr("冰箱与橱柜")
        }
    }

    var english: String {
        switch self {
        case .spirits: "Spirits"
        case .liqueursAndWine: "Liqueurs, wine & bitters"
        case .mixers: "Mixers"
        case .fridgeAndPantry: "Fridge & pantry"
        }
    }
}
