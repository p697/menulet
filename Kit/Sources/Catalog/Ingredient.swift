import Foundation

/// Stable identifier of an ingredient, e.g. `gin`, `london_dry_gin`, `lime_juice`.
public struct IngredientID: Hashable, Codable, Sendable, Comparable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }
    public init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { rawValue }

    /// Ids of ingredients the user created themselves start with this prefix.
    public static let customPrefix = "custom_"
    public var isCustom: Bool { rawValue.hasPrefix(Self.customPrefix) }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// What shelf an ingredient lives on. Drives grouping in the cabinet and bottle illustration defaults.
public enum IngredientKind: String, Codable, Sendable, CaseIterable {
    /// It stands on the shelf; the rest is in the kitchen.
    public var isBottle: Bool { [.spirit, .liqueur, .wine, .bitters].contains(self) }

    case spirit        // 基酒
    case liqueur       // 利口酒
    case wine          // 葡萄酒、加强/加香葡萄酒、起泡酒、清酒、梅酒
    case bitters       // 苦精
    case soda          // 碳酸饮料、苏打水、汤力水
    case juice         // 果汁
    case syrup         // 糖浆
    case dairy         // 奶、奶油、蛋
    case fruit         // 新鲜水果
    case herb          // 香草
    case pantry        // 糖、盐、咖啡、香料等
    case tea           // 茶饮
}

/// How a bottle or package should be drawn on the shelf.
public enum VesselShape: String, Codable, Sendable, CaseIterable {
    case tallBottle      // 金酒、伏特加
    case squareBottle    // 威士忌（方瓶）
    case roundBottle     // 朗姆、白兰地
    case squatBottle     // 利口酒
    case slimBottle      // 苦味酒、味美思
    case wineBottle      // 葡萄酒、起泡酒
    case dasher          // 苦精
    case can             // 易拉罐
    case smallBottle     // 小瓶饮料、汤力水
    case carton          // 纸盒（果汁、奶）
    case syrupBottle     // 糖浆
    case fruit           // 水果
    case leaf            // 香草
    case jar             // 罐装（糖、盐、咖啡）
    case egg             // 鸡蛋
}

public struct Ingredient: Codable, Sendable, Identifiable, Hashable {
    public let id: IngredientID
    /// Chinese display name, e.g. "伦敦干金酒".
    private let _name: String
    public var name: String { id.isCustom ? _name : L10n.tr(_name) }
    public let nameEn: String
    public let kind: IngredientKind
    /// More general ingredient this one specialises, e.g. `london_dry_gin` → `gin`.
    public let parent: IngredientID?
    /// Alcohol by volume as a fraction (0.4 = 40%). Resolve missing or
    /// inherited measurements with Catalog.alcoholFraction(of:).
    public let abv: Double?
    /// Ingredients that can stand in for this one, with a short note shown to the user.
    public let substitutes: [Substitute]
    /// Things owning this gives you outright, one way: a lemon gives you lemon juice, but bottled
    /// lemon juice does not give you a lemon to muddle.
    public let provides: [IngredientID]
    /// Extra search terms (Chinese/English/brand-agnostic nicknames).
    public let aliases: [String]
    /// Whether it can be bought in a typical Chinese convenience store.
    public let convenienceStore: Bool
    /// One-line description shown in the cabinet.
    private let _note: String?
    public var note: String? { id.isCustom ? _note : _note.map { L10n.content($0) } }
    public let vessel: VesselShape
    /// Label/liquid colour used by illustrations, as `#RRGGBB`.
    public let color: String
    /// Conservative planning yield per whole fruit; actual fruit and juicers vary.
    public let yieldML: Double?

    public init(
        id: IngredientID, name: String, nameEn: String, kind: IngredientKind, parent: IngredientID? = nil,
        abv: Double? = nil, substitutes: [Substitute] = [], provides: [IngredientID] = [], aliases: [String] = [], convenienceStore: Bool = false,
        note: String? = nil, vessel: VesselShape, color: String, yieldML: Double? = nil
    ) {
        self.id = id
        self._name = name
        self.nameEn = nameEn
        self.kind = kind
        self.parent = parent
        self.abv = abv
        self.substitutes = substitutes
        self.provides = provides
        self.aliases = aliases
        self.convenienceStore = convenienceStore
        self._note = note
        self.vessel = vessel
        self.color = color
        self.yieldML = yieldML
    }

    public var canonicalName: String { _name }

    /// Every name it is looked up by: the app's language, the source, English and the aliases.
    public var searchNames: [String] { [name, canonicalName, nameEn] + aliases }

    enum CodingKeys: String, CodingKey {
        case id
        case _name = "name"
        case nameEn
        case kind
        case parent
        case abv
        case substitutes
        case provides
        case aliases
        case convenienceStore
        case _note = "note"
        case vessel
        case color, yieldML
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(IngredientID.self, forKey: .id)
        _name = try c.decode(String.self, forKey: ._name)
        nameEn = try c.decode(String.self, forKey: .nameEn)
        kind = try c.decode(IngredientKind.self, forKey: .kind)
        parent = try c.decodeIfPresent(IngredientID.self, forKey: .parent)
        abv = try c.decodeIfPresent(Double.self, forKey: .abv)
        substitutes = try c.decodeIfPresent([Substitute].self, forKey: .substitutes) ?? []
        provides = try c.decodeIfPresent([IngredientID].self, forKey: .provides) ?? []
        aliases = try c.decodeIfPresent([String].self, forKey: .aliases) ?? []
        convenienceStore = try c.decodeIfPresent(Bool.self, forKey: .convenienceStore) ?? false
        _note = try c.decodeIfPresent(String.self, forKey: ._note)
        vessel = try c.decode(VesselShape.self, forKey: .vessel)
        color = try c.decode(String.self, forKey: .color)
        yieldML = try c.decodeIfPresent(Double.self, forKey: .yieldML)
    }
}

/// A stand-in for an ingredient. `note` explains the trade-off, e.g. "风味更甜，糖浆减半".
public struct Substitute: Codable, Sendable, Hashable {
    public let id: IngredientID
    public let note: String?

    public init(id: IngredientID, note: String? = nil) {
        self.id = id
        self.note = note
    }
}

/// A recognisable commercial product (brand + bottle) mapped to an ingredient, used by label scanning.
public struct Product: Codable, Sendable, Identifiable, Hashable {
    enum CodingKeys: String, CodingKey {
        case id, ingredient, brandEn, keywords, abv
        case _brand = "brand"
    }
    public let id: String
    public let ingredient: IngredientID
    /// Chinese brand name as sold in China, e.g. "孟买蓝宝石".
    private let _brand: String
    public var brand: String { L10n.tr(_brand) }
    public var canonicalBrand: String { _brand }
    public let brandEn: String
    /// Lowercased tokens that, when read on a label, identify this product.
    public let keywords: [String]
    public let abv: Double?

    public init(id: String, ingredient: IngredientID, brand: String, brandEn: String, keywords: [String], abv: Double? = nil) {
        self.id = id
        self.ingredient = ingredient
        self._brand = brand
        self.brandEn = brandEn
        self.keywords = keywords
        self.abv = abv
    }
}
