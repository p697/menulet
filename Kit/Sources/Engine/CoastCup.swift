import Catalog
import enum Catalog.Method
import Foundation

/// The small, serialisable recipe on the counter. One row per ingredient, never a list of frames.
/// Volumes are the measures poured, before dilution or aeration.
public struct CoastCup: Equatable, Codable, Sendable {
    public struct Measure: Equatable, Codable, Identifiable, Sendable {
        public let id: IngredientID
        public fileprivate(set) var ml: Double
    }

    public struct Mint: Codable, Equatable, Sendable {
        public let leaves: Int
        public fileprivate(set) var pressed = false
    }

    /// A solid has a portion and a position, never a fictitious pour volume.
    public struct Sugar: Codable, Equatable, Sendable {
        public let amount: Amount
        public fileprivate(set) var pressed = false
        public var key: String { amount.unit == .cube ? "sugarCube" : "sugarSpoon" }

        public static func allowed(_ amount: Amount, in glass: Glassware) -> Bool {
            switch amount.unit {
            case .cube: amount.value == 1 && (glass == .flute || CoastCup.acceptsMint(glass))
            case .tsp: (amount.value == 1 || amount.value == 2) && CoastCup.acceptsMint(glass)
            default: false
            }
        }
    }

    public static let glasses: [Glassware] = [.highball, .rocks, .wine, .coupe, .margarita, .collins,
                                              .martini, .nickAndNora, .flute, .shot]
    public static let decorations: [Garnish] = [
        .limeWheel, .mint, .orangeSlice, .lemonWheel, .limeWedge, .orangeTwist, .coffeeBeans, .saltRim, .cherry,
        .lemonTwist, .lemonWedge, .orangeWheel, .sugarRim, .olive, .onion, .berries, .limeTwist, .grapefruitTwist, .grapefruitSlice, .candiedGinger, .pineapple
    ]
    public static let limit = 12
    public static let garnishLimit = 3
    public private(set) var glass: Glassware
    public private(set) var ice: Ice
    public private(set) var measures: [Measure] = []
    public private(set) var garnishes: [Garnish] = []
    public private(set) var garnishSides: [String: Int]?
    public private(set) var mint: Mint?
    public private(set) var sugar: Sugar?
    public private(set) var technique: Method?
    /// An unmodified recipe retains its specified dilution method, even when the
    /// illustrated preparation uses only the measurable subset of its steps.
    public internal(set) var sourceMethod: Method?
    /// How many rows were already in the glass at the last stir/shake.
    public private(set) var mixedCount = 0
    public private(set) var layer: IngredientID?

    public init(glass: Glassware = .highball, ice: Ice = .none) {
        self.glass = glass
        self.ice = Self.acceptsIce(glass) ? ice : .none
    }

    public init(order: CoastOrder) {
        self.init(glass: order.glass, ice: order.start == nil ? .none : order.ice)
        if let start = order.start, let ml = start.ml {
            measures = [.init(id: IngredientID(start.key), ml: ml)]
        }
    }

    public static func acceptsMint(_ glass: Glassware) -> Bool { [.highball, .collins, .rocks].contains(glass) }
    public var ingredientCount: Int { measures.count + (mint == nil ? 0 : 1) + (sugar == nil ? 0 : 1) }
    /// A crust on the rim never occupies the bottom of the glass.
    var obstruction: Garnish? { garnishes.last { Self.position($0) != .saltRim } }
    public var canMuddle: Bool {
        Self.acceptsMint(glass) && !hasIce && (mint != nil || sugar != nil) && volume <= 60 && obstruction == nil
    }

    public func fitsSolids(in glass: Glassware) -> Bool {
        (mint == nil || Self.acceptsMint(glass)) && (sugar.map { Sugar.allowed($0.amount, in: glass) } ?? true)
    }

