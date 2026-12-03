import Catalog

/// The sections of the menu, the way a bar prints them: by base spirit, then aperitifs and liqueurs.
/// Every recipe belongs to exactly one family. Where a drink comes from (a convenience store, our own house list)
/// is a collection, not a family, so picking "伏特加" always shows every vodka drink.
public enum DrinkFamily: String, CaseIterable, Identifiable, Sendable {
    case gin, vodka, rum, whiskey, agave, brandy, aperitif, liqueur
    /// Anything the rules above don't place (sake, umeshu, baijiu, an unusual base, or none); shown last so nothing disappears.
    case other

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .gin: L10n.tr("金酒")
        case .vodka: L10n.tr("伏特加")
        case .rum: L10n.tr("朗姆")
        case .whiskey: L10n.tr("威士忌")
        case .agave: L10n.tr("龙舌兰")
        case .brandy: L10n.tr("白兰地")
        case .aperitif: L10n.tr("起泡与开胃")
        case .liqueur: L10n.tr("利口酒")
        case .other: L10n.tr("其他")
        }
    }

    var english: String {
        switch self {
        case .gin: "Gin"
        case .vodka: "Vodka"
        case .rum: "Rum"
        case .whiskey: "Whisky"
        case .agave: "Agave"
        case .brandy: "Brandy"
        case .aperitif: "Spritz & Aperitivo"
        case .liqueur: "Liqueurs"
        case .other: "More"
        }
    }

    /// Ingredient ids that put a base in this family, matched anywhere in the base's lineage. Flavoured and overproof
    /// bottles stand on their own in the catalogue, so that they never pass for the plain spirit when matching; they are
    /// still that spirit's drinks.
    /// Aperitifs are a short list on purpose: a coffee or almond liqueur is not an aperitivo, and neither is sake.
    private var lineages: Set<IngredientID> {
        switch self {
        case .gin: ["gin"]
        case .vodka: ["vodka", "citrus_vodka", "vanilla_vodka"]
        case .rum: ["rum", "overproof_rum", "spiced_rum"]
        case .whiskey: ["whiskey"]
        case .agave: ["tequila", "mezcal"]
        case .brandy: ["brandy", "cognac", "pisco"]
        case .aperitif: ["sparkling_wine", "vermouth", "sweet_vermouth", "dry_vermouth", "blanc_vermouth",
                         "campari", "aperol", "lillet_blanc", "dry_sherry", "white_port"]
        case .liqueur, .other: []
        }
    }

    /// The little bottle doodled on the section rule (illustration colours, not theme colours).
    /// Neighbouring sections differ in shape, not only in colour.
    var doodle: (vessel: VesselShape, color: String) {
        switch self {
        case .gin: (.tallBottle, "#6FA08E")
        case .vodka: (.slimBottle, "#E4ECEF")
        case .rum: (.roundBottle, "#D8B47A")
        case .whiskey: (.squareBottle, "#C7843A")
        case .agave: (.squatBottle, "#E2C66A")
        case .brandy: (.roundBottle, "#A8602E")
        case .aperitif: (.wineBottle, "#C8102E")
        case .liqueur: (.syrupBottle, "#7A1538")
        case .other: (.smallBottle, "#CFE8C9")
        }
    }

    /// What 今晚能调 narrows to: the six base spirits, and everything else (aperitifs, liqueurs, wine, baijiu…) as 其他.
    public static let spirits: [DrinkFamily] = [.gin, .vodka, .rum, .whiskey, .agave, .brandy, .other]

    /// This family among `spirits`.
    public var spirit: DrinkFamily { Self.spirits.contains(self) ? self : .other }

    public static func of(_ recipe: Recipe, in catalog: Catalog) -> DrinkFamily {
        guard let base = recipe.base else { return .other }
        let lineage = Set(catalog.lineage(of: base))
        if let family = allCases.first(where: { !$0.lineages.isDisjoint(with: lineage) }) { return family }
        return catalog[base]?.kind == .liqueur ? .liqueur : .other
    }
}
