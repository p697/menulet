import Foundation

/// Editable starting points. Stable IDs let devices agree on the same three documents, including their deletion.
public enum DefaultDrinkMenus: CaseIterable, Hashable, Sendable {
    case easy, cola, classics

    public var id: UUID {
        switch self {
        case .easy: UUID(uuidString: "DC27A301-6373-4E04-983D-38A8A0B2D101")!
        case .cola: UUID(uuidString: "DC27A301-6373-4E04-983D-38A8A0B2D102")!
        case .classics: UUID(uuidString: "DC27A301-6373-4E04-983D-38A8A0B2D103")!
        }
    }

    public static var ids: Set<UUID> { Set(allCases.map(\.id)) }

    public var title: String {
        switch self {
        case .easy: L10n.tr("不用摇壶，也能开吧")
        case .cola: L10n.tr("可乐开派对")
        case .classics: L10n.tr("酒吧经典五杯")
        }
    }

    public var subtitle: String {
        switch self {
        case .easy: L10n.tr("加冰、倒入、轻轻一搅，五杯轻松上手。")
        case .cola: L10n.tr("一瓶可乐，五种相聚的味道。")
        case .classics: L10n.tr("从清爽酸甜到醇厚微苦，把经典带回家。")
        }
    }

    public var recipeIDs: [String] {
        switch self {
        case .easy: ["gin_tonic", "whisky_highball", "screwdriver", "cuba_libre", "garibaldi"]
        case .cola: ["cuba_libre", "whisky_cola", "kalimotxo", "batanga", "roy_rogers"]
        case .classics: ["margarita", "negroni", "daiquiri", "whiskey_sour", "espresso_martini"]
        }
    }

    /// Every initial copy predates user edits, even when a second device starts much later. The offsets preserve
    /// the curated order without pinning samples above the user's own menus.
    public var initialRevision: Date {
        Date(timeIntervalSince1970: Double(3 - (Self.allCases.firstIndex(of: self) ?? 0)))
    }

    public static func isUnedited(_ menu: DrinkMenu) -> Bool {
        allCases.contains { $0.id == menu.id && $0.initialRevision == menu.modifiedAt }
    }

    public func make(catalog: Catalog, now: Date = .now) -> DrinkMenu? {
        let recipes = recipeIDs.compactMap(catalog.recipe)
        guard recipes.count == recipeIDs.count else { return nil }
        var menu = DrinkMenu(id: id, title: title, now: now)
        menu.subtitle = subtitle
        menu.modifiedAt = initialRevision
        menu.style = self == .cola ? .chalkboard : .paper
        for recipe in recipes { menu.add(recipe, catalog: catalog) }
        return menu.isValid ? menu : nil
    }
}