    /// A solid is wetted only by the small initial dose. A later whiskey
    /// pour or sparkling top-up belongs on the far side of the muddler.
    func moisteningCount(in catalog: Catalog) -> Int {
        guard sugar?.pressed == true, let first = measures.first, first.ml <= 60,
              catalog[first.id]?.kind == .bitters || ["lime_juice", "lemon_juice", "water"].contains(first.id) else { return 0 }
        return 1
    }

    public static func acceptsIce(_ glass: Glassware) -> Bool { [.highball, .rocks, .wine, .collins].contains(glass) }

    /// A second twist replaces the earlier one on the same hook. Keep fruit,
    /// mint and a skewer that use different positions on the drink.
    private static func position(_ garnish: Garnish) -> Garnish {
        switch garnish {
        case .orangeTwist, .lemonTwist, .limeTwist, .grapefruitTwist: .orangeTwist
        case .limeWedge, .lemonWedge: .limeWedge
        case .orangeSlice, .orangeWheel, .grapefruitSlice: .orangeSlice
        case .saltRim, .sugarRim: .saltRim
        case .olive, .onion, .candiedGinger: .olive
        default: garnish
        }
    }

    public static func capacity(_ glass: Glassware, _ ice: Ice) -> Double {
        let iced = ice != .none && ice != .hot
        switch glass {
        case .rocks: return iced ? (ice.isSinglePiece ? 150 : 165) : 240
        case .wine: return iced ? 285 : 420
        case .coupe, .martini, .flute: return 180
        case .nickAndNora: return 150
        case .shot: return 60
        case .margarita: return 200
        case .collins: return iced ? 290 : 430
        default: return iced ? 245 : 360
        }
    }

    public var volume: Double { measures.reduce(0) { $0 + $1.ml } }
    public var capacity: Double { Self.capacity(glass, ice) }
    public var remaining: Double { max(0, capacity - volume) }
    public var hasIce: Bool { ice != .none && ice != .hot }
    public func amount(_ id: IngredientID) -> Double { measures.first(where: { $0.id == id })?.ml ?? 0 }

    public static func accepts(_ ingredient: Ingredient) -> Bool {
        switch ingredient.kind {
        case .fruit, .herb: false
        case .pantry: ["water", "coffee", "espresso", "orange_flower_water", "vanilla_extract", "coconut_water",
                        "soy_sauce", "worcestershire_sauce", "hot_sauce"].contains(ingredient.id)
        case .tea: ingredient.id != "thai_tea_mix"
        case .dairy where ingredient.id == "egg_white": true
        default: ingredient.vessel != .egg && ingredient.id != "ice"
        }
    }

    public static func fizzy(_ id: IngredientID, in catalog: Catalog) -> Bool {
        catalog.lineage(of: id).contains { key in
            catalog[key]?.kind == .soda || ["prosecco", "champagne", "beer", "sparkling_wine", "sparkling_rose", "sparkling_water"].contains(key)
        }
    }

    public func hasBubbles(in catalog: Catalog) -> Bool { measures.contains { Self.fizzy($0.id, in: catalog) } }

    /// Bitters arrive in discrete dashes. Keep the actual volume when the
    /// player edits a measure between dashes or uses bitters as a base.
    public static func dose(_ id: IngredientID, ml: Double, in catalog: Catalog) -> Amount {
        let dashes = (ml / 0.8).rounded()
        if (1...6).contains(dashes), abs(ml - dashes * 0.8) < 0.0001, catalog[id]?.kind == .bitters {
            return Amount(dashes, .dash)
        }
        return Amount(ml, .ml)
    }

    public static func portion(for ingredient: Ingredient) -> Double {
        switch ingredient.id {
        case "espresso", "campari", "sweet_vermouth": return 30
        case "lemon_juice", "lime_juice", "egg_white": return 15
        case "prosecco", "champagne", "sparkling_wine": return 90
        case "vanilla_extract", "orange_flower_water", "soy_sauce", "worcestershire_sauce", "hot_sauce": return 1
        default: break
        }
        switch ingredient.kind {
        case .bitters: return 0.8
        case .syrup: return 10
        case .soda, .tea, .juice: return 60
        case .dairy, .liqueur: return 20
        default: return 30
        }
    }

