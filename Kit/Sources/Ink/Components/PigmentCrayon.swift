import CoreGraphics
import Foundation

/// Wax crayon on rough paper. A stroke leaves its colour on the high places of the paper; only a hard press reaches the low
/// ones, so every stroke shows its own grain. Measured like `PigmentEasel`, in 1/1080 of the page's width.
public struct PigmentCrayon {
    public typealias Spot = SIMD2<Double>

    public let width: Int, height: Int
    public let tall: Double, scale: Double
    /// Premultiplied colour, 0–1, and in the last place how much wax lies there.
    private var wax: [SIMD4<Float>]
    /// How high the paper stands, and how hard the stroke being drawn presses.
    private let paper: [Float]
    private var film: [Float]
    /// Where the page is kept clear, in cells of `cell` units.
    private var kept: [Bool] = [], keptWide = 0
    private static let cell = 3.0

    /// `tall` is in page widths.
    public init(width: Int, tall: Double) {
        let height = Int((Double(width) * tall).rounded()), scale = Double(width) / PigmentEasel.across
        (self.width, self.height, self.tall, self.scale) = (width, height, tall * PigmentEasel.across, scale)
        wax = Array(repeating: .zero, count: width * height)
        film = Array(repeating: 0, count: width * height)
        paper = Array(unsafeUninitializedCapacity: width * height) { p, count in
            for y in 0..<height {
                for x in 0..<width {
                    let u = Double(x) / scale, v = Double(y) / scale
                    let rough = PigmentEasel.grain(u / 2.1, v / 2.1) * 0.62 + PigmentEasel.grain(u / 6.3 + 40, v / 5.1) * 0.38
                    p[y * width + x] = Float((rough - 0.5) * 1.7 + 0.5)
                }
            }
            count = width * height
        }
    }

    public func finish() -> PigmentPress.Sheet? {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for i in 0..<(width * height) where wax[i].w > 0 {
            for k in 0..<4 { bytes[i * 4 + k] = UInt8(min(255, wax[i][k] * 255 + 0.5)) }
        }
        return PigmentPress.Sheet(bytes, width: width, height: height)
    }

