import Foundation

public enum Glassware: String, Codable, Sendable, CaseIterable {
    case coupe, martini, nickAndNora, rocks, highball, collins, copperMug, wine, flute
    case hurricane, tiki, shot, margarita, snifter, irishCoffee, julep, teacup

    public var name: String {
        switch self {
        case .coupe: L10n.tr("碟形杯")
        case .martini: L10n.tr("马天尼杯")
        case .nickAndNora: L10n.tr("尼克诺拉杯")
        case .rocks: L10n.tr("古典杯")
        case .highball: L10n.tr("海波杯")
        case .collins: L10n.tr("柯林杯")
        case .copperMug: L10n.tr("铜杯")
        case .wine: L10n.tr("葡萄酒杯")
        case .flute: L10n.tr("香槟杯")
        case .hurricane: L10n.tr("飓风杯")
        case .tiki: L10n.tr("提基杯")
        case .shot: L10n.tr("子弹杯")
        case .margarita: L10n.tr("玛格丽特杯")
        case .snifter: L10n.tr("白兰地杯")
        case .irishCoffee: L10n.tr("爱尔兰咖啡杯")
        case .julep: L10n.tr("朱利普杯")
        case .teacup: L10n.tr("茶杯")
        }
    }
}

public enum Method: String, Codable, Sendable, CaseIterable {
    case shake, stir, build, blend, layer, muddle, whipShake

    public var name: String {
        switch self {
        case .shake: L10n.tr("摇和")
        case .stir: L10n.tr("搅拌")
        case .build: L10n.tr("直调")
        case .blend: L10n.tr("搅打")
        case .layer: L10n.tr("分层")
        case .muddle: L10n.tr("捣压")
        case .whipShake: L10n.tr("无冰摇")
        }
    }
}

public enum Ice: String, Codable, Sendable, CaseIterable {
    /// Served up: chilled with ice, then strained into an empty glass.
    case none
    case cubes
    case bigCube
    case sphere
    case crushed
    /// Served warm; no ice at any point.
    case hot

    public var isSinglePiece: Bool { self == .bigCube || self == .sphere }

    public var name: String {
        switch self {
        case .none: L10n.tr("不加冰")
        case .hot: L10n.tr("热饮")
        case .cubes: L10n.tr("冰块")
        case .bigCube: L10n.tr("大冰块")
        case .sphere: L10n.tr("大球冰")
        case .crushed: L10n.tr("碎冰")
        }
    }
}

public enum Garnish: String, Codable, Sendable, CaseIterable {
    case lemonWheel, lemonWedge, lemonTwist, limeWheel, limeWedge, limeTwist, orangeWheel, orangeTwist, orangeSlice, candiedGinger
    case grapefruitSlice, cherry, olive, mint, cucumber, pineapple, strawberry, berries, coffeeBeans, nutmeg
    case saltRim, sugarRim, umbrella, rosemary, cinnamon, appleSlice, celery, flower, lychee, jasmine
    case basil, coriander, grapefruitTwist, chili, onion, passionFruit, grapes
}

extension Garnish {
    /// These have a free perch. A salt crust, a floating bean or a skewer doesn't.
    public var canPlaceByHand: Bool {
        switch self {
        case .limeWheel, .lemonWheel, .orangeWheel, .orangeSlice, .grapefruitSlice, .cherry, .mint, .pineapple: true
        default: false
        }
    }

    /// Both the interactive glass and printed card use the same free side.
    public func rimSide(preferred: Int, hasLeft: Bool, hasRight: Bool) -> Int {
        guard canPlaceByHand else { return 0 }
        if hasLeft != hasRight { return hasLeft ? 1 : -1 }
        if preferred != 0 { return preferred < 0 ? -1 : 1 }
        return self == .mint || self == .cherry || self == .orangeSlice || self == .grapefruitSlice ? -1 : 1
    }