    public enum Move: Equatable, Sendable {
        case glass(Glassware), ice(Ice), pour(IngredientID, Double), garnish(Garnish), mix(Method)
        case measure(IngredientID, Double), remove(Garnish), leaves(Int), sugar(Amount?), muddle, empty
    }

    public enum Issue: Error, Equatable, Sendable {
        case full, ice, limit, missing, bubbles, empty, invalid, herbs, sugar

        public var message: String {
            switch self {
            case .full: CoastOrder.tr("酒杯已满，试试去冰或换大杯。")
            case .ice: CoastOrder.tr("请用另一只杯子。")
            case .herbs: CoastOrder.tr("先放薄荷叶，再加冰。")
            case .sugar: CoastOrder.tr("先放糖，再加冰。")
            case .limit: CoastOrder.tr("最多使用 12 种原料和 3 种装饰")
            case .bubbles: CoastOrder.tr("含气泡的原料不适合摇和，试试搅拌。")
            case .empty: CoastOrder.tr("先加点原料吧")
            case .missing, .invalid: CoastOrder.tr("试试撤销上一步")
            }
        }
    }

    /// Validate before changing the glass. The same operation is used to preview a pour,
    /// commit on release and simulate actions queued behind a closing bottle.
    public mutating func apply(_ move: Move, in catalog: Catalog) throws(Issue) {
        switch move {
        case .glass(let next):
            guard Self.glasses.contains(next) else { throw .invalid }
            guard fitsSolids(in: next) else { throw .ice }
            let nextIce: Ice = Self.acceptsIce(next) ? ice : .none
            guard volume <= Self.capacity(next, nextIce) else { throw .full }
            glass = next
            ice = nextIce
        case .ice(let next):
            guard next == .none || (Self.acceptsIce(glass) && next != .hot) else { throw .ice }
            guard volume <= Self.capacity(glass, next) else { throw .full }
            ice = next
        case let .pour(id, ml):
            guard let ingredient = catalog[id], Self.accepts(ingredient) else { throw .missing }
            guard ml.isFinite, ml > 0 else { throw .invalid }
            guard ml <= remaining + 0.0001 else { throw .full }
            let wasEmpty = measures.isEmpty
            if let index = measures.firstIndex(where: { $0.id == id }) {
                // Consolidate repeated doses at the time of the final pour.
                // A splash of coffee after milk must still be the last row on replay.
                var row = measures.remove(at: index)
                row.ml += ml
                measures.append(row)
                if index < mixedCount {
                    mixedCount -= 1
                    if mixedCount == 0 { technique = nil }
                }
            } else {
                guard ingredientCount < Self.limit else { throw .limit }
                measures.append(.init(id: id, ml: ml))
            }
            // An undisturbed last float stays separate. Later additions or stirring disperse it.
            let milky = id == "milk" && measures.contains { ["coffee", "espresso", "coffee_liqueur"].contains($0.id) }
            layer = !wasEmpty && measures.count > 1 && (Self.floats.contains(id) || milky) ? id : nil
        case .leaves(let count):
            if count == 0 { mint = nil; return }
            guard (1...16).contains(count), catalog["mint"] != nil else { throw .invalid }
            guard Self.acceptsMint(glass) else { throw .ice }
            guard !hasIce, volume <= 60, obstruction == nil else { throw .herbs }
            guard mint != nil || ingredientCount < Self.limit else { throw .limit }
            mint = Mint(leaves: count)
        case .sugar(let dose):
            guard let dose else { sugar = nil; return }
            guard catalog["sugar"] != nil, Sugar.allowed(dose, in: glass) else { throw .ice }
            guard !hasIce, volume <= 60, obstruction == nil else { throw .sugar }
            guard sugar != nil || ingredientCount < Self.limit else { throw .limit }
            sugar = Sugar(amount: dose)
        case .muddle:
            guard canMuddle else { throw sugar != nil ? .sugar : .herbs }
            mint?.pressed = true
            sugar?.pressed = true
        case .garnish(let garnish):
            guard !measures.isEmpty || Self.position(garnish) == .saltRim else { throw .empty }
            guard Self.decorations.contains(garnish) else { throw .invalid }
            guard !garnishes.contains(garnish) else { return }
            garnishes.removeAll { Self.position($0) == Self.position(garnish) }
            guard garnishes.count < Self.garnishLimit else { throw .limit }
            garnishes.append(garnish)
            keepPlacements(garnishSides)
        case .mix(let method):
            guard !measures.isEmpty else { throw .empty }
            guard method == .stir || method == .shake else { throw .invalid }
            if method == .shake && hasBubbles(in: catalog) { throw .bubbles }
            technique = method
            sourceMethod = nil
            mixedCount = measures.count
            layer = nil
        case let .measure(id, ml):
            guard let index = measures.firstIndex(where: { $0.id == id }) else { throw .missing }
            guard ml.isFinite && ml >= 0 else { throw .invalid }
            guard ml <= remaining + measures[index].ml + 0.0001 else { throw .full }
            if ml == 0 {
                measures.remove(at: index)
                if index < mixedCount { mixedCount -= 1 }
                if layer == id || measures.count < 2 { layer = nil }
                if mixedCount == 0 { technique = nil }
            } else {
                measures[index].ml = ml
            }
        case .remove(let garnish):
            garnishes.removeAll { $0 == garnish }
            keepPlacements(garnishSides)
        case .empty:
            self = .init(glass: glass)
        }
    }

