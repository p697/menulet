import Foundation

/// A reusable guest menu. Recipes and ingredients are captured so editing the cabinet or deleting a personal recipe
/// never silently changes an existing menu. Exported artwork is derived from this document, not stored in it.
public struct DrinkMenu: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var subtitle = ""
    public var date: Date?
    /// Who it was poured for. Menus saved before evenings were kept have none.
    public var guests: [String]?
    public var createdAt: Date
    public var modifiedAt: Date
    public var isPinned = false
    public var isArchived = false
    public var usesIngredients = false
    public var ingredients: [Ingredient] = []
    public var drinks: [Drink] = []
    /// Light or dark, for apps that only know the plain list. Follows the paper.
    public var style = Style.paper
    /// Optional so menus saved before illustrated templates still decode. Keep `style` readable by older apps.
    public var posterStyle: PosterStyle?
    /// nil: the template's own paper, or the chalkboard for a menu saved on one.
    public var paper: Paper?
    public var showsDescriptions = false
    public var showsMeasures = false
    /// Optional document extension; old menus and backups remain readable.
    public var design: MenuDesign?
    public var designOptions: MenuDesign {
        get { design ?? MenuDesign() }
        set { design = newValue }
    }

    public enum Style: String, Codable, CaseIterable, Sendable { case paper, chalkboard }

    /// The printed menu's template. Menus saved in a retired template open in the nearest one.
    public enum PosterStyle: String, Codable, CaseIterable, Sendable {
        case dusk, group, swatch, poem, cut, light, window, lily, dots, woodcut, engraving, crayon, memphis
        case tower, mobile, impasto, field, shape, ledger, night, curtain
        case signature, signatureList, handwritten, gilded, cellar, list

        /// The styles a menu can be printed in now: first the paintings, then the plain ones. 剪影 gave its place to 几何 and is
        /// only kept for the menus already printed in it.
        public static let paintings = scenes + plain
        public static let scenes: [Self] = [.dusk, .group, .swatch, .light, .window, .lily, .dots, .woodcut, .engraving, .crayon, .memphis, .impasto, .field]
        public static let plain: [Self] = [.poem, .tower, .mobile, .shape, .ledger, .night, .curtain]
        /// Made from the pictures of the drinks. Each is a sheet of its own, whatever paper the menu has.
        public static let pictures: [Self] = [.window, .lily, .dots, .woodcut, .engraving, .crayon, .memphis,
                                              .tower, .mobile, .impasto, .field, .shape, .ledger, .night, .curtain]
        public var isPicture: Bool { Self.pictures.contains(self) }
        public var isPainting: Bool { self == .cut || Self.paintings.contains(self) }

        public func adjacentPainting(forward: Bool) -> Self {
            let deck = Self.paintings
            guard let index = deck.firstIndex(of: self == .cut ? .shape : self) else { return forward ? .dusk : deck[deck.count - 1] }
            return deck[(index + (forward ? 1 : deck.count - 1)) % deck.count]
        }

        /// Every template but the plain list prints as phone-sized pages.
        public var isPaged: Bool { self != .list }

        public var name: String {
            switch self {
            case .dusk: L10n.tr("晚霞")
            case .group: L10n.tr("合影")
            case .swatch: L10n.tr("试色")
            case .poem: L10n.tr("诗笺")
            case .cut: L10n.tr("剪影")
            case .light: L10n.tr("长影")
            case .window: L10n.tr("彩窗")
            case .lily: L10n.tr("睡莲")
            case .dots: L10n.tr("点彩")
            case .woodcut: L10n.tr("木刻")
            case .engraving: L10n.tr("铜版")
            case .crayon: L10n.tr("蜡笔")
            case .memphis: L10n.tr("孟菲斯")
            case .tower: L10n.tr("叠罗汉")
            case .mobile: L10n.tr("悬")
            case .impasto: L10n.tr("一笔")
            case .field: L10n.tr("色域")
            case .shape: L10n.tr("几何")
            case .ledger: L10n.tr("长单")
            case .night: L10n.tr("夜场")
            case .curtain: L10n.tr("色幕")
            case .signature: L10n.tr("招牌")
            case .signatureList: L10n.tr("招牌·列表")
            case .handwritten: L10n.tr("手写双栏")
            case .gilded: L10n.tr("金框画廊")
            case .cellar: L10n.tr("酒窖手记")
            case .list: L10n.tr("列表")
            }
        }

        /// The paper a template is printed on until the user picks another.
        public var paper: Paper { self == .handwritten ? .kraft : .ivory }

        public init(from decoder: Decoder) throws {
            let value = try decoder.singleValueContainer().decode(String.self)
            self = Self(rawValue: value) ?? Self.retired[value] ?? .list
        }

        private static let retired: [String: Self] = [
            "notebook": .signature, "bistro": .signature, "gallery": .gilded,
            "paper": .list, "chalkboard": .list, "aperitivo": .list, "midnight": .list, "blueprint": .list,
        ]
    }

    public enum Paper: String, Codable, CaseIterable, Sendable {
        case ivory, kraft, chalkboard

        public var name: String {
            switch self {
            case .ivory: L10n.tr("米白")
            case .kraft: L10n.tr("牛皮纸")
            case .chalkboard: L10n.tr("黑板")
            }
        }

        public init(from decoder: Decoder) throws {
            self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .ivory
        }
    }

    public var selectedPosterStyle: PosterStyle {
        get { posterStyle ?? .list }
        set { posterStyle = newValue == .list ? nil : newValue }
    }

    public var selectedPaper: Paper {
        get { paper(for: selectedPosterStyle) }
        set {
            paper = newValue
            style = newValue == .chalkboard ? .chalkboard : .paper
        }
    }

    /// The paper `template` would print on for this menu.
    public func paper(for template: PosterStyle) -> Paper {
        paper ?? (style == .chalkboard ? .chalkboard : template.paper)
    }

    public struct Drink: Identifiable, Codable, Hashable, Sendable {
        public var id: UUID
        public var snapshot: RecipeSnapshot
        public init(id: UUID = UUID(), snapshot: RecipeSnapshot) { self.id = id; self.snapshot = snapshot }
    }

    public init(id: UUID = UUID(), title: String = "", now: Date = .now) {
        self.id = id; self.title = title; createdAt = now; modifiedAt = now
        posterStyle = .dusk
    }

    public var displayTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? L10n.tr("未命名酒单") : title }
    public var isDraft: Bool { drinks.isEmpty }
    public var ingredientIDs: Set<IngredientID> { Set(ingredients.map(\.id)) }

    /// Keep menu-only materials available while a custom ingredient is deleted or still syncing.
    public func catalog(merging current: Catalog) -> Catalog {
        // Menu planning gives current ingredients priority. Only missing IDs need to be added.
        if ingredients.allSatisfy({ current[$0.id] != nil }),
           drinks.allSatisfy({ drink in drink.snapshot.ingredients.allSatisfy { current[$0.id] != nil } }) {
            return current
        }
        return Catalog(ingredients: Array(current.ingredients.values) + ingredients + drinks.flatMap { $0.snapshot.ingredients },
                       products: current.products, recipes: current.recipes)
    }

    @discardableResult public mutating func add(_ recipe: Recipe, catalog: Catalog) -> Bool {
        guard !drinks.contains(where: { $0.snapshot.recipe.id == recipe.id }) else { return false }
        let ids = Set(recipe.items.flatMap { catalog.lineage(of: $0.ingredient) })
        drinks.append(Drink(snapshot: RecipeSnapshot(recipe: recipe, ingredients: ids.sorted().compactMap { catalog[$0] })))
        return true
    }

    public func duplicate(now: Date = .now) -> Self {
        var copy = self
        copy.id = UUID(); copy.createdAt = now; copy.modifiedAt = now
        let suffixLength = L10n.tr("{0} · 副本", "").count
        copy.title = L10n.tr("{0} · 副本", String(displayTitle.prefix(max(0, 120 - suffixLength))))
        copy.isPinned = false; copy.isArchived = false
        copy.guests = nil
        copy.drinks = drinks.map { Drink(snapshot: $0.snapshot) }
        if var presentation = design {
            presentation.text = Dictionary(uniqueKeysWithValues: zip(drinks, copy.drinks).compactMap { old, new in
                presentation.text[old.id.uuidString].map { (new.id.uuidString, $0) }
            })
            copy.design = presentation
        }
        return copy
    }

    public static func sorted(_ menus: [Self], archived: Bool = false) -> [Self] {
        menus.filter { $0.isArchived == archived }.sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            if $0.modifiedAt != $1.modifiedAt { return $0.modifiedAt > $1.modifiedAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    /// Limits persistent/imported data without placing a small poster-sized cap on a menu.
    public var isValid: Bool {
        title.count <= 120 && subtitle.count <= 500 && drinks.count <= 100 && ingredients.count <= 1_000
            && (guests ?? []).count <= 200 && (guests ?? []).allSatisfy { $0.count <= 60 }
            && (design?.isValid ?? true)
            && Set(drinks.map(\.id)).count == drinks.count
            && Set(drinks.map { $0.snapshot.recipe.id }).count == drinks.count
            && Set(ingredients.map(\.id)).count == ingredients.count
            && drinks.allSatisfy { drink in
                let recipe = drink.snapshot.recipe
                return !recipe.name.isEmpty && recipe.name.count <= 2_000 && recipe.items.count <= 100
                    && !recipe.items.isEmpty && recipe.items.allSatisfy { $0.amount.value.isFinite && $0.amount.value > 0 && $0.amount.value <= 1_000_000 }
                    && drink.snapshot.ingredients.count <= 1_000
                    && Set(drink.snapshot.ingredients.map(\.id)).count == drink.snapshot.ingredients.count
            }
    }
}
