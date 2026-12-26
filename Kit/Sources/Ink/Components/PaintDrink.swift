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

    struct Wash { let x, y, radius, density: Double; let color: RGB }
    /// A layer that keeps to itself: the last paint on top, or sunk to the bottom.
    struct Band { let row: Double; let side: Double; let color: RGB }

    public let id: String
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
        PaintDrink(recipe, catalog: catalog, cut: PaintCut(cx: 50, foot: 90, top: 10, left: 20, right: 80, profile: [[20, 20, 50, 0.2], [80, 20, 50, 0.2]]))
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
        let whole = min(8, max(5, 3.5 + 0.8 * Double(paints.count)))
        beats = paints.map { max(0.55, whole * $0.volume / total) }
        levels = cut.levels()
        let bySize = paints.indices.sorted { paints[$0].volume > paints[$1].volume }
        // The largest wash leans out to one side, low or high as the drink has it; the rest gather around its edge and
        // leave the other side of the sheet bare. Every drink has its own arrangement, and always the same one.
        var seed = recipe.id.unicodeScalars.reduce(UInt64(7)) { ($0 &* 31) &+ UInt64($1.value) }
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 40) / Double(1 << 24)
        }
        let side = random() < 0.5 ? -1.0 : 1.0, tilt = (random() - 0.5) * 0.9, way = random() < 0.5 ? -1.0 : 1.0
        let turns = [0, 0.95, -0.85, 1.75, 2.5, -1.6]
        let jitter = paints.map { _ in (random(), random()) }
        washes = paints.enumerated().map { index, paint in
            let rank = bySize.firstIndex(of: index) ?? 0, part = (paint.volume / total).squareRoot()
            let angle = tilt + way * turns[rank % 6] + (jitter[index].0 - 0.5) * 0.35
            let out = rank == 0 ? 0.30 : 0.27 + 0.07 * jitter[index].1
            // Three washes at most, and only of what there is enough of; a dash or a leaf is a splash further out.
            guard rank < 3, paint.volume / total >= 0.05 else {
                // Beside the glass, never on it: behind a clear stem it would shine through.
                let lean = cos(angle) < 0 ? min(cos(angle), -0.72) : max(cos(angle), 0.72)
                return Wash(x: cut.cx / 100 + side * lean * 0.42, y: 0.44 + sin(angle) * 0.34,
                            radius: paint.isClear ? 0 : 0.004 + 0.005 * jitter[index].1, density: 0.8, color: Self.stain(paint))
            }
            return Wash(x: cut.cx / 100 + side * cos(angle) * out, y: 0.47 + sin(angle) * out * 0.78,
                        radius: rank == 0 ? 0.09 + 0.15 * part : 0.035 + 0.14 * part, density: paint.isClear ? -0.8 : 0.85, color: Self.stain(paint))
        }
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

    /// How far the drink has come round to the picture of it. One with a layer to come is itself before that goes in.
    func finish(_ poured: Double) -> Double {
        let t = min(1, max(0, (poured / (band == nil ? 1 : max(marks[marks.count - 2], 0.5)) - 0.35) / 0.65))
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
