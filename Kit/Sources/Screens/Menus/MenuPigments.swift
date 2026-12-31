import Catalog
import CryptoKit
import Engine
import Ink
import SwiftUI
import Synchronization

/// What the printing needs to know about one drink.
struct PrintDrink: Sendable, Hashable {
    let id: String, plate: String?, colors: [RGB], name: String, upright: Bool, glass: Glassware, ice: Ice, seed: Int
    /// For a drink without a print: what the counter needs to make its still.
    let spec: DrinkSpec?

    init(_ entry: MenuEntry) {
        id = entry.recipe.id
        plate = FolioPlate.original(for: entry.recipe)
        spec = plate == nil ? DrinkSpec(entry.recipe) : nil
        let looks = entry.recipe.look.colors.map { RGB(hex: $0) }
        colors = looks.isEmpty ? [RGB(hex: entry.wash)] : looks
        name = entry.name
        upright = entry.upright && !entry.needsKey
        glass = entry.recipe.glass
        ice = entry.recipe.ice
        seed = Int(entry.seed % 1_000_003)
    }

    /// How wide the name runs, in its own type size.
    var ems: Double {
        name.unicodeScalars.reduce(0.0) { sum, letter in
            sum + (letter.value >= 0x2E80 ? 1.03 : letter == " " ? 0.25 : letter.properties.isUppercase ? 0.66 : 0.50)
        }
    }
    var latin: Bool { !name.unicodeScalars.contains { $0.value >= 0x2E80 } }
}

/// A printed sheet: the paint, and where the names and glasses go on it. Everything is measured in page widths.
struct MenuPrint: Sendable {
    struct Mark: Sendable {
        let drink: Int
        var center: CGPoint, size: CGSize, type: Double
        var angle = 0.0
        var color = RGB(hex: "#13211D")
    }
    var sheet: PigmentPress.Sheet?
    var marks: [Mark] = []
    /// The square each glass's print fills.
    var plates: [CGRect] = []
    /// What a drink has to itself where there is neither a glass nor a name to say so: its band of the sky, its drop.
    var grounds: [Int: CGRect] = [:]
    /// Whose those are, on a sheet that has not a glass for every drink.
    var chosen: [Int]?
    var horizon = 0.0
    /// How much of the sheet hangs over either side of the page, in page widths.
    var spare = 0.0
    /// Laid out, and not painted yet.
    var bare = false
    /// Whether every drink came with its own picture. A sheet with a stand-in on it is not kept.
    var whole = true
}

/// The paintings of `MenuCompositionScene`, laid by `PigmentPress`. The composition follows the drinks themselves, so the
/// same evening always prints the same sheet.
enum MenuPigments {
    static let paper = RGB(hex: "#FAF6EB"), ink = RGB(hex: "#13211D"), milk = RGB(hex: "#FFFBF1")

    // MARK: Colour

    /// A drink that is almost clear still gets a colour: what little hue it has, turned up, like shadows on snow.
    static func pigment(_ color: RGB) -> RGB {
        let own = DrinkVoice(color)
        if own.pale { return DrinkVoice(min(own.light, 0.90 - own.strength), min(0.1, 0.045 + own.strength), own.painted).rgb }
        return own.light > 0.86 ? DrinkVoice(0.85, own.strength * 1.45, own.hue).rgb : color
    }

    /// Dark browns let some warmth through, or they dry like mud.
    private static func warm(_ color: RGB, light: Bool) -> RGB {
        let c = color.lab, hue = atan2(c.z, c.y) * 57.3, chroma = hypot(c.y, c.z)
        guard c.x < 0.62, hue > 34, hue < 100, chroma < 0.15 else { return color }
        let w = min(1, (0.68 - c.x) / 0.12) * 0.8
        return RGB(lab: light ? [c.x + 0.09 * w, c.y + 0.055 * w, c.z + 0.032 * w] : [c.x + 0.01 * w, c.y + 0.062 * w, c.z + 0.004 * w])
    }

    private static func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    // MARK: 晚霞

    private struct Band { let drink: Int; let high: RGB, low: RGB, middle: SIMD3<Double>; let hue: Double, clear: Bool, cool: Bool }

    /// Clear and blue drinks go up into the sky, warm ones come down to the horizon, and the darkest cool ones are the sea.
    private static func arrange(_ drinks: [PrintDrink]) -> (bands: [Band], sea: Int) {
        var sky = drinks.enumerated().map { index, drink -> Band in
            let low = pigment(drink.colors[0]), high = pigment(drink.colors[drink.colors.count - 1]), m = (low.lab + high.lab) / 2
            let chroma = hypot(m.y, m.z)
            var hue = atan2(m.z, m.y) * 57.3
            if hue < -65 { hue += 360 }
            return Band(drink: index, high: high, low: low, middle: m, hue: hue, clear: DrinkVoice(drink.colors[0]).pale, cool: chroma >= 0.026 && hue > 125)
        }
        let n = sky.count
        guard n > 1 else { return (sky, 0) }
        let wanted = n < 3 ? 1 : max(1, Int((Double(n) * 0.27).rounded()))
        func blue(_ band: Band) -> Bool { band.cool && band.hue > 150 && band.hue < 275 }
        var sea = Array(sky.filter(blue).sorted { $0.middle.x < $1.middle.x }.prefix(wanted))
        sky.removeAll { band in sea.contains { $0.drink == band.drink } }
        while sea.count < wanted, let next = sky.min(by: { $0.middle.x < $1.middle.x }) {
            sea.append(next)
            sky.removeAll { $0.drink == next.drink }
        }
        func key(_ band: Band) -> Double { band.cool && band.hue > 150 ? -300 : band.clear ? band.hue - 200 : band.hue + (band.middle.x - 0.5) * 70 }
        return (sky.sorted { key($0) < key($1) } + sea.sorted { $0.middle.x > $1.middle.x }, sea.count)
    }

    /// As many bands as the shader has room for (`Dusk`).
    private static let bands = 36