    /// What to have ready, in the words a bartender would use.
    public var name: String {
        switch self {
        case .lemonWheel: L10n.tr("柠檬片")
        case .lemonWedge: L10n.tr("柠檬角")
        case .lemonTwist: L10n.tr("柠檬皮")
        case .limeWheel: L10n.tr("青柠片")
        case .limeWedge: L10n.tr("青柠角")
        case .limeTwist: L10n.tr("青柠皮")
        case .orangeWheel: L10n.tr("橙片")
        case .orangeTwist: L10n.tr("橙皮")
        case .orangeSlice: L10n.tr("橙子片")
        case .grapefruitSlice: L10n.tr("西柚片")
        case .cherry: L10n.tr("樱桃")
        case .olive: L10n.tr("橄榄")
        case .mint: L10n.tr("薄荷枝")
        case .cucumber: L10n.tr("黄瓜片")
        case .pineapple: L10n.tr("菠萝角")
        case .strawberry: L10n.tr("草莓")
        case .berries: L10n.tr("莓果")
        case .coffeeBeans: L10n.tr("咖啡豆")
        case .nutmeg: L10n.tr("肉豆蔻粉")
        case .saltRim: L10n.tr("盐边")
        case .sugarRim: L10n.tr("糖边")
        case .umbrella: L10n.tr("小纸伞")
        case .rosemary: L10n.tr("迷迭香")
        case .cinnamon: L10n.tr("肉桂棒")
        case .appleSlice: L10n.tr("苹果片")
        case .candiedGinger: L10n.tr("糖渍姜")
        case .celery: L10n.tr("西芹")
        case .flower: L10n.tr("食用花")
        case .lychee: L10n.tr("荔枝")
        case .jasmine: L10n.tr("茉莉花")
        case .basil: L10n.tr("罗勒")
        case .coriander: L10n.tr("香菜")
        case .grapefruitTwist: L10n.tr("西柚皮")
        case .chili: L10n.tr("红辣椒")
        case .onion: L10n.tr("鸡尾酒洋葱")
        case .passionFruit: L10n.tr("百香果")
        case .grapes: L10n.tr("葡萄")
        }
    }
}

public enum Flavor: String, Codable, Sendable, CaseIterable {
    case refreshing, sour, sweet, bitter, citrus, fruity, tropical, herbal, floral
    case creamy, coffee, chocolate, nutty, smoky, spicy, fizzy, tea, strong, light

    public var name: String {
        switch self {
        case .refreshing: L10n.tr("清爽")
        case .sour: L10n.tr("酸")
        case .sweet: L10n.tr("甜")
        case .bitter: L10n.tr("微苦")
        case .citrus: L10n.tr("柑橘")
        case .fruity: L10n.tr("果香")
        case .tropical: L10n.tr("热带")
        case .herbal: L10n.tr("草本")
        case .floral: L10n.tr("花香")
        case .creamy: L10n.tr("奶香")
        case .coffee: L10n.tr("咖啡")
        case .chocolate: L10n.tr("巧克力")
        case .nutty: L10n.tr("坚果")
        case .smoky: L10n.tr("烟熏")
        case .spicy: L10n.tr("辛香")
        case .fizzy: L10n.tr("气泡")
        case .tea: L10n.tr("茶感")
        case .strong: L10n.tr("浓烈")
        case .light: L10n.tr("低度")
        }
    }
}

public enum Occasion: String, Codable, Sendable, CaseIterable {
    case solo, date, party, afterDinner, aperitif, summer, winter, brunch

    public var name: String {
        switch self {
        case .solo: L10n.tr("一个人")
        case .date: L10n.tr("约会")
        case .party: L10n.tr("聚会")
        case .afterDinner: L10n.tr("餐后")
        case .aperitif: L10n.tr("餐前")
        case .summer: L10n.tr("夏天")
        case .winter: L10n.tr("冬天")
        case .brunch: L10n.tr("早午餐")
        }
    }
}

public enum RecipeSource: String, Codable, Sendable {
    /// Official IBA cocktail spec.
    case iba
    /// Widely known classic/modern classic outside the IBA list.
    case classic
    /// Created for 小酒单, typically convenience-store friendly.
    case original
}

