import Catalog
import enum Catalog.Method
import Foundation

/// Optical sketch for an illustration, not pH or density measurement.
/// Concatenate optical densities rather than averaging display pixels.
public struct CoastPigment: Equatable, Sendable {
    public let upper: String
    public let lower: String?
    public let lowerFraction: Double
    public let fizz: Double
    public let foam: Double
    /// A shaken cream-and-egg emulsion supports a lifting crown when soda arrives.
    /// Nil for an ordinary drink, zero for the shaken base, one at the full top-up.
    public let crown: Double?
    /// Finished strength, using the same dilution model as the saved recipe.
    public let strength: Strength
    public var abv: Double { strength.abv }

    public static func effervescence(bubbles: Double, volume: Double) -> Double {
        guard volume.isFinite, volume > 0, bubbles.isFinite, bubbles > 0 else { return 0 }
        return min(1, 2.4 * bubbles / volume)
    }

    public init(_ cup: CoastCup, catalog: Catalog) {
        let volume = cup.volume
        var pigment = Dye()
        let curacao = cup.amount("blue_curacao")
        if curacao > 0 {
            let body = max(curacao, volume - (cup.layer.map(cup.amount) ?? 0))
            pigment.stainBlue(fraction: curacao / body)
        }
        var float = Dye()
        var alcohol = 0.0
        var known = true
        var bubbles = 0.0
        for row in cup.measures {
            let ingredient = catalog[row.id]
            let hex = ingredient?.color ?? "#EBF2F2"
            if row.id == cup.layer { float.add(row.id, ml: row.ml, hex: hex) }
            else { pigment.add(row.id, ml: row.ml, hex: hex) }
            if let abv = catalog.alcoholFraction(of: row.id) { alcohol += row.ml * abv }
            else { known = false }
            if CoastCup.fizzy(row.id, in: catalog) { bubbles += row.ml }
        }
        if float.ml > 0 && pigment.ml > 0 && cup.layer == "grenadine" {
            lower = float.hex
            upper = pigment.hex
            lowerFraction = min(0.95, pow(float.ml / volume, 0.62))
        } else if float.ml > 0 && pigment.ml > 0 {
            upper = float.hex
            lower = pigment.hex
            lowerFraction = pigment.ml / volume
        } else {
            upper = pigment.ml > 0 ? pigment.hex : float.hex
            lower = nil
            lowerFraction = 0
        }
        strength = StrengthEstimator.finished(alcohol: alcohol, volume: volume, method: cup.method, ice: cup.ice, known: known)
        fizz = Self.effervescence(bubbles: bubbles, volume: volume)
        let frothy = cup.amount("espresso") + cup.amount("cream") + cup.amount("milk") + cup.amount("egg_white")
        foam = cup.technique == .shake && cup.mixedCount > 0 ? (frothy > 0 ? 0.72 : 0.17) : 0
        crown = cup.crown
    }

    /// Visual saturation point shared by the printed colour and the moving ink.
    public static func violetThreshold(tea: Double) -> Double { max(3, tea * 0.17) }

    private struct Dye {
        var absorption = SIMD3<Double>.zero
        var ml = 0.0
        var tea = 0.0
        var acid = 0.0
        var white = 0.0
        var coffee = 0.0
        var blueWeight = 1.0
        var goldWeight = 1.0

        private static let gold: Set<IngredientID> = [
            "pineapple_juice", "lemon_juice", "lime_juice", "lemon_lime_soda", "triple_sec", "grapefruit_juice"
        ]

        /// Curaçao stains the dilute citrus wash strongly, without bleaching
        /// dark syrups, tea, coffee or a separate layer on the surface.
        mutating func stainBlue(fraction: Double) {
            guard fraction > 0 else { return }
            let blue = sqrt(fraction)
            blueWeight = min(1, 1.35 * blue) / fraction
            goldWeight = 1 - min(0.82, 1.94 * blue)
        }