    private static func dusk(_ drinks: [PrintDrink], _ shape: Shape) -> MenuPrint {
        let full = shape.height, edge = full * 0.945, high = edge + 0.02, n = min(shape.crowd ? Self.bands : 16, drinks.count)
        let (bands, sea) = arrange(Array(drinks.prefix(n)))
        var dice = PigmentDice(shape.seed % 9999)
        /// In a month every band has its lot from its own drink, so another one slips in between and leaves the rest as they were.
        func lot(_ band: Int, _ which: Int) -> Double {
            guard shape.crowd else { return dice.next() }
            var own = PigmentDice(drinks[bands[band].drink].seed + which * 7919)
            return own.next()
        }
        let seed = Double(shape.seed % 997) / 97, top = 0.135, sky = n - sea
        let press = n > 10 ? 0.42 : n > 6 ? 0.7 : 1
        let weights = bands.indices.map { i -> Double in
            let t = i < sky ? (sky > 1 ? Double(i) / Double(sky - 1) : 0) : (sea > 1 ? Double(i - sky) / Double(sea - 1) : 0.5)
            return pow((i < sky ? 1.42 - 0.72 * t : 0.8 + 0.5 * t) * (0.84 + lot(i, 0) * 0.34), press)
        }
        let total = weights.reduce(0, +)
        var b = [top]
        for weight in weights { b.append(b[b.count - 1] + weight / total * (edge - top)) }
        let horizon = n == 1 ? top + (edge - top) * 0.72 : b[sky]

        let left = 0.064
        var marks: [MenuPrint.Mark] = [], twoTone: [Bool] = [], red: [Bool] = []
        for (i, band) in bands.enumerated() {
            let drink = drinks[band.drink], height = b[i + 1] - b[i], length = max(1, drink.ems)
            let size = max(0.045, min(drink.latin ? min(0.16, height * 0.56) : min(0.12, height * 0.42), (1 - left * 2) / length))
            let low = band.low.lab, high = band.high.lab, d = low - high, hue = atan2(low.z, low.y) * 57.3
            let two = n > 1 && sqrt(d.x * d.x + d.y * d.y + d.z * d.z) > 0.16
            twoTone.append(two)
            red.append(hypot(low.y, low.z) > 0.13 && hue > -25 && hue < 41 && low.x < 0.63)
            let width = min(1 - left * 2, length * size)
            marks.append(.init(drink: band.drink,
                               center: CGPoint(x: shape.mirrored ? 1 - left - width / 2 : left + width / 2, y: n == 1 ? top + height * 0.13 : b[i] + height * (two ? 0.63 : 0.53)),
                               size: CGSize(width: width, height: height * 0.72), type: size))
        }
        let grounds = shape.nameless ? Dictionary(uniqueKeysWithValues: bands.indices.map { (bands[$0].drink, CGRect(x: 0, y: b[$0], width: 1, height: b[$0 + 1] - b[$0])) }) : [:]
        if shape.nameless { marks = [] }
        // Two colours that would turn to mud keep a line of dry paper between them.
        var overlap = [Double](repeating: 0, count: Self.bands + 1), tilt = overlap
        for i in 1..<max(2, n) where i < n {
            let p = bands[i - 1].middle, q = bands[i].middle, sum = hypot(p.y, p.z) + hypot(q.y, q.z), both = hypot(p.y + q.y, p.z + q.z) / 2
            overlap[i] = 0.14 - 0.15 * min(1, (sum > 0 ? 1 - both / (sum / 2) : 0) * 1.6)
        }
        let sun = [0.6 + dice.next() * 0.2, horizon - 0.05]
        for i in 1..<max(2, n) where i < n && abs(b[i] - horizon) > 1e-4 {
            let up = shape.crowd ? lot(i, 1) < 0.5 : i % 2 == 1
            tilt[i] = (up ? 1 : -1) * (n < 4 ? 0.35 : 0.62 + lot(i, 2) * 0.5) * min(b[i] - b[i - 1], b[i + 1] - b[i], 0.16) * (!shape.crowd && i % 5 == 4 ? -0.6 : 1)
        }
        var bloom: [Double] = []
        for i in 0..<2 {
            let x = 0.55 + dice.next() * 0.5, y = (0.08 + (Double(i) + dice.next()) / 2 * 0.8) * edge
            bloom += [x, y, 0.1 + dice.next() * 0.12, dice.next() * 9]
        }

        var gain = [Double](repeating: 1, count: Self.bands), tone = [Double](repeating: 0, count: 16)
        let calm: [Double] = marks.flatMap { mark -> [Double] in [Double(mark.center.x), Double(mark.center.y), Double(mark.size.width) / 2, mark.type * 0.36] }
        let flow = 0.0011 * min(1, 0.22 + 0.78 * (edge / Double(n)) / 0.17)
        func paint(_ width: Int) -> PigmentPress.Sheet? {
            var page: [Double] = [high, seed, horizon, Double(n), edge, full, shape.press.sides, shape.press.head]
            page += padded(calm, 64) + tone
            let two = twoTone.map { $0 ? 1.0 : 0 }, single = n == 1 ? 1.0 : 0
            let highs: [Double] = bands.flatMap { [$0.high.r, $0.high.g, $0.high.b] }, lows: [Double] = bands.flatMap { [$0.low.r, $0.low.g, $0.low.b] }
            var rest: [Double] = padded(b, Self.bands + 1) + overlap + tilt
            rest += padded(two, Self.bands) + gain
            rest += padded(highs, Self.bands * 3) + padded(lows, Self.bands * 3)
            rest += padded(bloom, 24) + sun + [single]
            return PigmentPress.shared?.wash(.dusk(flow: Float(flow)), (page + rest).map(Float.init), ground: shape.ground, width: width)
        }
        // Names are read off the paint itself: measure what lies under each one, then give that band a little more or less water.
        let dark = ink.relativeLuminance, light = milk.relativeLuminance, paper = shape.under
        func area(_ mark: MenuPrint.Mark) -> CGRect {
            CGRect(x: mark.center.x - mark.size.width / 2, y: mark.center.y - mark.type * 0.46, width: mark.size.width, height: mark.type * 0.92)
        }
        var pale = bands.indices.map { red[$0] || bands[$0].middle.x < 0.55 }
        if var proof = paint(260) {
            pale = marks.indices.map { red[$0] || proof.light(under: area(marks[$0]), on: paper).middle < 0.25 }
            for step in 0..<10 {
                var weak = false
                for i in marks.indices {
                    let under = proof.light(under: area(marks[i]), on: paper), c = pale[i] ? contrast(light, under.high) : contrast(dark, under.low)
                    guard c < 4.6 else { continue }
                    weak = true
                    if step < 4 { gain[i] *= pale[i] ? 1.12 : 0.9 } else { tone[i] = max(-0.62, min(0.9, tone[i] + (pale[i] ? 0.2 : -0.16))) }
                }
                guard weak, let next = paint(260) else { break }
                proof = next
            }
        }
        for i in marks.indices { marks[i].color = pale[i] ? milk : ink }
        return MenuPrint(sheet: paint(shape.width), marks: marks, grounds: grounds, horizon: horizon)
    }

    // MARK: 试色

    private struct Drop { var x: Double, y: Double, r: Double, drink: Int, crowd = 0.0 }
    private struct Label { var box: CGRect, drink: Int, own: Double }
    /// One large drop, a few middling ones, and the rest off the tip of the brush. The second row says how many others each may touch.
    private static let radii = [1, 0.56, 0.38, 0.47, 0.27, 0.36, 0.2, 0.31, 0.17, 0.27, 0.15, 0.23, 0.135, 0.2, 0.125, 0.17,
                                0.26, 0.12, 0.3, 0.15, 0.21, 0.11, 0.25, 0.17, 0.13, 0.28, 0.115, 0.19, 0.14, 0.23, 0.12, 0.27, 0.16, 0.11, 0.2]
    private static let touching = [0, 1, 2, 0, 1, 0, 1, 0, 1, 1, 0, 2, 0, 1, 0, 1, 1, 2, 0, 1, 1, 2, 0, 1, 0, 1, 2, 1, 0, 1, 1, 0, 2, 1, 1]

    /// Distance from a drop's middle to a name.
    private static func reach(_ box: CGRect, _ x: Double, _ y: Double) -> Double {
        hypot(max(box.minX, min(x, box.maxX)) - x, max(box.minY, min(y, box.maxY)) - y)
    }