    /// A drag can add or reposition a garnish. Tapping the same object remains the way to remove it.
    public mutating func place(_ garnish: Garnish, side: Int, in catalog: Catalog) throws(Issue) {
        guard garnish.canPlaceByHand, side == -1 || side == 1 else { throw .invalid }
        try apply(.garnish(garnish), in: catalog)
        if garnishSides?[garnish.rawValue] == side { return }
        garnishes.removeAll { $0 == garnish }
        garnishes.append(garnish)
        var sides = garnishSides ?? [:]
        sides[garnish.rawValue] = side
        garnishSides = sides
    }

    private mutating func keepPlacements(_ source: [String: Int]?) {
        guard let source else { garnishSides = nil; return }
        var sides: [String: Int] = [:]
        for item in garnishes where item.canPlaceByHand {
            if let side = source[item.rawValue], side == -1 || side == 1 { sides[item.rawValue] = side }
        }
        garnishSides = sides.isEmpty ? nil : sides
    }

    /// Tapping a garnish follows its saved position. A new drag always wins.
    mutating func inheritPlacements(from target: Self) {
        guard let defaults = target.garnishSides, !garnishes.isEmpty else { return }
        keepPlacements(defaults.merging(garnishSides ?? [:]) { _, actual in actual })
    }

    /// Handedness is part of the keepsake, never a change to the canonical recipe.
    func arranged(like other: Self) -> Self {
        var cup = self
        if other.garnishSides != nil, Set(garnishes) == Set(other.garnishes) {
            cup.garnishes = other.garnishes
        }
        cup.keepPlacements(other.garnishSides)
        return cup
    }

    public func sameRecipe(as other: Self) -> Bool { arranged(like: other) == other }

    private static let floats: Set<IngredientID> = ["grenadine", "cream", "coffee_liqueur", "red_wine", "dark_rum"]

