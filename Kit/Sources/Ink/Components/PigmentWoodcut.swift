import Catalog
import CoreGraphics
import Foundation

/// Two blocks for 木刻: the black one, and one flat colour laid a little beside it. Nothing here has a grey or a soft edge;
/// what is in between is said with the width of a cut.
extension PigmentEasel {
    public struct Block: Sendable {
        public let ink: RGB, paper: RGB
        public init(ink: RGB, paper: RGB) { (self.ink, self.paper) = (ink, paper) }
    }

    // MARK: The light behind the glasses

    /// Rays cut out of the block. They only depend on the height of the page, so the page can show them before it is painted.
    public static func burst(_ block: Block, on page: CGContext, tall: Double) {
        let far = 1900.0, middle = CGPoint(x: 540, y: tall - 612)
        var dice = PigmentDice(14)
        func at(_ angle: Double, _ d: Double) -> CGPoint { CGPoint(x: middle.x + cos(angle) * d, y: middle.y + sin(angle) * d) }
        func fill(_ points: [CGPoint], _ color: RGB) {
            page.ink(color)
            page.addLines(between: points)
            page.closePath()
            page.fillPath()
        }
        /// One cut along a ray: it enters as a point, widens, and stops short.
        func cut(_ angle: Double, _ from: Double, _ length: Double, _ width: Double, _ color: RGB) {
            let steps = 5, along = CGVector(dx: cos(angle), dy: sin(angle))
            var left: [CGPoint] = [], right: [CGPoint] = []
            for step in 0...steps {
                let t = Double(step) / Double(steps), d = from + length * t
                let half = step == 0 ? 0 : width * pow(sin(.pi * min(1, t * 0.62 + 0.05)), 0.8) * (step == steps ? 0.35 : 0.8 + 0.4 * dice.next())
                left.append(CGPoint(x: middle.x + along.dx * d - along.dy * half, y: middle.y + along.dy * d + along.dx * half))
                right.append(CGPoint(x: middle.x + along.dx * d + along.dy * half, y: middle.y + along.dy * d - along.dx * half))
            }
            fill(left + right.reversed(), color)
        }
        page.ink(block.paper)
        page.fill(CGRect(x: 0, y: 0, width: across, height: tall))
        let shares = (0..<17).map { _ in 0.55 + dice.next() * 1.1 }, whole = shares.reduce(0, +)
        var angle = dice.next() * 0.4
        for share in shares {
            let cell = share / whole * 2 * .pi, ray = angle + cell * (0.5 + 0.12 * (dice.next() - 0.5)), start = 60 + dice.next() * dice.next() * 300
            // What is left standing between two rays. Its sides are cut in long strokes, each begun again a little further in.
            func side() -> [(Double, Double)] {
                var points: [(Double, Double)] = [], d = start
                while d < far {
                    let end = d + 120 + dice.next() * 380, wide = cell * (0.2 + 0.24 * smooth(120, 900, end)) * (0.7 + 0.55 * dice.next())
                    let step = wide * (0.25 + 0.55 * dice.next()), back = dice.next() < 0.7 ? 20 + dice.next() * 120 : -4
                    points += [(wide, end), (wide - step, end - back)]
                    d = end - max(0, back) * 0.5
                }
                return points
            }
            let left = side(), right = side()
            fill([at(ray, start)] + left.map { at(ray - $0.0, $0.1) } + right.reversed().map { at(ray + $0.0, $0.1) }, block.ink)
            // Light let into it, and ridges left in the light beside it.
            for _ in 0..<(2 + Int(cell * 10 * dice.next() + 2 * dice.next())) {
                cut(ray + (dice.next() - 0.5) * cell * 0.8, start + 90 + dice.next() * 640, 110 + dice.next() * 330, 2 + dice.next() * dice.next() * 13, block.paper)
            }
            for _ in 0..<(1 + Int(dice.next() * 3 + cell * 3)) {
                cut(angle + (dice.next() - 0.5) * cell * 0.4, 110 + dice.next() * 560, 100 + dice.next() * 340, 2 + dice.next() * dice.next() * 10, block.ink)
            }
            // Where the tool skipped over the wood.
            for _ in 0..<Int(cell * 46) {
                cut(ray + (dice.next() - 0.5) * cell, 200 + dice.next().squareRoot() * 900, 8 + dice.next() * 46, 0.7 + dice.next() * 1.1, block.paper)
            }
            angle += cell
        }
        // The block goes on below the light, and it broke off roughly.
        var x = 0.0, foot = [CGPoint(x: 0, y: tall + 4)]
        while x < across {
            let next = x + 18 + dice.next() * 70, rise = 6 + dice.next() * 16
            foot += [CGPoint(x: x, y: tall - rise), CGPoint(x: next, y: tall - rise - (dice.next() - 0.5) * 8)]
            if dice.next() < 0.35 { foot += [CGPoint(x: next + 3, y: tall - rise - 14 - dice.next() * 30), CGPoint(x: next + 9, y: tall - 6)] }
            x = next + 6
        }
        fill(foot + [CGPoint(x: across, y: tall + 4)], block.ink)
    }