    /// Large drops fall first and small ones look for room; names are only written on clean paper, beside their own drop.
    private static func place(_ sizes: [(r: Double, w: Double, h: Double)], height H: Double, safe: Double, seed: Int, named: Int = .max) -> ([Drop], [Label])? {
        var k = 1.0
        while k > 0.5 {
            for turn in 0..<4 {
                var dice = PigmentDice(seed + turn * 131 + Int((k * 1000).rounded())), drops: [Drop] = [], labels: [Label] = []
                for (i, item) in sizes.enumerated() {
                    let R = item.r * k
                    var best: (Drop, CGRect)?, top = -1e9
                    for c in 0..<(i == 0 ? 160 : 700) {
                        var x: Double, y: Double
                        if i == 0 {
                            x = sizes.count == 1 ? 0.62 + dice.next() * 0.12 : 0.66 + dice.next() * 0.3
                            if sizes.count > 1, seed % 3 == 1 { x = 1 - x }
                            y = sizes.count == 1 ? H * (0.3 + dice.next() * 0.06) : R * (0.55 + dice.next() * 0.45) + 0.05
                        } else if c % 3 != 0 {
                            let b = drops[Int(dice.next() * Double(drops.count))], a = dice.next() * 6.283, d = (b.r + R) * (0.93 + dice.next() * 0.12)
                            (x, y) = (b.x + cos(a) * d, b.y + sin(a) * d)
                        } else {
                            (x, y) = (dice.next() * 1.06 - 0.03, safe * 0.6 + dice.next() * (H - safe * 0.6))
                        }
                        if y > H - R * 1.2 - 0.02 || y < R * 0.3 || x < R * 0.45 || x > 1 - R * 0.35 { continue }
                        var score = 0.0, touch = 0, bad = false
                        for q in drops {
                            let d = hypot(q.x - x, q.y - y) / (q.r + R)
                            if d < 0.86 { bad = true; break }
                            if d < 1.05 {
                                touch += 1
                                if i > 1 { score -= (1 - min(1, abs(q.x - x) / (q.r + R) / 0.62)) * 0.9 + q.crowd * 0.45 }
                            } else if d < 1.3 { score -= 0.45 }
                        }
                        if bad || i < named && labels.contains(where: { reach($0.box, x, y) < R * 1.24 + 0.006 }) { continue }
                        let wanted = touching[i]
                        score += wanted > 0 ? (touch == wanted ? 1.2 : touch == 1 ? 0.8 : -0.5) : touch > 0 ? -1 : 0.6
                        let gap = R * 0.22 + 0.018
                        let spots = [(x + R + gap, y - item.h * 0.5 + (dice.next() - 0.5) * R), (x - R - gap - item.w, y - item.h * 0.5 + (dice.next() - 0.5) * R),
                                     (x - item.w * (0.3 + dice.next() * 0.4), y + R * 1.2 + 0.014), (x - item.w * (0.3 + dice.next() * 0.4), y - R * 1.2 - 0.014 - item.h)]
                        var label: CGRect?, liked = -1e9
                        for (m, (lx, ly)) in spots.enumerated() {
                            guard lx >= 0.055, lx + item.w <= 0.945, ly >= safe, ly + item.h <= H - 0.045 else { continue }
                            let box = CGRect(x: lx, y: ly, width: item.w, height: item.h), own = reach(box, x, y) - R
                            if own < R * 0.17 + 0.006 || drops.contains(where: { reach(box, $0.x, $0.y) < max($0.r * 1.2 + 0.006, own + 0.022 + $0.r) })
                                || labels.contains(where: { reach($0.box, x, y) - R < $0.own + 0.022 || $0.box.insetBy(dx: -0.02, dy: -0.012).intersects(box) }) { continue }
                            let value = [0.3, 0.12, 0.2, 0.05][m] + dice.next() * 0.25
                            if value > liked { (liked, label) = (value, box) }
                        }
                        guard let label = i < named ? label : .null else { continue }
                        if i < named { score += liked }
                        let room = drops.map { hypot($0.x - x, $0.y - y) - $0.r - R }.min() ?? 9
                        if wanted == 0 { score += min(room, 0.25) * 3 }
                        if i > 0 {
                            var sx = (x - 0.5) * R * R, sy = (y - H / 2) * R * R, weight = R * R
                            for q in drops { let a = q.r * q.r; sx += (q.x - 0.5) * a; sy += (q.y - H / 2) * a; weight += a }
                            score -= hypot(sx * 1.6, sy) / weight * 2.2
                        }
                        if score > top { (top, best) = (score, (Drop(x: x, y: y, r: R, drink: i), label)) }
                    }
                    guard let best else { break }
                    for q in drops.indices where hypot(drops[q].x - best.0.x, drops[q].y - best.0.y) < (drops[q].r + R) * 1.05 { drops[q].crowd += 1 }
                    drops.append(best.0)
                    if i < named { labels.append(Label(box: best.1, drink: i, own: reach(best.1, best.0.x, best.0.y) - R)) }
                }
                if drops.count == sizes.count { return (drops, labels) }
            }
            k *= 0.93
        }
        return nil
    }

    private static func swatch(_ drinks: [PrintDrink], _ shape: Shape) -> MenuPrint {
        let H = shape.height, n = min(shape.crowd ? radii.count : 16, drinks.count), safe = 0.15
        // A month keeps the size of its drops all through, so each new one falls on the paper the others left.
        let first = shape.crowd ? 0.3 : n == 1 ? 0.6 : n <= 3 ? 0.47 : n <= 5 ? 0.42 : n <= 9 ? 0.35 : 0.29
        var sizes = drinks.prefix(n).enumerated().map { i, drink -> (r: Double, w: Double, h: Double) in
            var size = i > 0 ? (n <= 5 ? 0.062 : n <= 9 && !shape.crowd ? 0.052 : 0.044) : n == 1 ? 0.115 : n <= 5 ? 0.088 : 0.066
            if drink.latin { size *= 1.1 }
            size = max(0.038, min(size, 0.62 / max(1, drink.ems)))
            return (first * radii[i], min(0.62, drink.ems * size), size * (drink.ems * size > 0.62 ? 2.1 : 1.12))
        }
        var found = place(sizes, height: H, safe: safe, seed: shape.seed % 9973, named: shape.crowd ? Crowd.named : .max)
        for _ in 0..<2 where found == nil {
            sizes = sizes.map { ($0.r * 0.74, $0.w * 0.84, $0.h * 0.84) }
            found = place(sizes, height: H, safe: safe, seed: shape.seed % 9973, named: shape.crowd ? Crowd.named : .max)
        }
        // Nothing fits a page of very long names: one column of drops, each with its name beside it.
        let (drops, labels) = found ?? {
            let step = (H - safe - 0.05) / Double(n), r = min(0.12, step * 0.38)
            let drops = (0..<n).map { Drop(x: 0.17, y: safe + step * (Double($0) + 0.5), r: r * ($0 % 2 == 0 ? 1 : 0.8), drink: $0) }
            return (drops, drops.map { Label(box: CGRect(x: 0.34, y: $0.y - step * 0.3, width: 0.58, height: step * 0.6), drink: $0.drink, own: 0) })
        }()

        var dice = PigmentDice(shape.seed % 7919)
        let seed = Double(shape.seed % 997) / 97
        let colors = drinks.prefix(n).map { drink in
            (high: warm(pigment(drink.colors[drink.colors.count - 1]), light: true), low: warm(pigment(drink.colors[0]), light: false))
        }
        func lot(_ drop: Int) -> PigmentDice { PigmentDice(shape.seed % 7919 + drop * 101) }
        let marks = shape.nameless ? [] : labels.map { label -> MenuPrint.Mark in
            if shape.crowd { dice = lot(label.drink) }
            let size = sizes[label.drink].h / (drinks[label.drink].ems * sizes[label.drink].h > 1.2 ? 2.1 : 1.12)
            return .init(drink: label.drink, center: CGPoint(x: label.box.midX, y: label.box.midY), size: label.box.size,
                         type: found == nil ? min(0.06, label.box.height * 0.6) : min(size, label.box.height / 1.05), angle: dice.next() * 4.4 - 2.9, color: RGB(hex: "#24332E"))
        }
        func clear(_ x: Double, _ y: Double, _ margin: Double) -> Bool {
            shape.nameless || labels.allSatisfy { !$0.box.insetBy(dx: -margin, dy: -margin).contains(CGPoint(x: x, y: y)) }
        }
        var blob: [Double] = [], form: [Double] = [], high: [Double] = [], low: [Double] = [], count = 0
        func add(_ x: Double, _ y: Double, _ r: Double, _ drink: Int, seed: Double, turn: Double, squash: Double) {
            blob += [x, y, r, seed]; form += [turn, squash]
            let c = colors[drink]
            high += [c.high.r, c.high.g, c.high.b]; low += [c.low.r, c.low.g, c.low.b]
            count += 1
        }
        for drop in drops {
            if shape.crowd { dice = lot(drop.drink + 50) }
            add(drop.x, drop.y, drop.r, drop.drink, seed: dice.next() * 9, turn: (dice.next() - 0.5) * 1.1, squash: 0.9 + dice.next() * 0.24)
        }
        if shape.crowd { dice = lot(99) }
        // One ring of water that dried on its own.
        var stain: [Double] = [], tint: [Double] = []
        for _ in 0..<300 where stain.isEmpty {
            let z = 0.07 + dice.next() * 0.09, x = dice.next(), y = safe + dice.next() * (H - safe - z * 1.3 - 0.03)
            guard y + z * 1.25 <= H - 0.03, clear(x, y, z + 0.012), !drops.contains(where: { hypot($0.x - x, $0.y - y) < $0.r + z * 0.55 }) else { continue }
            stain = [x, y, z, dice.next() * 9]
            tint = [colors[0].low.r, colors[0].low.g, colors[0].low.b].map { -log(max(0.01, $0)) * 0.8 + 0.08 }
        }
        for _ in 0..<500 where count < min(40, n + (n == 1 ? 26 : 18)) {
            let b = drops[min(n - 1, Int(pow(dice.next(), 1.7) * Double(min(n, 6))))], a = dice.next() * 6.283
            let d = b.r * (1.12 + pow(dice.next(), 2) * 0.85), z = 0.0025 + pow(dice.next(), 3) * min(0.02, b.r * 0.06), x = b.x + cos(a) * d, y = b.y + sin(a) * d
            guard clear(x, y, z + 0.018), y <= H - z - 0.03, stain.isEmpty || hypot(x - stain[0], y - stain[1]) >= stain[2] * 1.35 + z,
                  !drops.contains(where: { hypot(x - $0.x, y - $0.y) < $0.r * 1.1 + z }) else { continue }
            add(x, y, z, b.drink, seed: dice.next() * 9, turn: 0, squash: 1)
        }
        var bloom: [Double] = []
        for b in drops.filter({ $0.r > 0.085 }).prefix(6) {
            let a = 0.4 + dice.next() * 2.2, d = b.r * (0.2 + dice.next() * 0.5)
            bloom += [b.x - cos(a) * d * (b.x > 0.6 ? 1 : -1), b.y + sin(a) * d * 0.8, b.r * (0.26 + dice.next() * 0.24), dice.next() * 9]
        }
        let page: [Double] = [H, seed, -9, 0, H, H, shape.press.sides, shape.press.head] + [Double](repeating: 0, count: 80)
        var rest: [Double] = [Double(count), shape.press.spare]
        for (values, room) in [(blob, 160), (form, 80), (high, 120), (low, 120), (bloom, 24), (stain, 16), (tint, 12)] { rest += padded(values, room) }
        return MenuPrint(sheet: PigmentPress.shared?.wash(.swatch(spare: Float(shape.press.spare)), (page + rest).map(Float.init), ground: shape.ground,
                                                            width: shape.width), marks: marks,
                          grounds: shape.nameless ? Dictionary(uniqueKeysWithValues: drops.map { ($0.drink, CGRect(x: $0.x - $0.r, y: $0.y - $0.r, width: $0.r * 2, height: $0.r * 2)) }) : [:],
                          spare: shape.press.spare)
    }

