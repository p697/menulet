import Foundation

/// Editable starting points. Stable IDs let devices agree on the same three documents, including their deletion.
public enum DefaultDrinkMenus: CaseIterable, Hashable, Sendable {
    case afternoon, afterDinner, zeroProof

    public var id: UUID {
        switch self {
        case .afternoon: UUID(uuidString: "DC27A301-6373-4E04-983D-38A8A0B2D101")!
        case .afterDinner: UUID(uuidString: "DC27A301-6373-4E04-983D-38A8A0B2D102")!
        case .zeroProof: UUID(uuidString: "DC27A301-6373-4E04-983D-38A8A0B2D103")!
        }
    }

    public static var ids: Set<UUID> { Set(allCases.map(\.id)) }

    public var title: String {
        switch self {
        case .afternoon: L10n.tr("海边的午后")
        case .afterDinner: L10n.tr("晚餐之后")
        case .zeroProof: L10n.tr("无酒精")
        }
    }

    public var subtitle: String {
        switch self {
        case .afternoon: "An afternoon by the sea"
        case .afterDinner: "After dinner"
        case .zeroProof: "Zero proof"
        }
    }

    public var recipeIDs: [String] {
        switch self {
        case .afternoon: ["spritz", "mojito", "tequila_sunrise", "gin_tonic", "daiquiri"]
        case .afterDinner: ["negroni", "espresso_martini", "ramos_gin_fizz", "old_fashioned"]
        case .zeroProof: ["shirley_temple", "virgin_mojito", "virgin_mojito_ginger", "half_and_half", "half_and_half_shaken", "espresso_tonic"]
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
        menu.style = .paper
        for recipe in recipes { menu.add(recipe, catalog: catalog) }
        return menu.isValid ? menu : nil
    }
}
