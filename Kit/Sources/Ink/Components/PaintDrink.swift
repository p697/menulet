import Catalog
import Foundation
import simd

/// A drink as paint: what goes in, in which colour, and where it ends up in the glass.
public struct PaintDrink: Identifiable, Sendable {
    public struct Paint: Sendable {
        public let item: RecipeItem
        public let color: RGB
        /// Millilitres, or a token amount for a leaf or a pinch.
        public let volume: Double
        /// Pours almost without colour, so it leaves a water mark.
        public var isClear: Bool { min(color.r, color.g, color.b) > 0.82 }
        let flow: PourFlow
    }

    /// The mark a paint leaves on the sheet, up to where the glass is once it is in.
    struct Wash { let mark: Double; let color: RGB; let strength: Double }
    /// A layer that keeps to itself: the last paint on top, or sunk to the bottom.
    struct Band { let row: Double; let side: Double; let color: RGB }

    public let id: String
    /// The picture it comes to. An edited recipe keeps its id and gets another one.
    public let print: String?
    public let paints: [Paint]
    /// How full the glass is once each paint is in.
    let marks: [Double]
    /// Seconds each paint takes by hand. A dash is over quickly, but not before its name can be read.
    let beats: [Double]
    let cut: PaintCut
    let levels: [Double]
    let washes: [Wash]
    /// The colour the drink is known by: its shadow, and the light around it at night.
    public let signature: RGB
    /// The colour its drop has on the card, half way up.
    let drop: RGB
    private let finished: RGB
    let band: Band?
    let rest: PaintRest
    /// What lies in the glass before the first bottle, and what goes on after the last.
    public let iceKind: Ice
    public let garnish: [Garnish]
    public var hasIce: Bool { !ice.isEmpty }
    /// Whole lumps, where the finished picture has them.
    let ice: [PourIce]
    let foams, bubbles: Bool
    /// The picture's own colours from the surface down, as what they take from the light.
    let rowsTaken: [SIMD3<Double>]
    /// The bottom layer or the top one is not stirred in.
    let isLayered: Bool
    /// Which paints lie on top of the ones before.
    let floats: [Bool]

    @MainActor private static var mixed: [String: (recipe: Recipe, drink: PaintDrink)] = [:]

    /// Whether the first page can pour it.
    public static func isPrinted(_ recipe: Recipe) -> Bool { PaintCut.all[recipe.id] != nil && FolioPlate.original(for: recipe) != nil }

    /// The same drink for every page that asks. The id of an edited recipe never answers for another.
    @MainActor public static func of(_ recipe: Recipe, catalog: Catalog) -> PaintDrink? {
        if let kept = mixed[recipe.id], kept.recipe == recipe { return kept.drink }
        guard let drink = PaintDrink(recipe, catalog: catalog) else { return nil }
        mixed[recipe.id] = (recipe, drink)
        return drink
    }

    /// Nil where there is no picture to fill the glass up to.
    public init?(_ recipe: Recipe, catalog: Catalog) {
        guard let print = FolioPlate.picture(recipe), let cut = PaintCut.of(print) else { return nil }
        self.init(recipe, catalog: catalog, cut: cut, print: print)
    }

    /// A drink with no print of its own still has its strokes.
    public static func sketch(_ recipe: Recipe, catalog: Catalog) -> PaintDrink? {
        PaintDrink(recipe, catalog: catalog, cut: PaintCut(cx: 50, foot: 90, top: 10, left: 20, right: 80, profile: [[20, 20, 50, 0.2], [80, 20, 50, 0.2]]))
    }

    /// Which stroke belongs to each line, leaving out what is optional.
    public static func positions(of items: [RecipeItem], in drink: PaintDrink) -> [Int: Int] {
        let poured = items.indices.filter { !items[$0].optional }
        guard poured.count == drink.paints.count else { return [:] }
        return Dictionary(uniqueKeysWithValues: poured.enumerated().map { ($1, $0) })
    }