public enum AmountUnit: String, Codable, Sendable {
    case ml, drop, scoop, cm, dash, barspoon, tsp, piece, slice, wedge, leaf, sprig, pinch, cube
    /// Top up with the stated millilitres (approximate).
    case topUp
}

public struct Amount: Codable, Sendable, Hashable {
    public let value: Double
    public let unit: AmountUnit

    public init(_ value: Double, _ unit: AmountUnit) {
        self.value = value
        self.unit = unit
    }

    /// Liquid volume in millilitres if this amount is a liquid measure.
    public var millilitres: Double? {
        switch unit {
        case .ml, .topUp: value
        case .drop: value * 0.05
        case .dash: value * 0.8
        case .barspoon, .tsp: value * 5
        case .piece, .slice, .wedge, .leaf, .sprig, .pinch, .cube, .scoop, .cm: nil
        }
    }
}

public struct RecipeItem: Codable, Sendable, Hashable {
    public let ingredient: IngredientID
    public let amount: Amount
    /// Optional items (e.g. a garnish fruit) never block making the drink.
    public let optional: Bool
    public let note: String?

    public init(_ ingredient: IngredientID, _ amount: Amount, optional: Bool = false, note: String? = nil) {
        self.ingredient = ingredient
        self.amount = amount
        self.optional = optional
        self.note = note
    }

    enum CodingKeys: String, CodingKey { case ingredient, amount, optional, note }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ingredient = try c.decode(IngredientID.self, forKey: .ingredient)
        amount = try c.decode(Amount.self, forKey: .amount)
        optional = try c.decodeIfPresent(Bool.self, forKey: .optional) ?? false
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }

    /// The note as the reader sees it: a catalog recipe's (`localized`) in the app's language and units, one the user
    /// wrote as written.
    public func displayNote(localized: Bool) -> String? { note.map { localized ? L10n.content($0) : $0 } }
}

/// How the drink looks in its glass; consumed by the illustration renderer.
public struct DrinkLook: Codable, Sendable, Hashable {
    /// Liquid colours from bottom to top as `#RRGGBB`. One colour = uniform; several = gradient or layers.
    public let colors: [String]
    /// True when `colors` are distinct layers (B-52, Tequila Sunrise style) rather than a soft gradient.
    public let layered: Bool
    /// 0 = clear, 1 = fully opaque (creamy drinks).
    public let opacity: Double
    public let foam: Bool
    public let bubbles: Bool
    /// Raised, stable foam above the rim, in illustration design units. Zero keeps a shallow cap.
    public let foamRise: Double
    /// A serving accessory, separate from edible garnishes.
    public let straw: Bool
    /// Fraction of the glass bowl filled (0–1).
    public let fill: Double
    /// Only fruit placed by hand overrides the default drawing. Left is −1 in all locales.
    public let garnishSides: [String: Int]?
    /// Pressed leaves and crushed sugar remain visible after a later stir or shake.
    public let muddled: Bool?

    public init(colors: [String], layered: Bool = false, opacity: Double = 0.85, foam: Bool = false, bubbles: Bool = false, fill: Double = 0.8, foamRise: Double = 0, straw: Bool = false, garnishSides: [String: Int]? = nil, muddled: Bool? = nil) {
        self.colors = colors
        self.layered = layered
        self.opacity = opacity
        self.foam = foam
        self.bubbles = bubbles
        self.fill = fill
        self.foamRise = foamRise
        self.straw = straw
        self.garnishSides = Self.validSides(garnishSides)
        self.muddled = muddled
    }

    private static func validSides(_ sides: [String: Int]?) -> [String: Int]? {
        guard let sides, (1...3).contains(sides.count),
              sides.allSatisfy({ ($0.value == -1 || $0.value == 1) && Garnish(rawValue: $0.key)?.canPlaceByHand == true })
        else { return nil }
        return sides
    }