    // MARK: A glass

    /// Cuts one glass: a heavy outline, lines that follow the drawing, gouges through the shadows, and its colour out of register.
    public func carve(_ cup: Cup, _ block: Block, seed: Int) {
        // A larger glass is cut with a larger knife.
        let size = scale * min(1.6, max(0.92, cup.body.height / 470))
        let guide = cup.plate.flatMap(PlateGuide.init), liquid = guide?.liquid(), spot = guide.map { Self.spot($0.colours, on: block.paper) } ?? Self.spot([cup.color], on: block.paper)
        each(cup, pad: 30) { film in
            let w = film.width, h = film.height, n = w * h
            // The second block is cut for the drink alone. What hangs on the rim is for the black one.
            let wet = liquid.flatMap { cover($0, of: cup, pad: 30, w, h) }
            var solid = [Float](repeating: 0, count: n), light = solid, chroma = solid
            film.bytes.withUnsafeBufferPointer { p in
                for i in 0..<n {
                    let a = Float(p[i * 4 + 3]) / 255, r = Float(p[i * 4]), g = Float(p[i * 4 + 1]), b = Float(p[i * 4 + 2])
                    solid[i] = min(1, a / 0.42)
                    light[i] = a * (r * 0.3 + g * 0.59 + b * 0.11) / 255 + 1 - a
                    chroma[i] = a * (max(r, g, b) - min(r, g, b)) / 255
                }
            }
            let fine = Self.box(light, w, h, 1.3 * size), wide = Self.box(light, w, h, 4.4 * size), tone = Self.box(light, w, h, 3.6 * size)
            let body = Self.box(solid, w, h, 2.6 * size), room = Self.box(solid, w, h, 11 * scale)
            chroma = Self.box(chroma, w, h, 2 * size)
            let (line, limit) = Self.lines(fine, wide, body, w, h, size)
            let dyed = spot == nil ? 2 : min(0.36, max(0.07, Self.divide(chroma, wet ?? body)))
            // Clear glass has a shadow side too: its own darkest places are gouged like the depths of a dark drink.
            let lift = Self.lift(tone, chroma, body, dyed)

            var black = [UInt8](repeating: 0, count: n), colour = black
            let slant = [0.5, 1.0, 0.3, 1.2, 0.7, 0.4][seed % 6], ca = cos(slant), sa = sin(slant), pitch = 14 * size, own = Double(seed)
            let slip = Int((5 * scale).rounded()) * (w + 1), shade = Int((2.6 * size).rounded()) * (w + 1)
            for y in 0..<h {
                for x in 0..<w {
                    let i = y * w + x, b = body[i]
                    guard b > 0.02 else { continue }
                    let dx = Double(x), dy = Double(y), rough = Float(Self.grain(dx / scale / 5, dy / scale / 5) - 0.5)
                    // A comb of tapering gouges: where the tone gets darker the black between them gets wider.
                    let u = (dx * ca + dy * sa) / pitch + (Self.grain(dx / size / 60, dy / size / 60 + own * 7) - 0.5) * 1.2, tooth = u.rounded(.down)
                    let ridge = Float(abs((u - tooth) * 2 - 1)), stroke = Float(Self.grain((dy * ca - dx * sa) / size / 34 + tooth * 17, tooth * 5.3 + own) - 0.5)
                    let t = tone[i], edge = b > 0.2 + 0.12 * rough && body[min(n - 1, i + shade)] < 0.74 + 0.2 * rough
                    if edge || (b > 0.5 && (line[i] < limit * (1 + 0.5 * rough) || t < lift + 0.13 + 0.36 * ridge + 0.2 * stroke)) { black[i] = 1 }
                    let from = max(0, i - slip)
                    if body[from] > 0.4, wet.map({ $0[from] > 0.5 }) ?? true, chroma[from] > dyed, t < 1.08 - 0.3 * ridge + 0.25 * stroke { colour[i] = 1 }
                }
            }
            let speck = scale * scale
            Self.sweep(&black, w, h, 1, under: Int(70 * speck))
            Self.sweep(&black, w, h, 0, under: Int(24 * speck))
            Self.sweep(&colour, w, h, 1, under: Int(120 * speck))
            Self.sweep(&colour, w, h, 0, under: Int(30 * speck))

            let key = Self.crisp(black, w, h), tint = Self.crisp(colour, w, h)
            func bytes(_ c: RGB) -> SIMD3<Float> { SIMD3(Float(c.r), Float(c.g), Float(c.b)) * 255 }
            let ink = bytes(block.ink), paper = bytes(block.paper), flat = bytes(spot ?? block.paper)
            film.bytes.withUnsafeMutableBufferPointer { p in
                for y in 0..<h {
                    for x in 0..<w {
                        let i = y * w + x
                        // The glass stands in a little light of its own, whatever is behind it.
                        let clear = room[i] > 0.12 && Double(room[i]) > 0.08 + 0.22 * Self.grain(Double(x) / scale / 16 + own * 9, Double(y) / scale / 16)
                        var c = paper + (flat - paper) * tint[i]
                        c += (ink - c) * key[i]
                        for k in 0..<3 { p[i * 4 + k] = UInt8(min(255, max(0, c[k]))) }
                        p[i * 4 + 3] = clear || body[i] > 0.3 ? 255 : UInt8(max(key[i], tint[i]) * 255)
                    }
                }
            }
        }
    }