    /// A piece of paper rubbed all over, to print letters with. It joins up with itself.
    public static func swatch(_ color: RGB, side: Int) -> CGImage? {
        let ink = [color.r, color.g, color.b].map { UInt8($0 * 255) }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let rough = PigmentEasel.grain(Double(x) / 2.1, Double(y) / 2.1) * 0.62 + PigmentEasel.grain(Double(x) / 5.5, Double(y) / 4.4) * 0.38
                let bare = PigmentEasel.smooth(0.68, 0.84, rough) * min(1, Double(min(x, y, side - x, side - y)) / 12)
                bytes += ink + [UInt8(255 - 217 * bare)]
            }
        }
        return PigmentEasel.image(.init(width: side, height: side, bytes: bytes))
    }

    // MARK: One stroke

    /// `press` is 0–1; at about 0.5 half of the paper stays bare. `clear` leaves out whatever `keep` has set aside.
    public mutating func stroke(_ path: [Spot], width thick: Double, _ color: RGB, press: Double = 0.8, clear: Bool = false) {
        guard path.count > 1 else { return }
        let r = thick / 2 * scale, w = width, h = height, scale = scale
        var (left, right, top, foot) = (w, -1, h, -1), run = 0.0
        film.withUnsafeMutableBufferPointer { film in
            for (from, to) in zip(path, path.dropFirst()) {
                let a = from * scale, d = (to - from) * scale, long = max(0.001, length(d)), n = d / long
                let y0 = max(0, Int(min(a.y, a.y + d.y) - r)), y1 = min(h - 1, Int(max(a.y, a.y + d.y) + r) + 1)
                let near = min(a.x, a.x + d.x) - r, far = max(a.x, a.x + d.x) + r
                guard y0 <= y1 else { continue }
                for y in y0...y1 {
                    var (x0, x1) = (near, far)
                    // Only the part of the row the stroke really crosses.
                    if abs(n.y) > 0.05 {
                        let middle = a.x + (Double(y) - a.y) * n.x / n.y, reach = r / abs(n.y) + 1
                        (x0, x1) = (max(x0, middle - reach), min(x1, middle + reach))
                    }
                    let i0 = max(0, Int(x0)), i1 = min(w - 1, Int(x1) + 1)
                    guard i0 <= i1 else { continue }
                    for x in i0...i1 {
                        let p = Spot(Double(x), Double(y)) - a, along = min(long, max(0, p.x * n.x + p.y * n.y)), off = p - n * along
                        let far = off.x * off.x + off.y * off.y
                        guard far < r * r else { continue }
                        let s = far.squareRoot() / r, side = p.x * n.y - p.y * n.x, gone = run + along / scale
                        // The tip is worn: it leaves furrows along the stroke, and the hand bears down here and lets up there.
                        let furrow = PigmentEasel.grain(side / r * 2.6 + 90, gone / 46), hand = PigmentEasel.grain(gone / 70, 7 + thick)
                        let push = Float(press * (0.80 + 0.30 * furrow + 0.18 * hand) * (1 - s * s * s * 0.55) - 0.35 * PigmentEasel.smooth(0.86, 1, s))
                        let i = y * w + x
                        if push > film[i] { film[i] = push }
                        if x < left { left = x }
                        if x > right { right = x }
                    }
                    if y < top { top = y }
                    if y > foot { foot = y }
                }
                run += long / scale
            }
        }
        guard left <= right, top <= foot else { return }
        rub(left, right, top, foot, SIMD3(Float(color.r), Float(color.g), Float(color.b)), clear: clear && !kept.isEmpty)
    }

    /// Moves the stroke from the film to the paper.
    private mutating func rub(_ left: Int, _ right: Int, _ top: Int, _ foot: Int, _ color: SIMD3<Float>, clear: Bool) {
        let w = width, cells = 1 / (scale * Self.cell), across = keptWide
        for y in top...foot {
            let row = clear ? min(kept.count / max(1, across) - 1, Int(Double(y) * cells)) * across : 0
            for i in (y * w + left)...(y * w + right) where film[i] > 0 {
                let push = film[i]
                film[i] = 0
                if clear, kept[row + min(across - 1, Int(Double(i - y * w) * cells))] { continue }
                let t = min(1, max(0, (push - paper[i] + 0.13) / 0.26)), a = t * t * (3 - 2 * t)
                guard a > 0.004 else { continue }
                // Wax lets a little of what lies under it through, and lies thicker, so darker, in the furrows it fills.
                let old = wax[i], bare = 1 - old.w, under = SIMD3(old.x + bare, old.y + bare, old.z + bare), thick = 1.05 - 0.13 * min(1, max(0, push - paper[i]))
                let new = color * thick * (0.84 + 0.16 * under), b = 1 - a
                wax[i] = SIMD4(old.x * b + min(1, new.x) * a, old.y * b + min(1, new.y) * a, old.z * b + min(1, new.z) * a, old.w * b + a)
            }
        }
    }

    /// Leaves the paper bare where the glasses will stand, and `air` around them.
    public mutating func keep(_ studies: [CrayonStudy], air: Double) {
        keptWide = Int((PigmentEasel.across / Self.cell).rounded(.up))
        kept = Array(repeating: false, count: keptWide * Int((tall / Self.cell).rounded(.up)))
        let high = kept.count / keptWide, reach = Int((air / Self.cell).rounded(.up))
        for study in studies {
            for j in 0..<study.high {
                for i in 0..<study.wide where study.solid[j * study.wide + i] {
                    let at = study.spot(i, j) / Self.cell, x = Int(at.x), y = Int(at.y)
                    for v in -reach...reach {
                        for u in -reach...reach where u * u + v * v <= reach * reach && x + u >= 0 && x + u < keptWide && y + v >= 0 && y + v < high {
                            kept[(y + v) * keptWide + x + u] = true
                        }
                    }
                }
            }
        }
    }

    // MARK: Colouring in

    /// Back and forth across everything `inside`, without lifting the hand while there is something left beside the last line.
    public static func hatch(in box: CGRect, degrees: Double, gap: Double, over: Double, dice: inout PigmentDice, inside: (Spot) -> Bool) -> [[Spot]] {
        struct Chain { var path: [Spot], from: Double, to: Double, line: Int, onward: Bool }
        let turn = degrees * .pi / 180, u = Spot(cos(turn), sin(turn)), v = Spot(-u.y, u.x), middle = Spot(box.midX, box.midY), reach = hypot(box.width, box.height) / 2
        var open: [Chain] = [], done: [[Spot]] = []
        for line in 0...Int(2 * reach / gap) {
            let across = -reach + (Double(line) + (dice.next() - 0.5) * 0.55) * gap, tilt = (dice.next() - 0.5) * 0.07
            var runs: [(Double, Double)] = [], start: Double?
            for t in stride(from: -reach, through: reach, by: 3) {
                let here = inside(middle + u * t + v * (across + tilt * t))
                if here, start == nil { start = t }
                if !here || t + 3 > reach, let from = start { if t - from > 4 { runs.append((from, t)) }; start = nil }
            }
            for (from, to) in runs {
                let a = from - over * dice.next(), b = to + over * (dice.next() - 0.2), at = { (t: Double) in middle + u * t + v * (across + tilt * t) }
                if let k = open.firstIndex(where: { $0.line == line - 1 && $0.from < to && $0.to > from }) {
                    open[k].onward.toggle()
                    open[k].path += open[k].onward ? [at(a), at(b)] : [at(b), at(a)]
                    (open[k].from, open[k].to, open[k].line) = (from, to, line)
                } else {
                    open.append(Chain(path: [at(a), at(b)], from: from, to: to, line: line, onward: true))
                }
            }
            done += open.filter { $0.line < line }.map(\.path)
            open.removeAll { $0.line < line }
        }
        return done + open.map(\.path)
    }

    /// One drink, coloured in and then drawn around with a dark crayon.
    public mutating func draw(_ study: CrayonStudy, ink: RGB, bold: Double, seed: Int) {
        var dice = PigmentDice(seed)
        let lean = -52 + dice.next() * 16
        // A drink like water still gets a little blue, or the glass would look forgotten.
        if study.clear {
            for line in Self.hatch(in: study.area, degrees: lean + 8, gap: bold * 2.9, over: 0, dice: &dice, inside: { study.crayon(at: $0) == -1 }) {
                stroke(line, width: bold * 1.2, CrayonStudy.box[CrayonStudy.shade], press: 0.62)
            }
        }
        for (order, tip) in CrayonStudy.box.enumerated().sorted(by: { $0.element.lab.x > $1.element.lab.x }) where study.used[order] > 24 {
            let small = study.used[order] < 420, thick = bold * (small ? 1.15 : 1.75), turn = lean + (Double(order % 5) - 2) * 14
            let lines = Self.hatch(in: study.area, degrees: turn, gap: thick * 0.80, over: bold * 0.5, dice: &dice) { study.crayon(at: $0) == order }
            for line in lines { stroke(line, width: thick * (0.9 + dice.next() * 0.2), tip, press: 0.88 + dice.next() * 0.14) }
        }
        for line in study.lines { stroke(Self.shaky(line, 1.1, &dice), width: bold * 0.62, ink, press: 0.80 + dice.next() * 0.1) }
        for line in study.foam { stroke(Self.shaky(line, 1.2, &dice), width: bold * 0.7, ink, press: 0.86) }
        for line in study.outline {
            stroke(Self.shaky(line, 1.6, &dice), width: bold, ink, press: 0.95)
            stroke(Self.shaky(line, 3.4, &dice), width: bold * 0.6, ink, press: 0.72)
        }
    }

    /// The same line from a hand that is not a machine's.
    public static func shaky(_ path: [Spot], _ amount: Double, _ dice: inout PigmentDice) -> [Spot] {
        let from = dice.next() * 200
        var run = 0.0, last = path.first ?? .zero
        return path.map { spot in
            run += length(spot - last)
            last = spot
            return spot + Spot(PigmentEasel.grain(run / 34, from) - 0.5, PigmentEasel.grain(run / 34, from + 50) - 0.5) * amount * 4
        }
    }
}