    // MARK: 长影

    private static func light(_ drinks: [PrintDrink], _ shape: Shape) -> MenuPrint {
        if shape.crowd { return lanes(drinks, shape) }
        let H = shape.height, n = drinks.count, boxes = drinks.map { PlateBox.of($0.plate) }
        var lean = tan(Double(n <= 2 ? 19 : n == 3 ? 13 : 10) * .pi / 180)
        let bottom = 0.95 * H, top = 0.03, tall = H * (n == 1 ? 0.345 : n <= 3 ? 0.27 : 0.23)
        let widths = boxes.map { $0.right - $0.left }, breadth = widths.reduce(0, +), highest = boxes.map { $0.foot - $0.top }.max() ?? 0.8
        let left = 0.045, right = min(0.9, 1 - lean * (bottom - H * 0.33) * (n <= 2 ? 0.55 : 0.95)), room = right - left
        let s = min(room / (breadth + 0.07 * Double(n - 1)), min(0.62, tall) / highest)
        let gap = n > 1 ? min((room - breadth * s) / Double(n - 1), s * 0.42) : 0, line = breadth * s + gap * Double(n - 1)
        let ground = max(top + highest * s, H * (n == 1 ? 0.40 : n == 2 ? 0.33 : n == 3 ? 0.31 : 0.265))
        var x = left + (room - line) * (n == 1 ? 0.22 : 0.4)
        // The sun drops no lower than the last name can follow it on the page.
        let last = boxes[n - 1], end = x + line - (last.right - last.cx) * s
        lean = min(lean, max(0.05, (0.955 - end - (last.right - last.left) * s * 0.40) / ((bottom - ground) * 0.94)))
        // A bowl opens towards its rim, which lies furthest out and stays on the page whole.
        let stems = drinks.map { [.coupe, .margarita, .martini, .nickAndNora, .flute, .wine].contains($0.glass) }
        if stems[n - 1] { lean = min(lean, max(0.05, (0.985 - end - (last.right - last.cx) * s * 1.4) / (bottom - ground))) }
        let angle = atan(lean) as Double
        var marks: [MenuPrint.Mark] = [], plates: [CGRect] = [], shadows: [PigmentPress.Shadow] = []
        for (i, drink) in drinks.enumerated() {
            let box = boxes[i], cx = x + (box.cx - box.left) * s, foot = ground + (n > 1 ? Double(drink.seed % 5 - 2) / 2 * 0.013 : 0)
            x += widths[i] * s + gap
            let glass = box.foot - box.top, run = bottom - foot, K = run / (glass * s)
            // The name lies in the part of the shadow the drink itself throws.
            let from = box.foot - box.floor, to = box.foot - box.surface, middle = (from + to) / 2 + (to - from) * 0.02
            let ems = drink.upright ? Double(drink.name.count) * 1.12 : drink.ems
            let length = max(run * (to - from) / glass * 0.96, run * 0.42)
            let type = max(0.042, min(n == 1 ? 0.11 : n == 2 ? 0.078 : 0.058, s * 0.24, length / max(1, ems)))
            let reach = min(length, ems * type), down = reach * cos(angle)
            let start = max(s * 0.05, min(middle * run / glass - down / 2, run * 0.97 - down))
            marks.append(.init(drink: i, center: CGPoint(x: cx + lean * start + sin(angle) * reach / 2, y: foot + start + down / 2),
                               size: CGSize(width: reach + 0.02, height: max(type * 1.5, s * 0.3)), type: type, angle: -angle * 180 / .pi, color: script(drink.colors[0])))
            plates.append(CGRect(x: cx - box.cx * s, y: foot - box.foot * s, width: s, height: s))
            let rough = switch drink.ice { case .cubes: 1.5; case .crushed: 1.9; case .bigCube: 1.2; case .sphere: 1.1; default: 0.6 }
            let up = foot - s * 0.035, far = (glass + 0.10) * K * s, half = s * 0.62, tip = cx + lean * far
            let shade: [Double] = [min(cx, tip) - half, up - s * 0.06 * K, max(cx, tip) + half, up + far, cx, up,
                                   start / (K * s), (start + down) / (K * s), type * 0.62 / s, 0.62, s, K, lean, box.cx, box.foot - 0.02,
                                   Double(drink.seed % 97), rough, 0.35 / (Double(shape.width) * s), glass, H, stems[i] ? glass * 0.15 : 0, from * 0.9]
            shadows.append(.init(key: drink.plate, colors: drink.colors, shade: shade.map(Float.init)))
        }
        return MenuPrint(sheet: PigmentPress.shared?.shadows(shadows, width: shape.width, height: H), marks: marks, plates: plates)
    }

    /// The same light over a whole month. From four rows on the glasses give way and not their shadows: those run on through the
    /// row below, between its glasses and through them, and mix where they cross.
    private static func lanes(_ drinks: [PrintDrink], _ shape: Shape) -> MenuPrint {
        let H = shape.height, rows = Crowd.shape(drinks.count), boxes = drinks.map { PlateBox.of($0.plate) }, angle = 11 * Double.pi / 180, lean = tan(angle) as Double
        let sizes = zip(drinks, boxes).map { drink, box in stature(drink.glass) / (box.foot - box.top) }
        let long = rows.count > 3, top = 0.035, bottom = 0.965 * H, step = (bottom - top) / (Double(rows.count) + (long ? 0.5 : 0.12)), reaching = step * (long ? 1.55 : 1)
        let left = 0.04, span = 0.95 - lean * reaching - left
        var start = 0
        let sets = rows.map { count -> Range<Int> in defer { start += count }; return start..<(start + count) }
        var tall = step * (long ? 0.54 : 0.62)
        for row in sets { tall = min(tall, span * 0.94 / row.reduce(0) { $0 + sizes[$1] * (boxes[$1].right - boxes[$1].left) }) }
        var marks: [MenuPrint.Mark] = [], plates: [CGRect] = [], shadows: [PigmentPress.Shadow] = []
        for (r, row) in sets.enumerated() {
            let even = (r > 0 && rows[r - 1] == rows[r]) || (r + 1 < rows.count && rows[r + 1] == rows[r]), wide = span * (even ? Double(row.count) / (Double(row.count) + 0.4) : 1)
            let taken = row.reduce(0) { $0 + sizes[$1] * tall * (boxes[$1].right - boxes[$1].left) }, air = (wide - taken) / Double(row.count)
            var x = left + (even && r % 2 == 1 ? span - wide : 0) + air / 2
            for i in row {
                let drink = drinks[i], box = boxes[i], s = sizes[i] * tall, cx = x + (box.cx - box.left) * s
                let foot = top + step * Double(r) + tall * 1.08 + Double(drink.seed % 5 - 2) * step * 0.012
                x += (box.right - box.left) * s + air
                let glass = box.foot - box.top, run = long ? min(reaching, bottom - foot) : step * (r == rows.count - 1 ? 0.52 : 0.6), K = run / (glass * s)
                let ems = drink.upright ? Double(drink.name.count) * 1.12 : drink.ems, length = run * 0.86, type = max(0.026, min(0.036, length / max(1, ems)))
                let reach = min(length, ems * type), down = reach * cos(angle), from = run * 0.10
                if !shape.nameless {
                    marks.append(.init(drink: i, center: CGPoint(x: cx + lean * from + sin(angle) * reach / 2, y: foot + from + down / 2),
                                       size: CGSize(width: reach + 0.012, height: max(type * 1.5, s * 0.3)), type: type, angle: -angle * 180 / .pi, color: script(drink.colors[0])))
                }
                plates.append(CGRect(x: cx - box.cx * s, y: foot - box.foot * s, width: s, height: s))
                let rough = switch drink.ice { case .cubes: 1.5; case .crushed: 1.9; case .bigCube: 1.2; case .sphere: 1.1; default: 0.6 }
                let up = foot - s * 0.035, far = (glass + 0.10) * K * s, half = s * 0.62, tip = cx + lean * far
                let stem = [Glassware.coupe, .margarita, .martini, .nickAndNora, .flute, .wine].contains(drink.glass)
                let shade: [Double] = [min(cx, tip) - half, up - s * 0.06 * K, max(cx, tip) + half, up + far, cx, up,
                                       from / (K * s), (from + (shape.nameless ? 0 : down)) / (K * s), type * 0.62 / s, 0.62, s, K, lean, box.cx, box.foot - 0.02,
                                       Double(drink.seed % 97), rough, 0.35 / (Double(shape.width) * s), glass, H, stem ? glass * 0.15 : 0, (box.foot - box.floor) * 0.9]
                shadows.append(.init(key: drink.plate, colors: drink.colors, shade: shade.map(Float.init)))
            }
        }
        return MenuPrint(sheet: PigmentPress.shared?.shadows(shadows, width: shape.width, height: H), marks: marks, plates: plates)
    }