    enum CodingKeys: String, CodingKey { case colors, layered, opacity, foam, bubbles, fill, foamRise, straw, garnishSides, muddled }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        colors = try c.decode([String].self, forKey: .colors)
        layered = try c.decodeIfPresent(Bool.self, forKey: .layered) ?? false
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 0.85
        foam = try c.decodeIfPresent(Bool.self, forKey: .foam) ?? false
        bubbles = try c.decodeIfPresent(Bool.self, forKey: .bubbles) ?? false
        foamRise = try c.decodeIfPresent(Double.self, forKey: .foamRise) ?? 0
        straw = try c.decodeIfPresent(Bool.self, forKey: .straw) ?? false
        muddled = try c.decodeIfPresent(Bool.self, forKey: .muddled)
        garnishSides = Self.validSides(try c.decodeIfPresent([String: Int].self, forKey: .garnishSides))
        fill = try c.decodeIfPresent(Double.self, forKey: .fill) ?? 0.8
    }
}

public struct Recipe: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    private var _name: String
    public var name: String {
        get { isPersonal ? _name : L10n.tr(_name) }
        set { _name = newValue }
    }
    public var nameEn: String
    /// One sentence that sells the drink, written like a bar menu line.
    private var _tagline: String
    public var tagline: String {
        get { isPersonal ? _tagline : L10n.content(_tagline) }
        set { _tagline = newValue }
    }
    /// Two or three sentences of background or character.
    private var _story: String?
    public var story: String? {
        get { isPersonal ? _story : _story.map { L10n.tr($0) } }
        set { _story = newValue }
    }
    /// Main spirit category used for browsing, e.g. `gin`.
    public var base: IngredientID?
    /// Ingredients in the order they go into the glass/shaker.
    public var items: [RecipeItem]
    public var method: Method
    /// The action at the counter and the number of liquid additions before it.
    /// A built drink can still be stirred before its final float or top-up.
    public struct CoastMix: Codable, Sendable, Hashable {
        public let technique: Method
        public let mixedCount: Int

        public init?(technique: Method, mixedCount: Int) {
            guard technique == .stir || technique == .shake, mixedCount > 0 else { return nil }
            self.technique = technique
            self.mixedCount = mixedCount
        }
    }

    /// Present only on a saved personal interpretation. Older recipes need
    /// no migration. The recipe's method still determines dilution.
    public var coastMix: CoastMix?
    public var glass: Glassware
    public var ice: Ice
    public var garnish: [Garnish]
    private var _steps: [String]
    public var steps: [String] {
        get { isPersonal ? _steps : _steps.map { L10n.content($0) } }
        set { _steps = newValue }
    }
    private var _tips: [String]
    public var tips: [String] {
        get { isPersonal ? _tips : _tips.map { L10n.content($0) } }
        set { _tips = newValue }
    }
    public var flavors: [Flavor]
    public var occasions: [Occasion]
    /// 1 = anyone can do it, 3 = needs technique.
    public var difficulty: Int
    public var look: DrinkLook
    public var source: RecipeSource
    /// Stable drink identity shared by its recipe versions.
    public var cocktailID: String
    private var _versionName: String
    /// Optional metadata lives inside existing recipe JSON, not the SwiftData/CloudKit schema.
    private var versionLabelKey: String?
    private var versionWasAdjusted: Bool?
    public var generatedVersionLabel: RecipeVersionLabel? { versionLabelKey.flatMap(RecipeVersionLabel.init(rawValue:)) }
    var canonicalVersionName: String { _versionName }
    public var versionName: String {
        get {
            let base = generatedVersionLabel?.text ?? (isPersonal ? _versionName : BuiltinVersionLabel.text(_versionName))
            return base + (versionWasAdjusted == true ? L10n.tr(" · 本次调整") : "")
        }
        set { _versionName = newValue; versionLabelKey = nil; versionWasAdjusted = nil }
    }
    public mutating func useVersionLabel(_ label: RecipeVersionLabel) {
        _versionName = label.text // A readable fallback for old clients and exports.
        versionLabelKey = label.rawValue
        versionWasAdjusted = nil
    }
    public mutating func markVersionAdjusted() {
        if !isPersonal, let source = BuiltinVersionLabel.unadjustedSource(_versionName) { _versionName = source }
        versionWasAdjusted = true
    }
    public var aliases: [String]
    /// Kept in the JSON only when true, so every other recipe encodes exactly as before.
    private var nonAlcoholic: Bool?
    /// No alcohol at all: no spirits, no bitters, no alcohol-based extracts (the catalog checks bundled ones).
    /// Such drinks stay off the main menu and out of the makeable count by default; search and detail still find them.
    public var isNonAlcoholic: Bool {
        get { nonAlcoholic == true }
        set { nonAlcoholic = newValue ? true : nil }
    }
    public var sourceURL: String?
    /// The specific recipe a personal version came from; older versions can fall back to their cocktail group.
    public var sourceRecipeID: String?
    private var _sourceNote: String?
    public var sourceNote: String? {
        get { isPersonal ? _sourceNote : _sourceNote.map { L10n.tr($0) } }
        set { _sourceNote = newValue }
    }
    public var canonicalName: String { _name }
    public var canonicalSteps: [String] { _steps }
    public var isPersonal: Bool { id.hasPrefix("personal_") }
    /// Changing a dose, name or glass keeps the same cue. Editing the
    /// instructions or the sequence of ingredients invalidates it.
    public func retainedMix(for edited: Recipe) -> CoastMix? {
        guard isPersonal, let coastMix, method == edited.method, canonicalSteps == edited.canonicalSteps,
              items.elementsEqual(edited.items, by: {
                  $0.ingredient == $1.ingredient && $0.amount.unit == $1.amount.unit && $0.optional == $1.optional
              }) else { return nil }
        return coastMix
    }

    /// The ice the drink is made with, nil when none: shaken and stirred drinks chill over cubes even when served up.
    public var workingIce: Ice? {
        let ice = ice == .none && (method == .shake || method == .stir) ? Ice.cubes : ice
        return ice == .none || ice == .hot ? nil : ice
    }

    public init(
        id: String, name: String, nameEn: String, tagline: String, story: String? = nil, base: IngredientID?,
        items: [RecipeItem], method: Method, glass: Glassware, ice: Ice, garnish: [Garnish], steps: [String],
        tips: [String] = [], flavors: [Flavor], occasions: [Occasion] = [], difficulty: Int = 1, look: DrinkLook,
        source: RecipeSource, cocktailID: String? = nil, versionName: String = "经典版", aliases: [String] = [], nonAlcoholic: Bool = false,
        sourceURL: String? = nil, sourceNote: String? = nil, sourceRecipeID: String? = nil
    ) {
        self.id = id
        self._name = name
        self.nameEn = nameEn
        self._tagline = tagline
        self._story = story
        self.base = base
        self.items = items
        self.method = method
        self.glass = glass
        self.ice = ice
        self.garnish = garnish
        self._steps = steps
        self._tips = tips
        self.flavors = flavors
        self.occasions = occasions
        self.difficulty = difficulty
        self.look = look
        self.source = source
        self.cocktailID = cocktailID ?? id
        self._versionName = versionName
        self.versionLabelKey = nil
        self.versionWasAdjusted = nil
        self.aliases = aliases
        self.nonAlcoholic = nonAlcoholic ? true : nil
        self.sourceURL = sourceURL
        self.sourceRecipeID = sourceRecipeID
        self._sourceNote = sourceNote
    }

    enum CodingKeys: String, CodingKey {
        case cocktailID
        case _versionName = "versionName"
        case versionLabelKey, versionWasAdjusted
        case aliases
        case nonAlcoholic
        case sourceURL
        case sourceRecipeID
        case _sourceNote = "sourceNote"
        case id
        case _name = "name"
        case nameEn
        case _tagline = "tagline"
        case _story = "story"
        case base
        case items
        case method
        case coastMix
        case glass
        case ice
        case garnish
        case _steps = "steps"
        case _tips = "tips"
        case flavors
        case occasions
        case difficulty
        case look
        case source
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        _name = try c.decode(String.self, forKey: ._name)
        nameEn = try c.decode(String.self, forKey: .nameEn)
        _tagline = try c.decode(String.self, forKey: ._tagline)
        _story = try c.decodeIfPresent(String.self, forKey: ._story)
        base = try c.decodeIfPresent(IngredientID.self, forKey: .base)
        items = try c.decode([RecipeItem].self, forKey: .items)
        method = try c.decode(Method.self, forKey: .method)
        if id.hasPrefix("personal_"), let mix = try? c.decode(CoastMix.self, forKey: .coastMix),
           mix.mixedCount <= items.count {
            coastMix = CoastMix(technique: mix.technique, mixedCount: mix.mixedCount)
        }
        glass = try c.decode(Glassware.self, forKey: .glass)
        ice = try c.decode(Ice.self, forKey: .ice)
        garnish = try c.decodeIfPresent([Garnish].self, forKey: .garnish) ?? []
        _steps = try c.decode([String].self, forKey: ._steps)
        _tips = try c.decodeIfPresent([String].self, forKey: ._tips) ?? []
        flavors = try c.decode([Flavor].self, forKey: .flavors)
        occasions = try c.decodeIfPresent([Occasion].self, forKey: .occasions) ?? []
        difficulty = try c.decodeIfPresent(Int.self, forKey: .difficulty) ?? 1
        look = try c.decode(DrinkLook.self, forKey: .look)
        source = try c.decode(RecipeSource.self, forKey: .source)
        cocktailID = try c.decodeIfPresent(String.self, forKey: .cocktailID) ?? id
        _versionName = try c.decodeIfPresent(String.self, forKey: ._versionName) ?? "经典版"
        versionLabelKey = try c.decodeIfPresent(String.self, forKey: .versionLabelKey)
        versionWasAdjusted = try c.decodeIfPresent(Bool.self, forKey: .versionWasAdjusted)
        aliases = try c.decodeIfPresent([String].self, forKey: .aliases) ?? []
        nonAlcoholic = try c.decodeIfPresent(Bool.self, forKey: .nonAlcoholic) == true ? true : nil
        sourceURL = try c.decodeIfPresent(String.self, forKey: .sourceURL)
        sourceRecipeID = try c.decodeIfPresent(String.self, forKey: .sourceRecipeID)
        _sourceNote = try c.decodeIfPresent(String.self, forKey: ._sourceNote)
    }
}