@inline(__always) private func length(_ v: SIMD2<Double>) -> Double { (v.x * v.x + v.y * v.y).squareRoot() }

/// What a hand with a box of crayons sees in the picture of a drink: which crayon goes where, and the few lines worth drawing.
public struct CrayonStudy: Sendable {
    public typealias Spot = SIMD2<Double>
    /// The crayons in the box, bright ones only.
    static let box = ["#FFE03A", "#FFBE1C", "#FF8C1A", "#F2551E", "#E0252C", "#B0163C", "#FF7FA8", "#C92C7C", "#7D3FA6", "#472A6B", "#2C6BD9", "#4FB4EE", "#12BDBE",
                      "#3AA648", "#1F7038", "#B2D235", "#E4E33C", "#F0BE7E", "#A65E2A", "#542A1C", "#28232B", "#A9CDEA", "#FFD2B8", "#FCE694"].map { RGB(hex: $0) }
    static let labs = box.map(\.lab), tan = 17, shade = 21, cream = 23

    /// The part of the page it was made from, in cells of `step` units.
    let area: CGRect, step: Double, wide: Int, high: Int
    var solid: [Bool], used: [Int]
    private var crayons: [Int8]
    private(set) var outline: [[Spot]] = [], lines: [[Spot]] = []
    /// Foam that stands over the rim: the loops of a cloud, drawn thin and quick.
    private(set) var foam: [[Spot]] = []