    /// Green black with a little of the drink in it.
    private static func script(_ color: RGB) -> RGB {
        let most = max(color.r, color.g, color.b)
        func one(_ v: Double, _ green: Double) -> Double { green * 0.72 + min(1, max(0, (most - (most - v) * 1.4) * 0.20)) * 0.45 }
        return RGB(r: one(color.r, 0.085), g: one(color.g, 0.20), b: one(color.b, 0.17))
    }

    // MARK: 合影

    /// How tall each glass really stands beside a highball: the prints all draw it as large as they can.
    static func stature(_ glass: Glassware) -> Double {
        switch glass {
        case .hurricane: 1.06
        case .flute: 1.10
        case .wine: 1.04
        case .martini, .highball, .collins: 1
        case .coupe, .margarita, .nickAndNora, .irishCoffee: 0.92
        case .tiki, .snifter: 0.88
        case .julep: 0.80
        case .rocks: 0.68
        case .copperMug: 0.66
        case .teacup: 0.56
        case .shot: 0.50
        }
    }

    private static func seats(_ drinks: [PrintDrink], _ chairs: [CGRect]) -> [PigmentPress.Seat] {
        zip(drinks, chairs).enumerated().map { i, pair in
            let (drink, chair) = pair, box = PlateBox.of(drink.plate)
            let side = min(chair.width / max(0.1, box.right - box.left), chair.height * stature(drink.glass) / max(0.1, box.foot - box.top))
            let stem = [Glassware.coupe, .martini, .wine, .flute, .nickAndNora, .hurricane, .margarita, .irishCoffee].contains(drink.glass)
            let x = chair.midX + side * (box.cx - (box.left + box.right) / 2)
            return .init(key: drink.plate, x: x, foot: chair.maxY, side: side, stem: stem, back: chair.maxY < (chairs.map(\.maxY).max() ?? 0) - 0.2)
        }
    }

    /// The room these drinks would be photographed in: the wall and its light are mixed from what they hold.
    private static func room(_ drinks: [PrintDrink], _ shape: Shape, _ seats: [PigmentPress.Seat], _ pictures: [CGImage?]) -> MenuPrint {
        var dice = PigmentDice(shape.seed % 9973 + 77)
        struct Tone { let hue: Double, saturation: Double, light: Double, depth: Double }
        let tones = drinks.map { drink -> Tone in
            let low = drink.colors[0], c = low.mix(drink.colors[drink.colors.count - 1], 0.4), most = max(c.r, c.g, c.b), least = min(c.r, c.g, c.b), d = most - least
            let light = (most + least) / 2, hue = d == 0 ? 0 : most == c.r ? ((c.g - c.b) / d + 6).truncatingRemainder(dividingBy: 6) : most == c.g ? (c.b - c.r) / d + 2 : (c.r - c.g) / d + 4
            return Tone(hue: hue * 60, saturation: d == 0 ? 0 : d / max(0.01, 1 - abs(2 * light - 1)), light: light, depth: 0.3 * low.r + 0.59 * low.g + 0.11 * low.b)
        }
        enum Family: Int { case blue, green, lime, plum, pink, red, pale, amber, night }
        func family(_ t: Tone) -> Family {
            switch t.hue {
            case 165..<255: .blue
            case 100..<165: .green
            case 60..<100: .lime
            case 255..<338: .plum
            default: (t.hue < 26 || t.hue >= 338) && t.light > 0.62 ? .pink : t.hue < 20 || t.hue >= 338 ? .red : t.light > 0.66 || t.saturation < 0.3 ? .pale : .amber
            }
        }
        let families = tones.map(family), counts = Dictionary(grouping: families) { $0 }.mapValues(\.count)
        let common = counts.sorted { ($0.value, -$0.key.rawValue) > ($1.value, -$1.key.rawValue) }[0]
        var kind: Family = tones.reduce(0) { $0 + $1.depth } / Double(tones.count) < 0.30 ? .night : counts[.blue] != nil ? .blue : common.key
        if kind != .night, kind != .blue, Double(common.value) / Double(tones.count) <= 0.55 {
            let choices = [Family.plum, .green, .lime, .pink, .red].filter { counts[$0] != nil }
            kind = choices.isEmpty ? .amber : choices[min(choices.count - 1, Int(dice.next() * Double(choices.count)))]
        }
        let base: (Double, Double, Double) = switch kind {
        case .night: (17, 0.36, 0.25)
        case .blue: (186, 0.36, 0.74)
        case .green: (140, 0.22, 0.72)
        case .lime: (84, 0.27, 0.73)
        case .plum: (335, 0.20, 0.74)
        case .pink: (22, 0.50, 0.85)
        case .red: (17, 0.46, 0.72)
        case .amber: (28, 0.40, 0.62)
        case .pale: (48, 0.34, 0.80)
        }
        let night = kind == .night, model = night ? tones.min { $0.depth < $1.depth } : zip(tones, families).first { $1 == kind }?.0 ?? tones[0]
        let turn = (((model?.hue ?? base.0) - base.0 + 540).truncatingRemainder(dividingBy: 360)) - 180
        let wall = hsl(base.0 + min(12, max(-12, turn * 0.3)), base.1 + (dice.next() - 0.5) * 0.06, base.2 + (dice.next() - 0.5) * 0.04)
        let paper = kind == .amber ? RGB(hex: "#FAF2E2") : Self.paper, lamp = night ? RGB(hex: "#EEA85C") : kind == .amber || kind == .red ? RGB(hex: "#FFE8C4") : RGB(hex: "#FFFCF0")
        let toRight = dice.next() < 0.5, feet = seats.map(\.foot).sorted(), back = feet[0], tallest = seats.map { $0.side * 0.8 }.max() ?? 0.6
        let front = feet[feet.count - 1], horizon = back - (front - back > 0.1 ? min((front - back) * 0.24, tallest * 0.2) : tallest * 0.2)
        let sun = CGSize(width: (night ? 1.02 : 0.40 + dice.next() * 0.42) * (toRight ? 1 : -1), height: night ? 0.165 : 0.18 + dice.next() * 0.05)
        var page: [Double] = [shape.height, horizon, Double(shape.seed % 97) / 9.7, toRight ? 1 : -1, night ? 1 : 0]
        if night {
            page += [0.02 + dice.next() * 0.2, 0.62 + dice.next() * 0.2, 0.05, 1, 0.30 + dice.next() * 0.14, 1.1, 0.95 + dice.next() * 0.4]
        } else {
            page += [0.02 + dice.next() * 0.34, 0.24 + dice.next() * 0.16, 0.035 + dice.next() * 0.03, 1 + floor(dice.next() * 3), 0.03 + dice.next() * 0.12, 0.62 + dice.next() * 0.36, 0.16 + dice.next() * 0.5]
        }
        for color in [wall, paper, lamp] { page += [color.r, color.g, color.b] }
        page.append(shape.press.trim)
        let plates = zip(drinks, seats).map { drink, seat -> CGRect in
            let box = PlateBox.of(drink.plate)
            return CGRect(x: seat.x - box.cx * seat.side, y: seat.foot - box.foot * seat.side, width: seat.side, height: seat.side)
        }
        return MenuPrint(sheet: PigmentPress.shared?.room(page.map(Float.init), seats: seats, pictures: pictures, sun: sun, width: shape.width), plates: plates, horizon: horizon)
    }