    /// Printer's inks by the hue they stand for. A drink is printed in the one between its two neighbours.
    private static let inks: [(hue: Double, color: RGB)] = [
        (0, RGB(hex: "#D22228")), (19, RGB(hex: "#DC2A22")), (25, RGB(hex: "#EC5418")), (33, RGB(hex: "#F27A16")), (42, RGB(hex: "#F6A612")), (51, RGB(hex: "#FAD02C")),
        (65, RGB(hex: "#CACA2C")), (78, RGB(hex: "#86B032")), (100, RGB(hex: "#4E9640")), (165, RGB(hex: "#12899A")), (205, RGB(hex: "#1C78C4")), (265, RGB(hex: "#7042A0")), (325, RGB(hex: "#D4346E")),
        (360, RGB(hex: "#D22228"))
    ]

    /// The one colour a drink is printed in: its own hue at full voice, thinner for a pale one, and none at all for water.
    static func spot(_ colours: [RGB], on paper: RGB) -> RGB? {
        var x = 0.0, y = 0.0, all = 0.0
        for c in colours {
            let high = max(c.r, c.g, c.b), span = high - min(c.r, c.g, c.b)
            guard span > 0 else { continue }
            let hue = (high == c.r ? (c.g - c.b) / span : high == c.g ? 2 + (c.b - c.r) / span : 4 + (c.r - c.g) / span) * .pi / 3
            x += cos(hue) * span
            y += sin(hue) * span
            all += span
        }
        let voice = all / Double(max(1, colours.count))
        guard voice > 0.085 else { return nil }
        let turn = atan2(y, x) * 180 / .pi, hue = turn < 0 ? turn + 360 : turn, k = inks.indices.dropFirst().first { hue <= inks[$0].hue } ?? inks.count - 1
        let ink = inks[k - 1].color.mix(inks[k].color, (hue - inks[k - 1].hue) / (inks[k].hue - inks[k - 1].hue))
        return paper.mix(ink, 0.45 + 0.55 * PigmentEasel.smooth(0.1, 0.32, voice))
    }

    /// How much of every pixel of a film from `each` a picture of the same drink covers.
    private func cover(_ image: CGImage, of cup: Cup, pad: Double, _ w: Int, _ h: Int) -> [Float]? {
        guard let page = Self.canvas(w, h, scale: scale) else { return nil }
        Self.put(image, in: cup.picture.offsetBy(dx: pad - cup.body.minX, dy: pad - cup.body.minY), on: page)
        return Self.pixels(page).map { film in (0..<w * h).map { Float(film.bytes[$0 * 4 + 3]) / 255 } }
    }