    /// The crayons it is mostly made of, and whether there is hardly any colour in it.
    public var chief: [RGB] { let all = used.reduce(0, +); return Self.box.indices.filter { used[$0] * 7 > all && $0 != Self.shade }.map { Self.box[$0] } }
    var clear: Bool { let own = used.indices.reduce(0) { $1 == Self.shade ? $0 : $0 + used[$1] }; return own * 6 < solid.count { $0 } }

    func spot(_ i: Int, _ j: Int) -> Spot { Spot(area.minX + (Double(i) + 0.5) * step, area.minY + (Double(j) + 0.5) * step) }
    func crayon(at spot: Spot) -> Int {
        let i = Int((spot.x - area.minX) / step), j = Int((spot.y - area.minY) / step)
        return i >= 0 && j >= 0 && i < wide && j < high ? Int(crayons[j * wide + i]) : -2
    }

    public init?(_ cup: PigmentEasel.Cup) {
        area = cup.body.insetBy(dx: -30, dy: -30)
        // A larger drawing is a bolder one, not a busier one.
        step = min(5.4, max(2.8, cup.body.height / 160))
        let w = Int((area.width / step).rounded(.up)), h = Int((area.height / step).rounded(.up))
        (wide, high) = (w, h)
        guard let page = PigmentEasel.canvas(w, h, scale: 1 / step) else { return nil }
        page.translateBy(x: -area.minX, y: -area.minY)
        PigmentEasel.put(cup, on: page)
        guard let pixels = PigmentEasel.pixels(page) else { return nil }
        var seen = (0..<(w * h)).map { i -> SIMD4<Float> in
            let a = Float(pixels.bytes[i * 4 + 3]) / 255
            return SIMD4(Float(pixels.bytes[i * 4]) / 255 * a, Float(pixels.bytes[i * 4 + 1]) / 255 * a, Float(pixels.bytes[i * 4 + 2]) / 255 * a, a)
        }
        Self.blur(&seen, w, h, 1)
        solid = seen.map { $0.w > 0.3 }
        crayons = seen.map { $0.w > 0.3 ? Self.pick(RGB(r: Double($0.x / $0.w), g: Double($0.y / $0.w), b: Double($0.z / $0.w))) : -2 }
        used = Array(repeating: 0, count: Self.box.count)
        fillEdge()
        for _ in 0..<2 { settle() }
        dropSpecks()
        for c in crayons where c >= 0 { used[Int(c)] += 1 }
        outline = trace()
        Self.blur(&seen, w, h, 1)
        lines = edges(seen)
        if let guide = cup.plate.flatMap(PlateGuide.init), guide.crowned { crown(cup, guide) }
    }