    private static func hsl(_ hue: Double, _ s: Double, _ l: Double) -> RGB {
        func one(_ n: Double) -> Double {
            let k = (n + hue / 30 + 24).truncatingRemainder(dividingBy: 12)
            return l - s * min(l, 1 - l) * max(-1, min(k - 3, 9 - k, 1))
        }
        return RGB(r: one(0), g: one(8), b: one(4))
    }

    private static func padded(_ values: [Double], _ count: Int) -> [Double] {
        Array(values.prefix(count)) + [Double](repeating: 0, count: max(0, count - values.count))
    }

    // MARK: Printing

    struct Shape: Sendable {
        let height: Double, seed: Int, mirrored: Bool
        var press: MenuPress
        let paper: DrinkMenu.Paper
        /// How far down the title reaches, for a page that carries it inside the painting.
        var head = 0.0
        /// The same from the foot of the page, for a title that lies there.
        var tail = 0.0
        /// A month with more drinks than a menu page holds, and whether they are too many for their names.
        var crowd = false, nameless = false
        /// Only where everything goes: the page is laid out as ever, and no paint is made.
        var bare = false
        var width: Int { press.width }
        /// What a page is painted on. A bare one needs none.
        var easel: PigmentEasel? { bare ? nil : PigmentEasel(width: width, tall: height) }
        /// Thin colour disappears into a chalkboard, so there it is laid on a white of its own.
        var ground: RGB? { paper == .chalkboard ? RGB(hex: "#F3ECDC") : nil }
        /// What shows through the paint.
        var under: RGB { ground ?? (paper == .kraft ? RGB(hex: "#E3CDA2") : MenuPigments.paper) }
    }

    /// One sheet to print. Two menus with the same drinks share it.
    struct Order: Sendable {
        let style: DrinkMenu.PosterStyle, drinks: [PrintDrink], seats: [PigmentPress.Seat]
        private(set) var shape: Shape
        /// What is on the page, whatever its size.
        let page: String
        var key: String { "\(page)@\(shape.width)" }

        @MainActor init(_ style: DrinkMenu.PosterStyle, _ entries: [MenuEntry], height: Double, chairs: [CGRect] = [], mirrored: Bool, press: MenuPress,
                        paper: DrinkMenu.Paper, head: Double = 0, tail: Double = 0, month: Int? = nil) {
            let drinks = entries.map(PrintDrink.init), seats = MenuPigments.seats(drinks, chairs)
            self.style = style
            self.drinks = drinks
            self.seats = seats
            // The picture of a month is thrown by the month: the next glass finds everything where it was.
            let lot = month.map { "month-\($0)" } ?? drinks.map(\.id).joined(separator: ",")
            shape = Shape(height: height, seed: Int(InkRandom.hash(lot) % 1_000_003), mirrored: mirrored, press: press, paper: paper, head: head, tail: tail,
                          crowd: month != nil, nameless: month != nil && !style.names(drinks.count))
            let sheet = style == .dusk || style == .swatch ? paper.rawValue : style.isPicture ? "\(Int(head * 1000))/\(Int(tail * 1000))/\(Int(height * 1000))/\(drinks.map(\.spec).hashValue)" : ""
            page = style.rawValue + (month == nil ? "" : "m\(shape.seed)") + (mirrored ? "r" : "l") + sheet + press.key(for: style)
                + drinks.map { "\($0.id)/\($0.name)/\($0.colors.hashValue)/\($0.plate ?? "-")/\($0.glass.rawValue)/\($0.ice.rawValue)" }.joined(separator: "|")
        }

        /// The same page in another size.
        func at(_ width: Int) -> Self {
            var order = self
            order.shape.press.width = width
            return order
        }

        fileprivate var bare: Self {
            var order = self
            order.shape.bare = true
            return order
        }

        /// Made in the blink of an eye, so it need not stand in line behind the ones that take seconds.
        fileprivate var quick: Bool { [.dusk, .swatch, .light, .group, .mobile, .shape].contains(style) }

        /// The drinks nobody painted, made on the counter before the page is.
        fileprivate func stills() async -> [Int: CupCutout] {
            guard style.isPicture else { return [:] }
            var found: [Int: CupCutout] = [:]
            for (i, drink) in drinks.enumerated() where !Task.isCancelled { if let spec = drink.spec { found[i] = await CupStills.cutout(spec) } }
            return found
        }

        fileprivate func make(_ stills: [Int: CupCutout]) -> MenuPrint {
            // Cutting a glass out of its picture is most of the wait for the first of them, and each can be cut beside the others.
            if style.isPicture || shape.crowd {
                DispatchQueue.concurrentPerform(iterations: drinks.count) { i in _ = drinks[i].plate.flatMap { CupCutout.print($0, glass: drinks[i].glass, small: shape.crowd) } }
            }
            guard shape.crowd, style.standsInRows else { return paint(drinks, stills) }
            let seats = Crowd.seats(drinks.count, tall: style == .tower)
            return paint(seats.map { drinks[$0] }, Dictionary(uniqueKeysWithValues: seats.enumerated().compactMap { place, drink in stills[drink].map { (place, $0) } })).numbered(seats)
        }

        private func paint(_ drinks: [PrintDrink], _ stills: [Int: CupCutout]) -> MenuPrint {
            if let painter = style.painter {
                let found = cups(drinks, stills: stills, small: shape.crowd)
                var print = painter.paint(drinks, found.cups, shape)
                print.whole = found.whole
                return print
            }
            return switch style {
            case .window: window(drinks, shape, stills: stills)
            case .swatch: swatch(drinks, shape)
            case .light: light(drinks, shape)
            case .group: room(drinks, shape, seats, PigmentPress.pictures(seats, small: shape.crowd))
            default: dusk(drinks, shape)
            }
        }
    }

    private final class Rack: Sendable {
        private final class Slot: Sendable { let print: MenuPrint; init(_ print: MenuPrint) { self.print = print } }
        private nonisolated(unsafe) let prints: NSCache<NSString, Slot> = {
            let cache = NSCache<NSString, Slot>()
            cache.totalCostLimit = 60_000_000
            return cache
        }()
        /// The sizes each page was finished in. The cache may have dropped some of them since.
        private let sizes = Mutex<[String: Set<Int>]>([:])

        func print(_ order: Order) -> MenuPrint? { prints.object(forKey: order.key as NSString)?.print }

        func hang(_ print: MenuPrint, as order: Order) {
            guard let sheet = print.sheet, print.whole else { return }
            prints.setObject(.init(print), forKey: order.key as NSString, cost: sheet.cost)
            _ = sizes.withLock { $0[order.page, default: []].insert(order.shape.width) }
        }

        /// The same page finished in the nearest larger size, or else in the nearest smaller one.
        func other(_ order: Order, larger: Bool) -> (print: MenuPrint, width: Int)? {
            let width = order.shape.width, found = sizes.withLock { $0[order.page] } ?? []
            let near = larger ? found.filter { $0 > width }.sorted() : found.filter { $0 < width }.sorted(by: >)
            return near.lazy.compactMap { size in self.print(order.at(size)).map { ($0, size) } }.first
        }
    }
    private static let rack = Rack()

    static func ready(_ order: Order) -> MenuPrint? { rack.print(order) }