    /// How much darker each spot is than what surrounds it, gathered along the way the drawing runs so that a line stays whole;
    /// and how dark is dark enough here, so that a clear drink gets its lines too.
    private static func lines(_ fine: [Float], _ wide: [Float], _ body: [Float], _ w: Int, _ h: Int, _ size: Double) -> ([Float], Float) {
        let n = w * h
        var xx = [Float](repeating: 0, count: n), yy = xx, xy = xx, line = xx
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x, gx = fine[i + 1] - fine[i - 1], gy = fine[i + w] - fine[i - w]
                (xx[i], yy[i], xy[i]) = (gx * gx, gy * gy, gx * gy)
            }
        }
        xx = box(xx, w, h, 3 * size)
        yy = box(yy, w, h, 3 * size)
        xy = box(xy, w, h, 3 * size)
        var sum: Float = 0, count: Float = 1
        let reach = Float(1.7 * size)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                guard body[i] > 0.3 else { continue }
                let angle = 0.5 * atan2(2 * xy[i], xx[i] - yy[i]) + .pi / 2, dx = cos(angle) * reach, dy = sin(angle) * reach
                var all: Float = 0
                for k in -6...6 {
                    let j = min(h - 1, max(0, y + Int((dy * Float(k)).rounded()))) * w + min(w - 1, max(0, x + Int((dx * Float(k)).rounded())))
                    all += fine[j] - wide[j]
                }
                line[i] = all / 13
                if body[i] > 0.97 { sum += line[i] * line[i]; count += 1 }
            }
        }
        return (line, -min(0.05, max(0.011, (sum / count).squareRoot() * 0.95)))
    }

    /// The value that best parts what is coloured from what is clear.
    private static func divide(_ values: [Float], _ body: [Float]) -> Float {
        var bins = [Double](repeating: 0, count: 64), count = 0.0, sum = 0.0
        for i in values.indices where body[i] > 0.6 {
            let bin = min(63, Int(values[i] * 64))
            bins[bin] += 1
            count += 1
            sum += Double(bin)
        }
        var below = 0.0, low = 0.0, best = 0.0, at = 0
        for bin in 0..<63 {
            below += bins[bin]
            low += Double(bin) * bins[bin]
            guard below > 0, below < count else { continue }
            let gap = low / below - (sum - low) / (count - below), apart = below * (count - below) * gap * gap
            if apart > best { (best, at) = (apart, bin) }
        }
        return Float(at + 1) / 64
    }

    /// How much lighter than usual a shadow may be in this glass: nothing for one full of colour, and for a clear one enough to
    /// bring in the darkest part of it.
    private static func lift(_ tone: [Float], _ chroma: [Float], _ body: [Float], _ dyed: Float) -> Float {
        var bins = [Int](repeating: 0, count: 64), count = 0, coloured = 0
        for i in tone.indices where body[i] > 0.97 {
            bins[min(63, Int(tone[i] * 64))] += 1
            count += 1
            if chroma[i] > dyed { coloured += 1 }
        }
        var below = 0, dark = 0
        while dark < 63, below * 30 <= count { below += bins[dark]; dark += 1 }
        return min(0.5, max(0, Float(dark) / 64 - 0.34)) * Float(1 - smooth(0.12, 0.28, Double(coloured) / Double(max(1, count))))
    }

    /// Clears away islands of `kind` too small to have been cut on purpose.
    private static func sweep(_ marks: inout [UInt8], _ w: Int, _ h: Int, _ kind: UInt8, under least: Int) {
        var seen = [Bool](repeating: false, count: w * h), island: [Int] = []
        for start in 0..<(w * h) where marks[start] == kind && !seen[start] {
            island.removeAll(keepingCapacity: true)
            island.append(start)
            seen[start] = true
            var next = 0
            while next < island.count {
                let i = island[next], x = i % w, y = i / w
                next += 1
                for v in max(0, y - 1)...min(h - 1, y + 1) {
                    for u in max(0, x - 1)...min(w - 1, x + 1) {
                        let j = v * w + u
                        if !seen[j], marks[j] == kind { seen[j] = true; island.append(j) }
                    }
                }
            }
            if island.count < least { for i in island { marks[i] = 1 - kind } }
        }
    }

    /// A plate of ones and noughts without the stairs along its edges.
    private static func crisp(_ marks: [UInt8], _ w: Int, _ h: Int) -> [Float] {
        box(marks.map(Float.init), w, h, 1, times: 1).map { min(1, max(0, ($0 - 0.5) * 2.2 + 0.5)) }
    }

    /// A quick blur: `times` running means of `reach` pixels to either side.
    private static func box(_ values: [Float], _ w: Int, _ h: Int, _ reach: Double, times: Int = 2) -> [Float] {
        let r = max(1, Int(reach.rounded())), share = 1 / Float(2 * r + 1)
        var from = values, to = values, sums = [Float](repeating: 0, count: w)
        for _ in 0..<times {
            from.withUnsafeBufferPointer { a in
                to.withUnsafeMutableBufferPointer { b in
                    for y in 0..<h {
                        let row = y * w
                        var sum: Float = 0
                        for k in -r...r { sum += a[row + min(w - 1, max(0, k))] }
                        for x in 0..<w {
                            b[row + x] = sum * share
                            sum += a[row + min(w - 1, x + r + 1)] - a[row + max(0, x - r)]
                        }
                    }
                }
            }
            // Down the page row by row, all columns at once.
            to.withUnsafeBufferPointer { a in
                from.withUnsafeMutableBufferPointer { b in
                    sums.withUnsafeMutableBufferPointer { sums in
                        for x in 0..<w { sums[x] = 0 }
                        for k in -r...r { let row = min(h - 1, max(0, k)) * w; for x in 0..<w { sums[x] += a[row + x] } }
                        for y in 0..<h {
                            let row = y * w, enter = min(h - 1, y + r + 1) * w, leave = max(0, y - r) * w
                            for x in 0..<w { b[row + x] = sums[x] * share; sums[x] += a[enter + x] - a[leave + x] }
                        }
                    }
                }
            }
        }
        return from
    }
}