        mutating func add(_ id: IngredientID, ml volume: Double, hex: String) {
            ml += volume
            if id == "pea_tea" { tea += volume }
            if id == "lime_juice" || id == "lemon_juice" { acid += volume }
            if id == "milk" || id == "cream" { white += volume }
            if id == "espresso" || id == "coffee" || id == "coffee_liqueur" { coffee += volume }
            let value = UInt32(hex.dropFirst(), radix: 16) ?? 0xEBF2F2
            let weight: Double = switch id {
            case "blue_curacao": blueWeight
            case "grenadine", "campari", "espresso", "coffee_liqueur": 1.72
            case "jasmine_tea", "green_tea": 2.05
            case "chamomile": 1.36
            case "lemon_juice", "lime_juice": 0.48
            case "soda_water", "tonic_water", "gin", "white_rum", "vodka": 0.27
            default: 1
            }
            let strength = goldWeight < 1 && Self.gold.contains(id) ? weight * goldWeight : weight
            for channel in 0..<3 {
                let ink = Double((value >> ((2 - channel) * 8)) & 255) / 255
                absorption[channel] -= log(max(0.05, ink)) * volume * strength
            }
        }

        var hex: String {
            guard ml > 0 else { return "#E7EFEC" }
            var spectrum = absorption / ml
            if tea > 0 && acid > 0 {
                let violet = min(1, acid / CoastPigment.violetThreshold(tea: tea)) * pow(tea / ml, 0.65)
                spectrum += SIMD3(-0.42, 0.55, -0.085) * violet
            }
            // Scattering from milk lightens dark liqueurs after stirring.
            let opacity = min(0.68, white / ml * 1.3)
            let light = coffee > 0 ? SIMD3<Double>(255, 194, 133) : SIMD3<Double>(248, 235, 210)
            var rgb = 0
            for channel in 0..<3 {
                let result = 252 * exp(-spectrum[channel]) * (1 - opacity) + light[channel] * opacity
                rgb = (rgb << 8) | Int(min(251, max(10, result)).rounded())
            }
            return String(format: "#%06X", rgb)
        }
    }
}

extension CoastCup {
    public var crown: Double? {
        guard glass == .highball, !hasIce, technique == .shake, mixedCount > 0 else { return nil }
        let base = measures.prefix(mixedCount)
        func mixed(_ id: IngredientID) -> Double { base.first { $0.id == id }?.ml ?? 0 }
        guard mixed("egg_white") >= 15, mixed("cream") >= 25,
              mixed("lime_juice") + mixed("lemon_juice") >= 10,
              base.reduce(0, { $0 + $1.ml }) >= 120 else { return nil }
        return min(1, amount("soda_water") / 30)
    }

    public var method: Method {
        if let sourceMethod { return sourceMethod }
        if mint?.pressed == true || sugar?.pressed == true { return technique ?? .muddle }
        if hasIce && technique != .shake && !ice.isSinglePiece { return .build }
        return technique ?? (layer == nil ? .build : .layer)
    }

    public var layerNote: String? {
        switch layer {
        case "grenadine": CoastOrder.tr("最后沿杯壁缓缓倒入红石榴糖浆，不要搅拌。")
        case "cream": CoastOrder.tr("最后沿杯壁轻轻淋上奶油。")
        case .some: CoastOrder.tr("小心分层，别搅拌")
        case nil: nil
        }
    }