    /// The outline of a glass with white foam over it is one smooth tube. Anybody with a crayon draws three things instead: the
    /// glass up to its rim, a cloud that is wider than it, and a straw in the cloud.
    private mutating func crown(_ cup: PigmentEasel.Cup, _ guide: PlateGuide) {
        let turn = cup.degrees * .pi / 180, foot = Spot(cup.body.midX, cup.body.maxY)
        func page(_ x: Double, _ y: Double) -> Spot {
            let p = Spot(cup.picture.minX + x * cup.picture.width, cup.picture.minY + y * cup.picture.height) - foot
            return foot + Spot(p.x * cos(turn) - p.y * sin(turn), p.x * sin(turn) + p.y * cos(turn))
        }
        // How wide the picture is in every row over the rim.
        let unit = step / cup.picture.width, middle = guide.rim.midX, mouth = guide.rim.midY, half = guide.rim.width / 2
        var straw: (left: Double, right: Double, top: Double)?, top = mouth, widest = half
        for y in stride(from: (cup.body.minY - cup.picture.minY) / cup.picture.height, to: mouth, by: unit) {
            let row = stride(from: middle - half * 1.6, through: middle + half * 1.6, by: unit).filter { x in
                let at = page(x, y), i = Int((at.x - area.minX) / step), j = Int((at.y - area.minY) / step)
                return i >= 0 && j >= 0 && i < wide && j < high && solid[j * wide + i]
            }
            guard let left = row.first, let right = row.last else { continue }
            if right - left < half * 0.5, top == mouth {
                if straw == nil { straw = (left, right, y) }
            } else {
                top = min(top, y)
                widest = max(widest, (right - left) / 2)
            }
        }
        // The cloud: puffs along an arch from one side of the rim over the top to the other.
        let across = max(widest * 1.12, half * 1.3), tall = max(mouth - top, half * 0.7) * 1.04, puffs = 8
        func arch(_ t: Double) -> Spot { Spot(middle - cos(t) * across * 0.84, mouth - half * 0.1 - max(0, sin(t)) * tall * 0.80 + (sin(t) < 0 ? -sin(t) * half * 0.3 : 0)) }
        var cloud: [Spot] = []
        for k in 0..<puffs {
            let from = -0.32 + (Double.pi + 0.64) * Double(k) / Double(puffs), to = from + (Double.pi + 0.64) / Double(puffs), a = arch(from), b = arch(to)
            let along = b - a, out = Spot(along.y, -along.x), round = [0.52, 0.60, 0.50, 0.58][k % 4]
            for s in stride(from: 0.0, to: 1, by: 0.06) { cloud.append(a + along * (0.5 - 0.62 * cos(s * .pi)) + out * (sin(s * .pi) * round)) }
        }
        cloud.append(arch(Double.pi + 0.32))
        // Under the puffs the foam hangs a little over the glass.
        let hem = (0...8).map { k -> Spot in let s = Double(k) / 8, x = arch(Double.pi + 0.32).x * (1 - s) + arch(-0.32).x * s; return Spot(x, arch(-0.32).y + sin(s * .pi) * half * 0.12 + (k % 2 == 0 ? 0 : half * 0.05)) }
        let ring = cloud + hem
        func within(_ p: Spot) -> Bool {
            var odd = false, j = ring.count - 1
            for i in ring.indices {
                let a = ring[i], b = ring[j]
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { odd.toggle() }
                j = i
            }
            return odd
        }
        let (c, s) = (cos(-turn), sin(-turn)), low = hem.map(\.y).max() ?? mouth
        for j in 0..<high {
            for i in 0..<wide {
                let k = j * wide + i, d = spot(i, j) - foot
                let p = Spot((foot.x + d.x * c - d.y * s - cup.picture.minX) / cup.picture.width, (foot.y + d.x * s + d.y * c - cup.picture.minY) / cup.picture.height)
                // White where the light falls on it, cream below.
                if within(p) { solid[k] = true; crayons[k] = p.y > mouth - tall * 0.46 + (p.x - middle) * 0.35 ? Int8(Self.cream) : -1; continue }
                if p.y < mouth { solid[k] = false; crayons[k] = -2 } else if crayons[k] == -1 || crayons[k] == Int8(Self.shade), p.y < mouth + (1 - mouth) * 0.72, solid[k] {
                    crayons[k] = Int8(Self.cream)
                }
            }
        }
        used = Array(repeating: 0, count: Self.box.count)
        for c in crayons where c >= 0 { used[Int(c)] += 1 }
        // What is left of the old lines is the glass under the hem.
        func beneath(_ p: Spot) -> Bool { let d = p - foot; return (foot.y + d.x * s + d.y * c - cup.picture.minY) / cup.picture.height > low }
        lines = lines.filter { $0.allSatisfy(beneath) }
        outline = outline.flatMap { path -> [[Spot]] in
            guard let start = path.firstIndex(where: { !beneath($0) }) else { return [path] }
            return (Array(path[start...]) + path[..<start]).split { !beneath($0) }.map(Array.init).filter { $0.count > 6 }
        }
        outline.append((ring + [ring[0]]).map { page($0.x, $0.y) })
        if let straw {
            let wide = max(straw.right - straw.left, half * 0.17) / 2, at = (straw.left + straw.right) / 2, lean = half * 0.16, end = top + tall * 0.30
            for side in [-wide, wide] { foam.append(stride(from: 0.0, through: 1, by: 0.05).map { t in page(at + side + lean * (1 - t), straw.top + (end - straw.top) * t) }) }
            foam.append([page(at - wide + lean, straw.top), page(at + lean, straw.top - wide * 0.4), page(at + wide + lean, straw.top)])
        }
        // Three curls inside it, so that it is foam and not a ball.
        for (x, y, size) in [(-0.42, 0.34, 0.24), (0.30, 0.26, 0.28), (0.02, 0.62, 0.20)] {
            foam.append(stride(from: 0.0, through: 1, by: 0.05).map { t in
                let a = 0.4 + t * 5.0, r = size * half * (1 - 0.62 * t)
                return page(middle + x * across + cos(a) * r, mouth - y * tall - sin(a) * r)
            })
        }
    }

