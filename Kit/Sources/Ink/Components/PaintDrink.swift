import Catalog
import Foundation

/// A drink as paint: what goes in, in which colour, and where it ends up in the glass.
public struct PaintDrink: Identifiable, Sendable {
    public struct Paint: Sendable {
        public let item: RecipeItem
        public let color: RGB
        /// Millilitres, or a token amount for a leaf or a pinch.
        public let volume: Double
        /// Pours almost without colour, so it leaves a water mark.
        public var isClear: Bool { min(color.r, color.g, color.b) > 0.82 }
    }

    struct Wash { let x, y, radius, density: Double }
    /// A layer that keeps to itself: the last paint on top, or sunk to the bottom.
    struct Band { let row: Double; let side: Double; let color: RGB }

    public let id: String
    public let paints: [Paint]
    /// How full the glass is once each paint is in.
    let marks: [Double]
    let cut: PaintCut
    let levels: [Double]
    let washes: [Wash]
    /// The colour the drink is known by: its shadow, and the light around it at night.
    let signature: RGB
    private let finished: RGB
    let band: Band?

    @MainActor private static var mixed: [String: PaintDrink] = [:]

    /// The same drink for every page that asks. An edited recipe has no print, so its id never answers for another.
    @MainActor public static func of(_ recipe: Recipe, catalog: Catalog) -> PaintDrink? {
        guard FolioPlate.original(for: recipe) != nil else { return nil }
        if let drink = mixed[recipe.id] { return drink }
        let drink = PaintDrink(recipe, catalog: catalog)
        mixed[recipe.id] = drink
        return drink
    }

    /// Nil where there is no original print to paint.
    public init?(_ recipe: Recipe, catalog: Catalog) {
        guard FolioPlate.original(for: recipe) != nil, let cut = PaintCut.all[recipe.id] else { return nil }
        self.init(recipe, catalog: catalog, cut: cut)
    }

    /// A drink with no print of its own still has its strokes.
    public static func sketch(_ recipe: Recipe, catalog: Catalog) -> PaintDrink? {
        PaintDrink(recipe, catalog: catalog, cut: PaintCut(cx: 50, k: 0.2, foot: 90, top: 10, left: 20, right: 80, profile: [[20, 20], [80, 20]]))
    }

    /// Which stroke belongs to each line, leaving out what is optional.
    public static func positions(of items: [RecipeItem], in drink: PaintDrink) -> [Int: Int] {
        let poured = items.indices.filter { !items[$0].optional }
        guard poured.count == drink.paints.count else { return [:] }
        return Dictionary(uniqueKeysWithValues: poured.enumerated().map { ($1, $0) })
    }

    private init?(_ recipe: Recipe, catalog: Catalog, cut: PaintCut) {
        let paints = recipe.items.filter { !$0.optional }.map { item in
            Paint(item: item, color: RGB(hex: catalog[item.ingredient]?.color ?? "#EBF2F2"), volume: max(1.2, item.amount.millilitres ?? 0))
        }
        guard !paints.isEmpty else { return nil }
        self.id = recipe.id
        self.paints = paints
        self.cut = cut
        let total = paints.reduce(0) { $0 + $1.volume }
        var filled = 0.0
        marks = paints.map { filled += $0.volume; return min(1, filled / total) }
        levels = cut.levels()
        let bySize = paints.indices.sorted { paints[$0].volume > paints[$1].volume }
        let angles = [2.75, -0.35, -2.35, 0.75, -1.2, 1.9]
        washes = paints.enumerated().map { index, paint in
            let angle = angles[(bySize.firstIndex(of: index) ?? 0) % 6]
            return Wash(x: cut.cx / 100 + cos(angle) * 0.265, y: 0.47 + sin(angle) * 0.17,
                        radius: 0.075 + 0.235 * (paint.volume / total).squareRoot(), density: paint.isClear ? 0.42 : 0.80)
        }
        let look = recipe.look.colors.map(RGB.init(hex:))
        func chroma(_ c: RGB) -> Double { max(c.r, c.g, c.b) - min(c.r, c.g, c.b) }
        signature = look.max { chroma($0) < chroma($1) } ?? RGB(hex: "#E2C79A")
        let share = 1 / Double(max(look.count, 1))
        finished = look.reduce(RGB(r: 0, g: 0, b: 0)) { RGB(r: $0.r + $1.r * share, g: $0.g + $1.g * share, b: $0.b + $1.b * share) }
        func distance(_ a: RGB, _ b: RGB) -> Double { abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) }
        if recipe.look.layered, paints.count > 1, let low = look.first, let high = look.last, look.count > 1 {
            let last = paints[paints.count - 1], part = last.volume / total
            let floats = distance(last.color, high) <= distance(last.color, low)
            let row = levels[Int(Double(levels.count - 1) * (floats ? 1 - part : part))]
            band = Band(row: row, side: floats ? 1 : -1, color: floats ? high : low)
        } else { band = nil }
    }

    func level(_ poured: Double) -> Double {
        let at = min(1, max(0, poured)) * Double(levels.count - 1), i = min(levels.count - 2, Int(at))
        return levels[i] + (levels[i + 1] - levels[i]) * (at - Double(i))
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
        var r = 0.0, g = 0.0, b = 0.0, sum = 0.0
        for (index, paint) in paints.enumerated() where band == nil || index < paints.count - 1 {
            let part = paint.volume * share(of: index, poured: poured)
            r += part * log(max(paint.color.r, 0.02)); g += part * log(max(paint.color.g, 0.02)); b += part * log(max(paint.color.b, 0.02))
            sum += part
        }
        guard sum > 0 else { return RGB(r: 1, g: 1, b: 1) }
        let mixed = RGB(r: exp(r / sum), g: exp(g / sum), b: exp(b / sum))
        guard band == nil else { return mixed }
        let t = min(1, max(0, (poured - 0.4) / 0.6))
        return mixed.mix(finished, t * t * (3 - 2 * t) * 0.75)
    }
}
