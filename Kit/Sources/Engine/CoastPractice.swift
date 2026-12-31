import Catalog

/// A dry run of one recipe. Compile only when someone picks it, from the same measures
/// used to print the finished glass. No recipe ID is mapped to an unrelated guest.
public struct CoastPractice: Equatable, Sendable {
    public let target: CoastCup
    public let steps: [CoastOrder.Step]
    public let simplified: Bool
    public let half: Bool
    public let hasSidecar: Bool
    public let hasRinse: Bool
    private let glass: Glassware
    private let ice: Ice

    public init?(_ recipe: Recipe, catalog: Catalog) {
        guard recipe.items.count <= 48 else { return nil }
        (glass, ice) = (recipe.glass, recipe.ice)
        let plan = CoastCup.ServingPlan(recipe)
        hasSidecar = !plan.sidecars.isEmpty
        hasRinse = !plan.rinses.isEmpty
        let ml = recipe.items.enumerated().compactMap { index, item in
            plan.entersGlass(index) && catalog[item.ingredient].map(CoastCup.accepts) == true ? item.amount.millilitres : nil
        }.reduce(0, +)
        let largest = CoastCup.capacity(.collins, .none)
        guard ml > 0, ml <= 2 * largest else { return nil }
        half = ml > largest
        var sample = recipe
        if half {
            // A tasting portion of an oversize long drink. Retain units and the
            // preparation signature. The full recipe remains unchanged.
            sample.items = recipe.items.map { item in
                let dose = Amount(item.amount.value / 2, item.amount.unit)
                return RecipeItem(item.ingredient, dose, optional: item.optional, note: item.note)
            }
        }
        let loaded = CoastCup.remix(sample, in: catalog, plan: plan)
        let cup = loaded.cup
        guard !cup.measures.isEmpty else { return nil }
        var script = [CoastOrder.Step]()
        if cup.mint != nil { script.append(.init("mintLeaves")) }
        if let sugar = cup.sugar { script.append(.init(sugar.key)) }
        // Bitters land on the cube. In the granulated edition the lime
        // moistens the sugar and mint together. Plain mint stays dry.
        let press = cup.mint?.pressed == true || cup.sugar?.pressed == true
        let wetCount = cup.moisteningCount(in: catalog)
        if press && wetCount == 0 { script.append(.init("muddle")) }
        let rim = cup.garnishes.filter { $0 == .saltRim || $0 == .sugarRim }
        for garnish in rim { script.append(.init(garnish.rawValue)) }
        // Shake and strain first. Ice added to the serving glass isn't shaker ice.
        let solids = cup.mint != nil || cup.sugar != nil
        if cup.hasIce && cup.technique != .shake && !solids { script.append(.init("ice")) }
        var addIce = cup.hasIce && cup.technique != .shake && solids
        for (i, measure) in cup.measures.enumerated() {
            if addIce && i >= wetCount && (CoastCup.fizzy(measure.id, in: catalog) || catalog[measure.id]?.kind == .spirit) {
                script.append(.init("ice"))
                addIce = false
            }
            script.append(.init(measure.id.rawValue, ml: measure.ml))
            if press && i + 1 == wetCount { script.append(.init("muddle")) }
            if i + 1 == cup.mixedCount, let method = cup.technique {
                script.append(.init(method.rawValue))
                if method == .shake && cup.hasIce { script.append(.init("ice")) }
            }
        }
        if addIce { script.append(.init("ice")) }
        for garnish in cup.garnishes where !rim.contains(garnish) {
            script.append(.init(garnish.rawValue))
        }
        self.steps = script
        self.target = cup
        self.simplified = loaded.simplified
    }

    /// What a cup made from this recipe is meant to be served in. The counter has no hurricane, snifter or mug and pours
    /// into the nearest it has; unless somebody took another glass or other ice here, the recipe's own still stand.
    public func served(_ cup: CoastCup) -> (glass: Glassware, ice: Ice) {
        (cup.glass == target.glass ? glass : cup.glass, cup.ice == target.ice ? ice : cup.ice)
    }

    public var empty: CoastCup { CoastCup(glass: target.glass) }

    /// Keep strength and layers consistent with the original when the player
    /// follows the card. Revert to the sandbox's own method after free edits.
    public func finish(_ poured: CoastCup) -> CoastCup {
        var cup = poured
        cup.sourceMethod = nil
        cup.inheritPlacements(from: target)
        guard CoastService(practice: self, cup: cup).ready else { return cup }
        // Reordering independent ingredients or decorations doesn't create a new recipe.
        if target.measures.allSatisfy({ abs(cup.amount($0.id) - $0.ml) < 0.0001 }) { return target.arranged(like: cup) }
        cup.sourceMethod = target.sourceMethod
        return cup
    }
}