    /// The nearest crayon to a colour turned up, or -1 to leave the paper white.
    private static func pick(_ color: RGB) -> Int8 {
        var c = color.lab
        let chroma = hypot(c.y, c.z)
        // Bare glass and ice: white paper, a little blue in the shadows, and black only for what is black.
        if chroma < 0.030 || c.x > 0.55 && chroma < 0.058 && c.y * c.z > -0.0004 || c.x > 0.93 && chroma < 0.06 { return c.x > 0.84 ? -1 : c.x > 0.45 ? Int8(shade) : 20 }
        let loud = min(0.2, c.x > 0.7 ? chroma * 1.5 + 0.01 : chroma * 1.7 + 0.02) / chroma
        (c.y, c.z) = (c.y * loud, c.z * loud)
        var best = 0, least = Double.infinity
        for (i, lab) in labs.enumerated() where i != shade && i != cream {
            let d = c - lab, far = d.x * d.x * 0.45 + d.y * d.y + d.z * d.z
            if far < least { (best, least) = (i, far) }
        }
        return Int8(best)
    }

    /// The picture has a line of its own around the glass. The dark crayon draws a new one, so the colours inside run up to it.
    private mutating func fillEdge() {
        let old = crayons
        var open = [Int]()
        for j in 0..<high { for i in 0..<wide where solid[j * wide + i] && !inside(i, j) { crayons[j * wide + i] = -3; open.append(j * wide + i) } }
        for _ in 0..<5 {
            let now = crayons
            open = open.filter { k in
                guard let next = [k - 1, k + 1, k - wide, k + wide].first(where: { now.indices.contains($0) && now[$0] > -2 }) else { return true }
                crayons[k] = now[next]
                return false
            }
        }
        for k in open { crayons[k] = old[k] }
    }