/// Immutable copy of what was actually made. Amounts are per glass; servings is retained separately.
public struct RecipeSnapshot: Codable, Hashable, Sendable {
    public var recipe: Recipe
    public var servings: Int
    public var brands: [String: String]
    public var ingredients: [Ingredient]
    /// Frozen when this drink is started. Nil on old logs, whose comparison must explicitly use today's catalog.
    public var baseline: RecipeBaseline?

    public init(recipe: Recipe, servings: Int = 1, brands: [String: String] = [:], ingredients: [Ingredient] = [], baseline: RecipeBaseline? = nil) {
        self.recipe = recipe
        self.servings = max(1, servings)
        self.brands = brands
        self.ingredients = ingredients
        self.baseline = baseline
    }

    public func catalog(merging current: Catalog) -> Catalog {
        // A saved ingredient, including a parent with a different strength, takes precedence.
        if ingredients.allSatisfy({ current[$0.id] == $0 }) {
            return Catalog(snapshot: recipe, sharingIngredientsOf: current)
        }
        let saved = Set(ingredients.map(\.id))
        return Catalog(ingredients: ingredients + current.ingredients.values.filter { !saved.contains($0.id) },
                       products: current.products, recipes: [recipe])
    }
}

/// A nonrecursive, immutable-in-practice reference inside the existing JSON snapshot; no SwiftData schema change.
public struct RecipeBaseline: Codable, Hashable, Sendable {
    public let recipe: Recipe
    public let brands: [String: String]
    public let ingredients: [Ingredient]

    public init(recipe: Recipe, brands: [String: String] = [:], ingredients: [Ingredient] = []) {
        self.recipe = recipe
        self.brands = brands
        self.ingredients = ingredients
    }
}
