import Catalog
import Darwin

extension DrinkLook {
    /// What a drink made of these ingredients looks like. Each liquid tints the glass by its share of the volume, the
    /// way dyes dilute (Beer–Lambert), so a splash of Campari reddens a gin and soda turns it pale; brightly coloured
    /// liqueurs and syrups, dyed to be seen, count half again. Creams cloud the
    /// colour towards milk, juices haze it, sodas and sparkling wine bubble, and egg white, pineapple or espresso
    /// shaken hard leave a head. A layered drink keeps each liquid as its own band, first poured at the bottom.
    ///
    /// Tuned against the catalogue's hand-picked looks. Nil until something liquid is in the glass.
    public static func suggested(for items: [RecipeItem], method: Method, catalog: Catalog) -> DrinkLook? {
        var liquids: [(ingredient: Ingredient, ml: Double)] = []
        for item in items {
            guard let ingredient = catalog[item.ingredient], let ml = item.amount.millilitres, ml > 0 else { continue }
            // Spoons of sugar or salt are solids, not liquid.
            if ingredient.kind == .pantry, item.amount.unit != .ml, item.amount.unit != .topUp { continue }
            liquids.append((ingredient, ml))
        }
        let total = liquids.reduce(0) { $0 + $1.ml }
        guard total > 0 else { return nil }

        var density = (r: 0.0, g: 0.0, b: 0.0), cream = 0.0, haze = 0.0
        for (ingredient, ml) in liquids {
            let color = RGB(hex: ingredient.color)
            let dyed = (ingredient.kind == .liqueur || ingredient.kind == .syrup) && color.saturation > 0.7
            let share = ml / total, strength = share * (dyed ? 1.5 : 1)
            density.r += strength * -log(max(color.r, 0.02))
            density.g += strength * -log(max(color.g, 0.02))
            density.b += strength * -log(max(color.b, 0.02))
            if ingredient.kind == .dairy { cream += share }
            haze += share * Self.haze[ingredient.kind, default: 0]
        }
        let depth = 0.9
        let mixed = RGB(r: exp(-depth * density.r), g: exp(-depth * density.g), b: exp(-depth * density.b))
            .mix(RGB(hex: "#F7F0E1"), min(cream, 1))
        let opacity = min(max(0.35 + 0.55 * haze + 1.6 * cream + 0.5 * (1 - mixed.luminance), 0.35), 1)
        let ids = Set(liquids.flatMap { catalog.lineage(of: $0.ingredient.id).map(\.rawValue) })
        let layered = method == .layer && liquids.count > 1
        return DrinkLook(
            colors: layered ? liquids.map(\.ingredient.color) : [mixed.hex],
            layered: layered,
            opacity: (opacity * 100).rounded() / 100,
            foam: (method == .shake || method == .whipShake) && !ids.isDisjoint(with: Self.foaming),
            bubbles: liquids.contains { $0.ingredient.kind == .soda } || !ids.isDisjoint(with: Self.sparkling),
            fill: items.contains { $0.amount.unit == .topUp } ? 0.86 : 0.8
        )
    }

    /// A glass of water: what an empty draft shows until its first liquid goes in.
    public static let clear = DrinkLook(colors: ["#EEF2EC"], opacity: 0.3)

    /// How much a kind of ingredient clouds the drink, besides cream.
    private static let haze: [IngredientKind: Double] = [.juice: 0.8, .fruit: 0.6, .pantry: 0.5, .tea: 0.3, .syrup: 0.2]
    private static let sparkling: Set<String> = ["sparkling_wine", "beer"]
    private static let foaming: Set<String> = ["egg_white", "egg", "pineapple_juice", "espresso"]
}

extension RGB {
    var hex: String {
        let channels = [r, g, b].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", channels[0], channels[1], channels[2])
    }
}