    /// Every cell joins what most of its neighbours are: patches, not freckles.
    private mutating func settle() {
        let old = crayons
        var votes = [Int](repeating: 0, count: Self.box.count + 1)
        for j in 2..<max(3, high - 2) where high > 5 {
            for i in 2..<max(3, wide - 2) where wide > 5 && old[j * wide + i] > -2 {
                for k in votes.indices { votes[k] = 0 }
                for v in -2...2 { for u in -2...2 { let c = old[(j + v) * wide + i + u]; if c > -2 { votes[Int(c) + 1] += 1 } } }
                var best = 0
                for k in votes.indices where votes[k] > votes[best] { best = k }
                crayons[j * wide + i] = Int8(best - 1)
            }
        }
    }

    /// A patch too small to be worth picking up another crayon for takes the colour beside it.
    private mutating func dropSpecks() {
        var seen = [Bool](repeating: false, count: crayons.count)
        for k in crayons.indices where crayons[k] > -2 && !seen[k] {
            var patch = [k], at = 0, beside: Int8?
            seen[k] = true
            while at < patch.count {
                for next in [patch[at] - 1, patch[at] + 1, patch[at] - wide, patch[at] + wide] where crayons.indices.contains(next) {
                    if crayons[next] != crayons[k] { if crayons[next] > -2 { beside = crayons[next] } } else if !seen[next] { seen[next] = true; patch.append(next) }
                }
                at += 1
            }
            // Foam is tan; a little tan in the ice only looks like dirt.
            if patch.count < (crayons[k] == Self.tan ? 500 : 45), let beside { for cell in patch { crayons[cell] = beside } }
        }
    }

    // MARK: Lines

    /// Walks around the glass, and around every hole in it.
    private func trace() -> [[Spot]] {
        func full(_ i: Int, _ j: Int) -> Bool { i >= 0 && j >= 0 && i < wide && j < high && solid[j * wide + i] }
        var seen = [Bool](repeating: false, count: (wide + 1) * (high + 1)), paths: [[Spot]] = []
        for j in 0..<high {
            for i in 0..<wide where full(i, j) && !full(i, j - 1) && !seen[j * (wide + 1) + i] {
                // Along the cracks between the cells, the glass always on the right hand.
                var (x, y, way) = (i, j, 0), path: [Spot] = []
                repeat {
                    if way == 0 { seen[y * (wide + 1) + x] = true }
                    path.append(spot(x, y) - Spot(repeating: step / 2))
                    (x, y) = (x + [1, 0, -1, 0][way], y + [0, 1, 0, -1][way])
                    let ahead = [(x, y - 1), (x, y), (x - 1, y), (x - 1, y - 1)][way], right = [(x, y), (x - 1, y), (x - 1, y - 1), (x, y - 1)][way]
                    if full(ahead.0, ahead.1) { way = (way + 3) % 4 } else if !full(right.0, right.1) { way = (way + 1) % 4 }
                } while (x, y, way) != (i, j, 0) && path.count < 20_000
                if path.count > 24 { paths.append(Self.smooth(path + path.prefix(3), 3)) }
            }
        }
        return paths
    }