    /// `served` is what the drink is meant to be served in, where the counter has only something like it to pour into.
    public func recipe(id: String, name: String, catalog: Catalog, served: (glass: Glassware, ice: Ice)? = nil) -> Recipe? {
        let (glass, ice) = served ?? (glass, ice)
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, id.hasPrefix("personal_"), !measures.isEmpty, isValid(in: catalog) else { return nil }
        let tint = CoastPigment(self, catalog: catalog)
        let colors = tint.lower.map { [$0, tint.upper] } ?? [tint.upper]
        let base = measures.first { catalog[$0.id]?.kind == .spirit }?.id
        var items = measures.map { RecipeItem($0.id, Self.dose($0.id, ml: $0.ml, in: catalog)) }
        if let layer, let index = items.firstIndex(where: { $0.ingredient == layer }) {
            items.append(items.remove(at: index))
        }
        var steps: [String] = []
        let wetCount = moisteningCount(in: catalog)
        if let mint { steps.append(L10n.tr("倒入{0}", CoastOrder.tr("薄荷叶")) + " " + Serving.text(for: .init(Double(mint.leaves), .leaf))) }
        if let sugar {
            let name = CoastOrder.tr(sugar.amount.unit == .cube ? "方糖" : "砂糖")
            steps.append(L10n.tr("倒入{0}", name + " " + Serving.text(for: sugar.amount)))
        }
        if wetCount > 0, let first = items.first, let name = catalog[first.ingredient]?.name {
            steps.append(L10n.tr("倒入{0}", name + " " + Serving.text(for: first.amount)))
        }
        if mint?.pressed == true { steps.append(CoastOrder.tr("轻压杯底的薄荷叶。")) }
        else if sugar?.pressed == true { steps.append(CoastOrder.tr("轻压杯底的糖。")) }
        if ice != .none, ice != .hot, technique != .shake { steps.append([glass.name, ice.name].joined(separator: " · ")) }
        var poured = [String]()
        for (i, item) in items.enumerated() where i >= wetCount {
            if item.ingredient == layer, !poured.isEmpty {
                steps.append(L10n.tr("倒入{0}", poured.joined(separator: L10n.listSeparator)))
                poured.removeAll()
            }
            if item.ingredient == layer, let layerNote {
                if layer != "cream", layer != "grenadine", let name = catalog[item.ingredient]?.name {
                    steps.append(L10n.tr("倒入{0}", name))
                }
                steps.append(layerNote)
            } else if let ingredient = catalog[item.ingredient] { poured.append(ingredient.name) }
            if i + 1 == mixedCount && technique != nil {
                if !poured.isEmpty { steps.append(L10n.tr("倒入{0}", poured.joined(separator: L10n.listSeparator))) }
                poured.removeAll()
                steps.append(CoastOrder.tr(technique == .shake ? "先摇和，再滤入杯中。" : "沿杯壁轻轻搅匀。"))
            }
        }
        if !poured.isEmpty { steps.append(L10n.tr("倒入{0}", poured.joined(separator: L10n.listSeparator))) }
        if !garnishes.isEmpty { steps.append(L10n.tr("用{0}装饰。", garnishes.map(\.name).joined(separator: L10n.listSeparator))) }
        if let sugar { items.insert(RecipeItem("sugar", sugar.amount), at: 0) }
        if let mint { items.insert(RecipeItem("mint", Amount(Double(mint.leaves), .leaf)), at: 0) }
        var flavors: [Flavor] = []
        if tint.fizz > 0 { flavors.append(.fizzy) }
        if measures.contains(where: { catalog[$0.id]?.kind == .tea }) { flavors.append(.tea) }
        if measures.contains(where: { catalog[$0.id]?.kind == .juice }) { flavors.append(.fruity) }
        if measures.contains(where: { catalog[$0.id]?.kind == .dairy }) { flavors.append(.creamy) }
        var recipe = Recipe(
            id: id, name: title, nameEn: "", tagline: measures.compactMap { catalog[$0.id]?.name }.prefix(3).joined(separator: " · "),
            base: base, items: items, method: method, glass: glass, ice: ice, garnish: garnishes, steps: steps,
            flavors: flavors, look: DrinkLook(colors: colors, layered: layer != nil, foam: tint.foam > 0,
                                             bubbles: tint.fizz > 0, fill: min(0.97, max(0.08, volume / capacity)),
                                             foamRise: 0.3 * (tint.crown ?? 0), straw: (tint.crown ?? 0) > 0,
                                             garnishSides: garnishSides,
                                             muddled: mint?.pressed == true || sugar?.pressed == true ? true : nil),
            source: .original, nonAlcoholic: catalog.isAlcoholFree(items)
        )
        if let technique { recipe.coastMix = Recipe.CoastMix(technique: technique, mixedCount: mixedCount) }
        recipe.useVersionLabel(.myVersion)
        return recipe
    }
}