    public func isValid(in catalog: Catalog) -> Bool {
        Self.glasses.contains(glass) && (Self.acceptsIce(glass) || !hasIce) && ice != .hot
            && (mint.map { Self.acceptsMint(glass) && (1...16).contains($0.leaves) && catalog["mint"] != nil } ?? true)
            && (sugar.map { Sugar.allowed($0.amount, in: glass) && catalog["sugar"] != nil } ?? true)
            && ingredientCount <= Self.limit && Set(measures.map(\.id)).count == measures.count
            && measures.allSatisfy { row in
                row.ml.isFinite && row.ml > 0 && catalog[row.id].map(Self.accepts) == true
            }
            && volume <= capacity + 0.0001 && (0...measures.count).contains(mixedCount)
            && garnishes.count <= Self.garnishLimit && Set(garnishes.map(Self.position)).count == garnishes.count
            && garnishes.allSatisfy(Self.decorations.contains)
            && (garnishSides == nil || arranged(like: self).garnishSides == garnishSides)
            && (layer.map { (Self.floats.contains($0) || $0 == "milk") && amount($0) > 0 && measures.count > 1 } ?? true)
    }

    /// The printed score may include details named only in the instructions.
    /// Build this once from the original, before scaling a long drink. A personal
    /// recipe or edited snapshot owns its own proportions, decorations and order.
    struct ServingPlan {
        let program: PreparationProgram?
        let sidecars: Set<Int>
        let rinses: Set<Int>
        func entersGlass(_ index: Int) -> Bool { !sidecars.contains(index) && !rinses.contains(index) }
        let decorations: [Garnish]

        init(_ recipe: Recipe) {
            let score = PreparationProgram.bundled[recipe.id].flatMap {
                !recipe.isPersonal && recipe == Catalog.shared.recipe(recipe.id)
                    && $0.signature == PreparationProgram.signature(for: recipe) ? $0 : nil
            }
            program = score
            decorations = score?.garnishes ?? recipe.garnish
            sidecars = Set(score?.operations.compactMap { $0.target == .sidecar ? $0.ingredient : nil } ?? [])
            rinses = Set(score?.operations.compactMap { $0.kind == .rinse ? $0.ingredient : nil } ?? [])
        }
    }

    /// Opening a recipe in the sandbox never overwrites it. Don't truncate an oversize
    /// drink silently or introduce a substitute for a solid or a piece of equipment.
    public static func remix(_ recipe: Recipe, in catalog: Catalog) -> (cup: Self, simplified: Bool) {
        guard recipe.items.count <= 48 else { return (Self(), true) }
        return remix(recipe, in: catalog, plan: ServingPlan(recipe))
    }