    /// Where the drawing itself changes: the rim, the surface, ice, fruit. Short and faint ones are left out.
    private func edges(_ seen: [SIMD4<Float>]) -> [[Spot]] {
        let w = wide, h = high
        func light(_ i: Int) -> SIMD3<Float> { let c = seen[i], o = 1 - c.w; return SIMD3(c.x + o, c.y + o, c.z + o) }
        var force = [Float](repeating: 0, count: w * h), gx = force, gy = force
        for j in 2..<max(3, h - 2) where h > 5 {
            for i in 2..<max(3, w - 2) where w > 5 && solid[j * w + i] {
                let k = j * w + i, x = light(k + 1) - light(k - 1), y = light(k + w) - light(k - w)
                let xx = (x * x).sum(), yy = (y * y).sum(), xy = (x * y).sum(), turn = 0.5 * atan2(2 * xy, xx - yy)
                (gx[k], gy[k], force[k]) = (cos(turn), sin(turn), (xx + yy).squareRoot())
            }
        }
        var thin = [Bool](repeating: false, count: w * h)
        let low: Float = 0.06, strong: Float = 0.15
        for j in 2..<max(3, h - 2) where h > 5 {
            for i in 2..<max(3, w - 2) where w > 5 {
                let k = j * w + i
                guard force[k] > low, inside(i, j) else { continue }
                let next = Int(gx[k].rounded()) + Int(gy[k].rounded()) * w
                thin[k] = force[k] >= force[k + next] && force[k] > force[k - next]
            }
        }
        var paths: [[Spot]] = []
        let around = [1, w + 1, w, w - 1, -1, -w - 1, -w, -w + 1]
        for k in thin.indices where thin[k] && force[k] > strong {
            var arms: [[Int]] = []
            thin[k] = false
            for _ in 0..<2 {
                var arm: [Int] = [], at = k, way: Int?
                while let next = around.indices.filter({ n in thin[at + around[n]] && way.map { abs(($0 - n + 12) % 8 - 4) < 3 } != false })
                    .min(by: { a, b in way.map { abs((a - $0 + 12) % 8 - 4) < abs((b - $0 + 12) % 8 - 4) } ?? false }) {
                    at += around[next]
                    way = next
                    thin[at] = false
                    arm.append(at)
                }
                arms.append(arm)
            }
            let whole = arms[0].reversed() + [k] + arms[1]
            // Long ones, and short ones that lead somewhere; a short curl is a glint, and glints are left to the paper.
            let ends = spot(whole[0] % w, whole[0] / w) - spot(whole[whole.count - 1] % w, whole[whole.count - 1] / w)
            if whole.count > 26 || whole.count > 14 && length(ends) > Double(whole.count) * step * 0.4 { paths.append(Self.smooth(whole.map { spot($0 % w, $0 / w) }, 4)) }
        }
        return paths
    }

    /// Clear of the outline, which is drawn for itself.
    private func inside(_ i: Int, _ j: Int) -> Bool {
        for (u, v) in [(4, 0), (-4, 0), (0, 4), (0, -4), (3, 3), (-3, 3), (3, -3), (-3, -3)] {
            let x = i + u, y = j + v
            if x < 0 || y < 0 || x >= wide || y >= high || !solid[y * wide + x] { return false }
        }
        return true
    }

    private static func smooth(_ path: [Spot], _ reach: Int) -> [Spot] {
        stride(from: 0, to: path.count, by: 2).map { i in
            let part = path[max(0, i - reach)...min(path.count - 1, i + reach)]
            return part.reduce(.zero, +) / Double(part.count)
        }
    }

    private static func blur(_ values: inout [SIMD4<Float>], _ w: Int, _ h: Int, _ reach: Int) {
        for (count, lines, along, jump) in [(w, h, 1, w), (h, w, w, 1)] {
            let old = values
            for line in 0..<lines {
                for k in reach..<max(reach + 1, count - reach) where count > 2 * reach {
                    var sum = SIMD4<Float>.zero
                    for q in -reach...reach { sum += old[line * jump + (k + q) * along] }
                    values[line * jump + k * along] = sum / Float(2 * reach + 1)
                }
            }
        }
    }
}
