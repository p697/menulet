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

    public let id: String
    /// The picture it comes to. An edited recipe keeps its id and gets another one.
    public let print: String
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
    /// How full the glass is where one layer ends in the picture, for how much of the drink is in it by then.
    private let steps: [(poured: Double, filled: Double)]
    /// Where the last paint goes down into the rest in swirls: from how much of the drink on. No layer lies still in these.
    private let meeting: Double?
    /// While this much goes in, what is in the glass comes round to the picture of it.
    private let coming: ClosedRange<Double>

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
        self.print = print ?? recipe.id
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
        // Water leaves no mark worth drawing: beside the glass it is only a smudge.
        washes = zip(paints, marks).map { Wash(mark: $1, color: Self.stain($0), strength: $0.isClear ? 0 : 1) }
        let look = recipe.look.colors.map(RGB.init(hex:))
        func chroma(_ c: RGB) -> Double { max(c.r, c.g, c.b) - min(c.r, c.g, c.b) }
        signature = look.max { chroma($0) < chroma($1) } ?? RGB(hex: "#E2C79A")
        drop = (look.first ?? signature).mix(look.last ?? signature, 0.4)
        let share = 1 / Double(max(look.count, 1))
        finished = look.reduce(RGB(r: 0, g: 0, b: 0)) { RGB(r: $0.r + $1.r * share, g: $0.g + $1.g * share, b: $0.b + $1.b * share) }
        iceKind = recipe.ice
        garnish = recipe.garnish.filter { $0 != .saltRim && $0 != .sugarRim }
        foams = recipe.look.foam && !rest.isOpaque
        bubbles = recipe.look.bubbles && !rest.isOpaque
        rowsTaken = rest.colours.map { PourGlass.depth($0) * 0.92 }
        ice = rest.ice(recipe.ice, cut: cut, levels: levels)
        let last = paints.count - 1, part = paints[last].volume / total, flows = paints.map(\.flow), tops = [0] + marks
        // What is in the glass before the last one, and after it, against the picture's own colours.
        let taken = rest.colours.map(PourGlass.depth)
        func apart(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { let d = simd_abs(PaintDrink.light(a) - PaintDrink.light(b)); return d.sum() }
        func stirred(_ range: Range<Int>) -> SIMD3<Double> {
            range.reduce(SIMD3()) { $0 + PourGlass.takes(paints[$1].color) * paints[$1].volume } / max(1e-6, range.reduce(0) { $0 + paints[$1].volume })
        }
        // A last splash is too little to lie as a layer of its own; the drink comes round to its picture as any other does.
        let isLaid = recipe.look.layered && paints.count > 1 && part > 0.06 && !rest.isOpaque && rest.apart == nil
        let sinks = !isLaid && last > 0 && flows[last] == .syrup && part > 0.08
        // Every paint a stripe of its own, where the picture has them all; else the last one over the rest.
        let single = paints.indices.map { stirred($0..<$0 + 1) }, pair = isLaid ? Self.stripes([stirred(0..<last), single[last]], in: taken, apart) : (ends: [], far: 0)
        let each = isLaid && last > 1 && !flows.contains { $0.drops } ? Self.stripes(single, in: taken, apart) : (ends: [], far: .infinity)
        let isStacked = each.far < min(0.55, pair.far), isStriped = isLaid && (isStacked || pair.far < 0.5)
        // Neither one nor the other: the picture shows how they run into each other.
        meeting = isLaid && !isStriped ? tops[last] : nil
        let floating = paints.indices.map { isStriped && $0 > 0 && (isStacked || $0 == last) }
        floats = floating
        isLayered = isLaid || sinks
        let top = (cut.profile.first?[0] ?? 20) / 100, low = (cut.profile.last?[0] ?? 80) / 100, levels = levels
        let ends = isStacked ? each.ends : pair.ends, at = isStacked ? Array(marks.dropLast()) : [tops[last]]
        steps = isStriped ? [(0, 0)] + zip(at, ends).map { poured, end in
            // The surface stands there once as much of the drink is in as fills the glass so far.
            let row = top + (low - top) * end, k = levels.firstIndex { $0 <= row } ?? levels.count - 1
            return (poured, min(0.97, max(0.03, Double(k) / Double(levels.count - 1))))
        } + [(1, 1)] : []
        // It starts to look like itself with the paint that brings it nearest to its colours: a clear spirit is clear until then.
        let lower = isLaid ? (isStacked ? 0..<1 : 0..<last) : sinks ? last..<last + 1 : 0..<last + 1, until = marks[lower.upperBound - 1]
        let aim = taken.isEmpty ? SIMD3() : (isLaid ? taken.suffix(max(1, taken.count / 3)) : taken[...]).reduce(SIMD3(), +) / Double(isLaid ? max(1, taken.count / 3) : taken.count)
        var from = tops[lower.lowerBound], gain = 0.04
        if !sinks {
            var before = apart(SIMD3(), aim)
            for k in lower {
                let after = apart(stirred(lower.lowerBound..<k + 1), aim)
                if before - after > gain { gain = before - after; from = tops[k] }
                before = after
            }
        }
        // Never all at once at the very end.
        coming = max(0, min(from, until - 0.30 * until))...until
    }

    /// What is left of white light.
    private static func light(_ taken: SIMD3<Double>) -> SIMD3<Double> { SIMD3(exp(-taken.x), exp(-taken.y), exp(-taken.z)) }

    /// Where the stripes of a drink, given from the bottom up, end in its picture, 0 at the surface and 1 at the bottom, and how far
    /// off their colours are at the worst.
    private static func stripes(_ paints: [SIMD3<Double>], in rows: [SIMD3<Double>], _ apart: (SIMD3<Double>, SIMD3<Double>) -> Double) -> (ends: [Double], far: Double) {
        let count = paints.count, tall = rows.count
        guard count > 1, tall >= count else { return ([], .infinity) }
        // cost[k][n]: the lowest n rows shared among the first k + 1 paints.
        let up = Array(rows.reversed())
        var cost = [[Double]](repeating: .init(repeating: .infinity, count: tall + 1), count: count), cuts = [[Int]](repeating: .init(repeating: 0, count: tall + 1), count: count)
        for k in 0..<count {
            for n in k + 1...tall - (count - 1 - k) {
                for from in k == 0 ? 0...0 : k...n - 1 {
                    let own = up[from..<n].reduce(0) { $0 + apart($1, paints[k]) }, all = own + (k == 0 ? 0 : cost[k - 1][from])
                    if all < cost[k][n] { cost[k][n] = all; cuts[k][n] = from }
                }
            }
        }
        var ends: [Double] = [], n = tall, far = 0.0
        for k in stride(from: count - 1, through: 0, by: -1) {
            let from = cuts[k][n]
            far = max(far, up[from..<n].reduce(0) { $0 + apart($1, paints[k]) } / Double(n - from))
            if k > 0 { ends.insert(1 - (Double(from) - 0.5) / Double(tall - 1), at: 0) }
            n = from
        }
        return (ends, far)
    }

    var rim: (x: Double, y: Double, rx: Double, ry: Double) { (rest.rim[0], rest.rim[1], rest.rim[2], rest.rim[3]) }
    /// Metal, wood or china: what is in it is seen only from above, and its own colour climbs with the drink instead.
    var isOpaque: Bool { rest.isOpaque }
    /// It frosts over as it fills.
    var isCold: Bool { iceKind != .none && iceKind != .hot }
    /// What is laid on top is let down gently.
    func flow(of index: Int) -> PourFlow { floats[index] ? .float : paints[index].flow }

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

    /// How far the drink has come round to the picture of it. A stripe is that from the first drop: it goes in where the picture has it.
    func finish(_ poured: Double) -> Double {
        // Two glasses have each their own from the first drop.
        guard rest.apart == nil else { return 1 }
        let t = min(1, max(0, (poured - coming.lowerBound) / max(1e-3, coming.upperBound - coming.lowerBound)))
        return t * t * (3 - 2 * t)
    }
    /// 0–1: how far the last paint has come down into the rest, where the two run into each other; nil where they do not.
    func met(_ poured: Double) -> Double? { meeting.map { min(1, max(0, (poured - $0) / max(1e-3, 1 - $0))) } }
    /// 0–1: how much the surface is that of the finished drink. Before the top layer goes in it is the surface of what lies below.
    func lidded(_ poured: Double) -> Double {
        guard isLayered, marks.count > 1 else { return 1 }
        let from = marks[marks.count - 2], t = min(1, max(0, (poured - from) / max(1e-3, (1 - from) * 0.4)))
        return t * t * (3 - 2 * t)
    }
    /// Which of two glasses is being filled.
    func side(at poured: Double) -> Int { rest.apart != nil && poured >= marks[0] - 1e-9 ? 1 : 0 }
    /// The height of the drink in each of the two; out of sight as long as there is none.
    func sides(_ poured: Double) -> (Double, Double) {
        let first = marks[0]
        return (level(min(1, poured / first)), poured <= first ? 1.2 : level((poured - first) / max(1e-3, 1 - first)))
    }
    /// The one going in now lies on the ones before.
    func isFloating(at poured: Double) -> Bool { floats[index(at: poured)] }

    func level(_ poured: Double) -> Double {
        var filled = min(1, max(0, poured))
        if let next = steps.firstIndex(where: { $0.poured > filled }), next > 0 {
            let a = steps[next - 1], b = steps[next]
            filled = a.filled + (b.filled - a.filled) * (filled - a.poured) / max(1e-6, b.poured - a.poured)
        }
        let at = filled * Double(levels.count - 1), i = min(levels.count - 2, Int(at))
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