    /// The same painting in another size, to look at until this size is there. A larger one is as good as the right one.
    static func alike(_ order: Order) -> (print: MenuPrint, fine: Bool)? {
        if let large = rack.other(order, larger: true) { return (large.print, true) }
        return rack.other(order, larger: false).map { ($0.print, false) }
    }

    static func print(_ order: Order, stills: [Int: CupCutout] = [:]) -> MenuPrint {
        if let done = ready(order) { return done }
        // A sheet the graphics device could not finish is tried again next time.
        let print = rack.other(order, larger: true).flatMap { reduced($0.print, from: $0.width, to: order) } ?? order.make(stills)
        rack.hang(print, as: order)
        return print
    }

    /// Nobody paints a page twice to see it small.
    private static func reduced(_ large: MenuPrint, from width: Int, to order: Order) -> MenuPrint? {
        guard let image = large.sheet?.image else { return nil }
        let across = Int((Double(image.width * order.shape.width) / Double(width)).rounded())
        guard let easel = PigmentEasel(width: across, tall: Double(image.height) / Double(image.width)) else { return nil }
        PigmentEasel.put(image, in: CGRect(x: 0, y: 0, width: PigmentEasel.across, height: easel.tall), on: easel.page)
        var print = large
        print.sheet = easel.finish()
        return print.sheet == nil ? nil : print
    }

    /// What a page is before it has any paint: its glasses, just as they are, where the painting will have them.
    struct Sketch: Sendable {
        let print: MenuPrint, cups: [CupCutout]
    }

    /// For the pages that take their time. The others are painted before anyone could look at this.
    static func sketch(_ order: Order) async -> Sketch? {
        guard order.style.isPicture, !order.quick else { return nil }
        let stills = await order.stills()
        guard !Task.isCancelled else { return nil }
        return await Task.detached(priority: .userInitiated) {
            var print = order.at(MenuPress.cover.width).bare.make(stills)
            let all = cups(order.drinks, stills: stills, small: order.shape.crowd).cups, cups = print.chosen.map { $0.map { all[$0] } } ?? all
            (print.sheet, print.bare) = (nil, true)
            return print.plates.count == cups.count ? Sketch(print: print, cups: cups) : nil
        }.value
    }

    /// Who is waiting for a sheet, the most pressing first.
    enum Need: Int, Comparable, Sendable {
        case page, cover, ahead
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    /// Sheets dry one at a time. The page being looked at goes before the covers on the wall, and those before the pages laid
    /// out for later. A sheet that nobody waits for any more leaves the line, and one already on the table is not waited for.
    /// What takes no time, or was finished in a larger size meanwhile, does not stand in line at all.
    private actor Line {
        private struct Job {
            let order: Order, file: String?, place: Int
            /// Among sheets needed alike, where this one hangs: a wall is painted from its middle, not in the order its pages wake up.
            var spot: Int
            var need: Need
            var waiting: [UUID: CheckedContinuation<MenuPrint?, Never>] = [:]
            var work: Task<Void, Never>?
            var aside = false
        }
        private var jobs: [String: Job] = [:]
        private var place = 0

        func print(_ order: Order, _ need: Need, at spot: Int, as file: String?) async -> MenuPrint? {
            let id = UUID()
            return await withTaskCancellationHandler {
                await withCheckedContinuation { join(order, need, spot, file, id, $0) }
            } onCancel: { Task { await self.leave(order.key, id) } }
        }

        private func join(_ order: Order, _ need: Need, _ spot: Int, _ file: String?, _ id: UUID, _ waiter: CheckedContinuation<MenuPrint?, Never>) {
            guard !Task.isCancelled else { return waiter.resume(returning: nil) }
            place += 1
            var job = jobs[order.key] ?? Job(order: order, file: file, place: place, spot: spot, need: need)
            job.need = min(job.need, need)
            job.spot = min(job.spot, spot)
            job.waiting[id] = waiter
            jobs[order.key] = job
            advance()
        }

        private func leave(_ key: String, _ id: UUID) {
            guard let waiter = jobs[key]?.waiting.removeValue(forKey: id) else { return }
            waiter.resume(returning: nil)
            guard jobs[key]?.waiting.isEmpty == true else { return }
            if let work = jobs[key]?.work { work.cancel() } else { jobs[key] = nil }
            advance()
        }

        private func advance() {
            let waiting = jobs.values.filter { $0.work == nil }.sorted { ($0.need, $0.spot, $0.place) < ($1.need, $1.spot, $1.place) }
            var aside = jobs.values.count { $0.work != nil && $0.aside }
            for job in waiting where aside < 2 && (job.order.quick || MenuPigments.alike(job.order)?.fine == true) {
                jobs[job.order.key]?.aside = true
                start(job)
                aside += 1
            }
            guard let next = waiting.first(where: { !$0.order.quick && jobs[$0.order.key]?.work == nil }) else { return }
            let table = jobs.values.filter { $0.work != nil && !$0.aside }
            // Paint cannot be stopped halfway. The page being looked at starts beside whatever is still drying for nobody or for later.
            guard table.isEmpty || (next.need == .page && table.count < 3 && !table.contains { $0.need == .page && !$0.waiting.isEmpty }) else { return }
            start(next)
        }

        private func start(_ job: Job) {
            let order = job.order
            jobs[order.key]?.work = Task.detached(priority: job.need == .ahead ? .utility : .userInitiated) {
                let stills = await order.stills()
                let print = Task.isCancelled ? nil : MenuPigments.print(order, stills: stills)
                await self.finish(order, print)
            }
        }

        private func finish(_ order: Order, _ print: MenuPrint?) {
            guard let job = jobs.removeValue(forKey: order.key) else { return }
            // Someone asked for it again after everyone had left.
            if print == nil, !job.waiting.isEmpty {
                jobs[order.key] = Job(order: order, file: job.file, place: job.place, spot: job.spot, need: job.need, waiting: job.waiting)
            } else {
                for waiter in job.waiting.values { waiter.resume(returning: print) }
                if let print, let file = job.file, print.whole, print.sheet != nil { PaintingStore.shared?.keep(print, as: file) }
            }
            advance()
        }
    }
    private static let line = Line()