    static func remix(_ recipe: Recipe, in catalog: Catalog, plan: ServingPlan) -> (cup: Self, simplified: Bool) {
        let glass: Glassware = switch recipe.glass {
        case .teacup, .copperMug, .julep: .rocks
        case .snifter, .hurricane: .wine
        default: glasses.contains(recipe.glass) ? recipe.glass : .highball
        }
        var cup = Self(glass: glass, ice: recipe.ice == .hot ? .none : recipe.ice)
        let program = plan.program
        // Use the physical order of additions from the demonstration, even if
        // ingredients were listed base-spirit-first in the book.
        var indices = [Int]()
        for op in program?.operations ?? [] {
            guard let i = op.ingredient, recipe.items.indices.contains(i) else { continue }
            // Split pours occupy one tray slot. Reserve it for the final addition
            // so a carbonated top-up is never guided into a shaker.
            if let earlier = indices.firstIndex(of: i) { indices.remove(at: earlier) }
            indices.append(i)
        }
        indices += recipe.items.indices.filter { !indices.contains($0) }
        let parts = indices.compactMap { index -> Measure? in
            guard plan.entersGlass(index) else { return nil }
            let item = recipe.items[index]
            guard let ingredient = catalog[item.ingredient], accepts(ingredient),
                  let ml = item.amount.millilitres, ml > 0, ml.isFinite else { return nil }
            return .init(id: item.ingredient, ml: ml)
        }
        let total = parts.reduce(0) { $0 + $1.ml }
        if total > cup.capacity, total <= Self.capacity(.collins, cup.ice) { cup.glass = .collins }
        if total > cup.capacity { cup.ice = .none }
        if total > cup.capacity { cup.glass = .collins }
        guard total <= cup.capacity, parts.count <= limit else { return (Self(), true) }
        let pressed = recipe.method == .muddle || program?.operations.contains { $0.kind == .muddle } == true
            || (recipe.isPersonal && recipe.look.muddled == true)
        if Self.acceptsMint(cup.glass), parts.count < limit,
           let amount = recipe.items.first(where: { $0.ingredient == "mint" })?.amount,
           [.leaf, .sprig].contains(amount.unit), (1...16).contains(amount.value) {
            cup.mint = Mint(leaves: Int(amount.value), pressed: pressed)
        }
        if parts.count + cup.ingredientCount < limit,
           let dose = recipe.items.first(where: { $0.ingredient == "sugar" })?.amount,
           Sugar.allowed(dose, in: cup.glass),
           dose.unit == .cube || (cup.mint != nil && pressed) || recipe.isPersonal {
            cup.sugar = Sugar(amount: dose, pressed: pressed)
        }
        // A final float or a fizzy top-up goes in after mixing. Replaying a saved Sunrise
        // must not stir its grenadine a second time or shake an added soda.
        let lastIsFloat = parts.last.map { floats.contains($0.id) || $0.id == "milk" } == true &&
            (recipe.look.layered || program?.operations.contains { $0.kind == .float } == true)
        let saved = recipe.coastMix.flatMap { mix -> Recipe.CoastMix? in
            guard recipe.isPersonal, mix.mixedCount > 0, mix.mixedCount <= parts.count,
                  (mix.technique == .stir || mix.technique == .shake) else { return nil }
            if mix.technique == .shake, parts.prefix(mix.mixedCount).contains(where: { fizzy($0.id, in: catalog) }) { return nil }
            return mix
        }
        let technique: Method? = saved?.technique ?? (recipe.method == .shake ? .shake :
            recipe.method == .stir || program?.operations.contains { $0.kind == .stir } == true ? .stir : nil)
        let breakPoint: Int
        if let saved {
            breakPoint = saved.mixedCount
        } else if technique == .shake {
            breakPoint = parts.firstIndex { fizzy($0.id, in: catalog) } ?? parts.count
        } else if technique == .stir, let ops = program?.operations, let stop = ops.lastIndex(where: { $0.kind == .stir }) {
            let before = Set(ops.prefix(stop).compactMap(\.ingredient).compactMap { index in
                recipe.items.indices.contains(index) ? recipe.items[index].ingredient : nil
            })
            breakPoint = parts.prefix { before.contains($0.id) }.count
        } else { breakPoint = parts.count }
        let mixUntil = min(breakPoint, parts.count - (lastIsFloat ? 1 : 0))
        for (index, part) in parts.enumerated() {
            try? cup.apply(.pour(part.id, part.ml), in: catalog)
            if index + 1 == mixUntil, let technique {
                try? cup.apply(.mix(technique), in: catalog)
            }
        }
        // A tap is a placement too. The first two garnishes take the near
        // seats and the third goes behind them, even without any drag data.
        let garnishOrder = !recipe.isPersonal && recipe.look.garnishSides == nil
            ? plan.decorations.filter { $0 != .mint } + plan.decorations.filter { $0 == .mint }
            : plan.decorations
        for garnish in garnishOrder { try? cup.apply(.garnish(garnish), in: catalog) }
        cup.keepPlacements(recipe.look.garnishSides)
        cup.sourceMethod = recipe.method
        return (cup, cup.ingredientCount != recipe.items.count || cup.glass != recipe.glass
            || cup.ice != recipe.ice || cup.garnishes.count != plan.decorations.count
            || (recipe.method == .muddle && cup.mint == nil && cup.sugar == nil) || [.blend, .whipShake].contains(recipe.method)
            || (program?.operations.count { $0.kind == .shake } ?? 0) > 1
            || (technique == .shake && cup.technique != .shake))
    }
}