    private init?(_ recipe: Recipe, catalog: Catalog, cut: PaintCut, print: String? = nil) {
        let paints = recipe.items.filter { !$0.optional }.map { item in
            let ingredient = catalog[item.ingredient]
            return Paint(item: item, color: RGB(hex: ingredient?.color ?? "#EBF2F2"), volume: max(1.2, item.amount.millilitres ?? 0), flow: PourFlow.of(item, kind: ingredient?.kind))
        }
        guard !paints.isEmpty else { return nil }
        self.id = recipe.id
        self.print = print
        self.paints = paints
        self.cut = cut
        let rest = print.flatMap(PaintRest.of) ?? PaintRest(cut)
        self.rest = rest
        levels = rest.levels(cut)
        let total = paints.reduce(0) { $0 + $1.volume }
        var filled = 0.0
        marks = paints.map { filled += $0.volume; return min(1, filled / total) }
        let whole = min(8, max(5, 3.5 + 0.8 * Double(paints.count)))
        beats = paints.map { max(0.55, whole * $0.volume / total) }
        // Water leaves little more than its edge.
        washes = zip(paints, marks).map { Wash(mark: $1, color: Self.stain($0), strength: $0.isClear ? 0.26 : 1) }
        let look = recipe.look.colors.map(RGB.init(hex:))
        func chroma(_ c: RGB) -> Double { max(c.r, c.g, c.b) - min(c.r, c.g, c.b) }
        signature = look.max { chroma($0) < chroma($1) } ?? RGB(hex: "#E2C79A")
        drop = (look.first ?? signature).mix(look.last ?? signature, 0.4)
        let share = 1 / Double(max(look.count, 1))
        finished = look.reduce(RGB(r: 0, g: 0, b: 0)) { RGB(r: $0.r + $1.r * share, g: $0.g + $1.g * share, b: $0.b + $1.b * share) }
        func distance(_ a: RGB, _ b: RGB) -> Double { abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) }
        // A last splash is too little to lie as a layer of its own; the drink comes round to its picture as any other does.
        if recipe.look.layered, paints.count > 1, look.count > 1, let low = look.first, let high = look.last, let last = paints.last, last.volume / total > 0.06 {
            let part = last.volume / total
            let floats = distance(last.color, high) <= distance(last.color, low)
            let row = levels[Int(Double(levels.count - 1) * (floats ? 1 - part : part))]
            band = Band(row: row, side: floats ? 1 : -1, color: floats ? high : low)
        } else { band = nil }
        let part = paints[paints.count - 1].volume / total
        isLayered = band != nil || paints[paints.count - 1].flow == .syrup && part > 0.08 && paints.count > 1
        iceKind = recipe.ice
        garnish = recipe.garnish.filter { $0 != .saltRim && $0 != .sugarRim }
        foams = recipe.look.foam && !rest.isOpaque
        bubbles = recipe.look.bubbles && !rest.isOpaque
        rowsTaken = rest.colours.map { PourGlass.depth($0) * 0.92 }
        ice = rest.ice(recipe.ice, cut: cut, levels: levels)
        // Where every one of them is found in the picture at its own height, all of them are layers; else only the last.
        let rows = rest.colours, tops = [0] + marks
        func apart(_ a: RGB, _ b: RGB) -> Double { abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) }
        let stacked = band != nil && paints.indices.allSatisfy { apart(paints[$0].color, rows[min(rows.count - 1, max(0, Int((1 - (tops[$0] + tops[$0 + 1]) / 2) * Double(rows.count))))]) < 0.8 }
        let last = paints.count - 1, side = band?.side ?? 0, ownFlow = paints.map(\.flow)
        floats = paints.indices.map { $0 > 0 && !ownFlow[$0].drops && (stacked || $0 == last && side > 0) }
    }

    var rim: (x: Double, y: Double, rx: Double, ry: Double) { (rest.rim[0], rest.rim[1], rest.rim[2], rest.rim[3]) }
    /// Metal, wood or china: what is in it is seen only from above, and its own colour climbs with the drink instead.
    var isOpaque: Bool { rest.isOpaque }
    /// It frosts over as it fills.
    var isCold: Bool { iceKind != .none && iceKind != .hot }
    /// What is laid on top is let down gently.
    func flow(of index: Int) -> PourFlow { floats[index] ? .float : paints[index].flow }
    /// The layer going in at this point, or the last one, and the row it lies on.
    func float(at poured: Double) -> (row: Double, color: RGB)? {
        let i = index(at: poured)
        guard floats[i] else { return nil }
        return (level(marks[i - 1]), i == paints.count - 1 ? band?.color ?? paints[i].color : paints[i].color)
    }

    /// What a paint leaves on the sheet. Thinned with water a black coffee is not grey but the warm brown it was all along,
    /// and water itself dries to a cool edge.
    static func stain(_ paint: Paint) -> RGB {
        let c = paint.color
        guard !paint.isClear else { return RGB(r: 0.70 * c.r, g: 0.80 * c.g, b: 0.82 * c.b) }
        let depth = [c.r, c.g, c.b].map { -log(max($0, 0.02)) }, mean = depth.reduce(0, +) / 3
        let dark = min(1, max(0, (mean - 0.9) / 0.9)), grey = min(1, max(0, 1 - (depth.max()! - depth.min()!) / max(mean, 0.01) / 0.45))
        let sepia = [0.58, 1.04, 1.38]
        let brown = depth.indices.map { i in
            let own = max(0.05, mean + (depth[i] - mean) * 1.5)
            return exp(-(own + (mean * sepia[i] - own) * grey))
        }
        return RGB(r: c.r * 0.9 + 0.1, g: c.g * 0.9 + 0.1, b: c.b * 0.9 + 0.1).mix(RGB(r: brown[0], g: brown[1], b: brown[2]), dark)
    }

    /// How far the drink has come round to the picture of it.
    func finish(_ poured: Double) -> Double {
        let t = min(1, max(0, (poured - 0.35) / 0.65))
        return t * t * (3 - 2 * t)
    }

    func level(_ poured: Double) -> Double {
        let at = min(1, max(0, poured)) * Double(levels.count - 1), i = min(levels.count - 2, Int(at))
        return levels[i] + (levels[i + 1] - levels[i]) * (at - Double(i))
    }

    /// How high the surface stands, 0 at the bottom and 1 when full.
    func height(_ poured: Double) -> Double {
        guard let floor = levels.first, let top = levels.last, floor > top else { return poured }
        return (floor - level(poured)) / (floor - top)
    }

    /// The paint going in at this point.
    func index(at poured: Double) -> Int { marks.firstIndex { poured < $0 - 1e-6 } ?? marks.count - 1 }

    /// How much of paint `index` is in the glass.
    public func share(of index: Int, poured: Double) -> Double {
        guard marks.indices.contains(index) else { return 0 }
        let start = index == 0 ? 0 : marks[index - 1]
        return min(1, max(0, (poured - start) / max(marks[index] - start, 1e-6)))
    }

    /// What is in the glass so far, stirred, coming round to the finished drink as the last of it goes in.
    func mixture(_ poured: Double) -> RGB {
        var taken = SIMD3<Double>(), sum = 0.0
        for (index, paint) in paints.enumerated() where !isLayered || index < paints.count - 1 {
            let part = paint.volume * share(of: index, poured: poured)
            taken += PourGlass.takes(paint.color) * part
            sum += part
        }
        guard sum > 0 else { return RGB(r: 1, g: 1, b: 1) }
        let mixed = RGB(r: exp(-taken.x / sum), g: exp(-taken.y / sum), b: exp(-taken.z / sum))
        guard !isLayered else { return mixed }
        let t = min(1, max(0, (poured - 0.4) / 0.6))
        return mixed.mix(finished, t * t * (3 - 2 * t) * 0.75)
    }
}