    static func printed(_ order: Order, for need: Need = .page, at spot: Int = 0) async -> MenuPrint? {
        if let done = ready(order) { return done }
        // One painted before, perhaps last week, only has to be fetched, and waits for nobody.
        let store = PaintingStore.shared, file = store.map { _ in order.file }
        if let store, let file, alike(order)?.fine != true {
            if let kept = await store.print(file) {
                rack.hang(kept, as: order)
                return kept
            }
            let whole = order.at(MenuPress.page.width)
            if order.shape.width < whole.shape.width, let large = await store.print(whole.file),
               let print = await Task.detached(priority: .userInitiated, operation: { reduced(large, from: whole.shape.width, to: order) }).value {
                rack.hang(print, as: order)
                store.keep(print, as: file)
                return print
            }
        }
        return await line.print(order, need, at: spot, as: file)
    }
}

extension MenuPigments.Order {
    /// The name of the finished painting on disk: everything it was made from. `key` will not do, since its hashes change with
    /// every launch.
    var file: String {
        let parts = [style.rawValue, "\(shape.width)", shape.press.key(for: style), L10n.language, shape.paper.rawValue, "\(shape.mirrored) \(shape.seed)",
                     "\(shape.height) \(shape.head) \(shape.tail)\(shape.crowd ? " crowd" : "")", seats.map { "\($0.x) \($0.foot) \($0.side)" }.joined(separator: ",")]
            + drinks.map { String(describing: $0) }
        return SHA256.hash(data: Data(parts.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// How a page gets its paint. On screen it may arrive a moment after the page; an export waits for it.
struct MenuPress: Equatable, Sendable {
    var later = false
    var width = 1100
    /// How far a wall stops short of the page's edge, in page widths. The deck lays the page on more of the same paper.
    var trim = 0.0
    static let page = Self(later: true)
    /// The same for a sky or a drop, which run off the page wherever the page ends with the screen.
    var sides = 0.0, head = 0.0
    /// Paper beside the page that a drop may still spread onto, in page widths.
    var spare = 0.0

    /// `beside` is the paper left on either side of the page. Within a spread the page keeps to its own half.
    static func deck(_ style: DrinkMenu.PosterStyle, beside: Double, spread: Bool, below: Bool) -> Self {
        let edge = spread || (beside > 0.004 && style == .dusk)
        let spare = style == .swatch ? min(0.35, spread ? (beside * 50).rounded(.down) / 50 : (beside * 20).rounded(.up) / 20) : 0
        // A wash can end in a wet edge at the top. A drop cut straight across cannot, so in a spread it runs off the page.
        let head = below && !(spread && style == .swatch)
        return Self(later: true, trim: 0.024, sides: edge ? 0.024 : 0, head: head ? 0.012 : 0, spare: spare)
    }

    /// Only what this style really paints differently, so sheets are shared wherever they can be. The size is told apart from it.
    fileprivate func key(for style: DrinkMenu.PosterStyle) -> String {
        switch style {
        case .group: "\(trim)|"
        case .light: "|"
        case _ where style.isPicture: "|"
        default: "\(sides)-\(head)-\(spare)|"
        }
    }

    static let cover = Self(later: true, width: 480)

    /// A long image is exported smaller, so its many sheets need no more pixels than it will keep.
    func joining(_ sheets: Int) -> Self {
        var press = self
        if sheets > 2 { press.width = min(width, max(480, 3_300 / sheets)) }
        return press
    }
}

extension EnvironmentValues {
    @Entry var menuPress = MenuPress()
    /// This page is only laid out for later, beside the one being looked at.
    @Entry var paintsAhead = false
    /// Its place on a wall of others, counted from the one to paint first.
    @Entry var paintsPlace = 0
    /// The page before still covers this one, so its paint need not fade in as well.
    @Entry var paintsUnseen = false
    /// How many glasses the month had when its page was last looked at, if they have been arranged anew since.
    @Entry var monthBefore: Int?
}

/// How many sheets of a page are still wet.
struct MenuDrying: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
}

/// How many sheets have nothing to show yet, not even their glasses.
struct MenuBare: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
}

/// Paint first, then whatever is printed over it.
struct PigmentPage<Over: View>: View {
    let order: MenuPigments.Order
    /// The same month as it was last seen, in another arrangement. It is seen once more, and its glasses go to their new places.
    var before: MenuPigments.Order?
    @ViewBuilder let over: (MenuPrint) -> Over
    @Environment(\.menuPress) private var press
    @Environment(\.scenePhase) private var phase
    @Environment(\.paintsAhead) private var ahead
    @Environment(\.paintsPlace) private var place
    @Environment(\.paintsUnseen) private var unseen
    /// The page holds on to its own print, even when the rack has made room for others.
    @State private var arrived: (key: String, print: MenuPrint)?
    /// What was seen before hangs under a new painting until that is dry: the page as it was, or the same one in a smaller size.
    /// Bare ground in between would look like a page gone dark.
    @State private var under: MenuPrint?
    @State private var sketch: (page: String, drawn: MenuPigments.Sketch)?
    /// The glasses are where they belong now.
    @State private var hasMoved = false
    @Environment(\.accessibilityReduceMotion) private var still

    private var isMoving: Bool { before != nil && press.later && !still && !hasMoved }

    var body: some View {
        let done = MenuPigments.ready(order) ?? (arrived?.key == order.key ? arrived?.print : nil) ?? (press.later ? nil : MenuPigments.print(order))
        let alike = done == nil ? MenuPigments.alike(order) : nil, print = isMoving ? nil : done ?? alike?.print
        let drawn = (under == nil || isMoving) && sketch?.page == order.page ? sketch?.drawn : nil
        ZStack(alignment: .topLeading) {
            Color.clear
            if let sheet = under?.sheet {
                Image(decorative: sheet.image, scale: 1).resizable().interpolation(.high)
            }
            if let drawn {
                glasses(drawn)
                    // Once the paint is there its own names are the ones to touch.
                    .transformPreference(MenuNameFrames.self) { if print != nil { $0 = [:] } }
                    .environment(\.layoutDirection, .leftToRight)
                    .transition(.opacity)
            }
            if let print {
                ZStack(alignment: .topLeading) {
                    if let sheet = print.sheet {
                        Image(decorative: sheet.image, scale: 1).resizable().interpolation(.high)
                            .padding(.horizontal, -print.spare * 440)
                    }
                    over(print)
                }
                .environment(\.layoutDirection, .leftToRight)
                .id(alike?.fine == false)
                .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }
        .preference(key: MenuDrying.self, value: print == nil ? 1 : 0)
        .preference(key: MenuBare.self, value: print == nil && drawn == nil && under == nil ? 1 : 0)
        .onChange(of: order.key) { if order.style.isPicture, arrived?.key != order.key { under = arrived?.print } }
        .onChange(of: done == nil ? nil : order.key, initial: true) {
            if let done, press.later, arrived?.key != order.key { arrived = (order.key, done) }
        }
        .task(id: Turn(key: order.key, phase: phase, ahead: ahead)) {
            async let standing: Void = isMoving ? move() : stand()
            await paint()
            await standing
            guard !Task.isCancelled, arrived?.key == order.key, under != nil || sketch != nil,
                  (try? await Task.sleep(for: .seconds(0.6))) != nil else { return }
            (under, sketch) = (nil, nil)
        }
    }

    private func glasses(_ sketch: MenuPigments.Sketch) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(sketch.cups.indices, id: \.self) { i in
                let plate = sketch.print.plates[i]
                Image(decorative: sketch.cups[i].image, scale: 1).resizable().interpolation(.high)
                    .frame(width: plate.width * 440, height: plate.height * 440)
                    .position(x: plate.midX * 440, y: plate.midY * 440)
            }
            over(sketch.print)
        }
    }

    /// The glasses stand on the ground until the paint dries around them.
    private func stand() async {
        guard press.later, under == nil, sketch?.page != order.page, MenuPigments.ready(order) == nil, MenuPigments.alike(order) == nil,
              arrived?.key != order.key, let drawn = await MenuPigments.sketch(order), !Task.isCancelled, arrived?.key != order.key else { return }
        withAnimation(unseen ? nil : .easeOut(duration: 0.2)) { sketch = (order.page, drawn) }
    }

    /// The page as it was, its glasses without the paint, and the same glasses where the new page has them.
    private func move() async {
        defer { withAnimation(.easeOut(duration: 0.5)) { hasMoved = true } }
        guard let before, let old = await MenuPigments.sketch(before), let new = await MenuPigments.sketch(order), !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.2)) { sketch = (order.page, old) }
        // The old painting is mostly still there. Where it has to be painted again and that takes long, its glasses do.
        let small = before.at(MenuPress.cover.width), painting = Task { await MenuPigments.printed(small, for: .page) }
        defer { painting.cancel() }
        for _ in 0..<12 where MenuPigments.ready(small) == nil {
            guard (try? await Task.sleep(for: .seconds(0.1))) != nil else { return }
        }
        if let was = MenuPigments.ready(small) {
            withAnimation(.easeOut(duration: 0.35)) { (sketch, under) = (nil, was) }
            guard (try? await Task.sleep(for: .seconds(1.1))) != nil else { return }
            withAnimation(.easeInOut(duration: 0.5)) { (sketch, under) = ((order.page, old), nil) }
        }
        guard (try? await Task.sleep(for: .seconds(0.45))) != nil else { return }
        withAnimation(.spring(duration: 1.1, bounce: 0.08)) { sketch = (order.page, new) }
        try? await Task.sleep(for: .seconds(1.0))
    }

    private func paint() async {
        // The system may refuse to paint while the app is leaving the screen. Ask once more, and again on its return.
        for wait in [0.0, 1.5] {
            guard press.later else { return }
            // Another page may have had it painted since this one was last drawn.
            if let print = MenuPigments.ready(order) {
                if arrived?.key != order.key { arrived = (order.key, print) }
                return
            }
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            let need: MenuPigments.Need = ahead ? .ahead : press.width < MenuPress.page.width ? .cover : .page
            guard let print = await MenuPigments.printed(order, for: need, at: place), !Task.isCancelled else { return }
            if under == nil, let small = MenuPigments.alike(order), !small.fine { under = small.print }
            withAnimation(unseen ? nil : .easeOut(duration: 0.35)) { arrived = (order.key, print) }
            if print.sheet != nil || PigmentPress.shared == nil { return }
        }
    }

    private struct Turn: Equatable { let key: String, phase: ScenePhase, ahead: Bool }
}
