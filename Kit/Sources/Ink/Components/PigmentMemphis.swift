import CoreGraphics
import Foundation

/// Flat shapes, loud patterns and the plinths stacked from them. Everything is a path, so it is crisp at any size.
/// Measured in the units of `PigmentEasel`.
public struct MemphisBrush {
    public enum Fill: Sendable {
        case flat(RGB)
        case stripes(RGB, RGB, Double), checks(RGB, RGB, Double), dots(RGB, RGB, Double), grid(RGB, RGB, Double)
        /// The ground, and the colour of what lies on it.
        case squiggles(RGB, RGB, Double)
    }
    /// What stands behind a glass.
    public enum Form: Sendable { case disc, triangle, funnel, square, arch, burst, bloom, diamond }
    /// What a glass stands on.
    public enum Plinth: Sendable { case drum, box, bowl, steps, foot, tower }

    let page: CGContext
    public init(_ page: CGContext) { self.page = page }

    public func lay(_ path: CGPath, _ fill: Fill) {
        let box = path.boundingBoxOfPath
        page.saveGState()
        defer { page.restoreGState() }
        func ground(_ color: RGB) { page.ink(color); page.addPath(path); page.fillPath() }
        func within(_ color: RGB) { page.addPath(path); page.clip(); page.ink(color) }
        switch fill {
        case .flat(let color): ground(color)
        case .stripes(let a, let b, let step):
            ground(a); within(b)
            // An odd number of stripes, so both ends look alike.
            let n = max(1, Int((box.width / step - 1) / 2)) * 2 + 1, w = box.width / Double(n)
            for i in stride(from: 0, to: n, by: 2) { page.fill(CGRect(x: box.minX + Double(i) * w, y: box.minY, width: w, height: box.height)) }
        case .checks(let a, let b, let step):
            ground(a); within(b)
            let n = max(1, Int((box.width / step / 2).rounded())) * 2, w = box.width / Double(n)
            for i in 0..<n { for j in 0...Int(box.height / w) where (i + j) % 2 == 0 {
                page.fill(CGRect(x: box.minX + Double(i) * w, y: box.minY + Double(j) * w, width: w, height: w))
            } }
        case .dots(let a, let b, let step):
            ground(a); within(b)
            let n = max(1, Int((box.width / step).rounded())), w = box.width / Double(n), r = w * 0.27
            for j in 0...Int(box.height / w * 2) { for i in 0...n {
                let x = box.minX + (Double(i) + (j % 2 == 0 ? 0.5 : 0)) * w, y = box.minY + (Double(j) * 0.5 + 0.42) * w
                page.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            } }
        case .grid(let a, let b, let step):
            ground(a); within(b)
            let n = max(1, Int((box.width / step).rounded())), w = box.width / Double(n), line = w * 0.17
            for i in 0...n { page.fill(CGRect(x: box.minX + Double(i) * w - line / 2, y: box.minY, width: line, height: box.height)) }
            for j in 0...Int(box.height / w + 1) { page.fill(CGRect(x: box.minX, y: box.minY + (Double(j) + 0.5) * w - line / 2, width: box.width, height: line)) }
        case .squiggles(let a, let b, let step):
            ground(a); within(b)
            var dice = PigmentDice(31)
            // Whole ones only, in as many rows as fit.
            let n = max(2, Int((box.width / step).rounded())), w = box.width / Double(n), rows = max(1, Int((box.height / w / 0.84).rounded())), h = box.height / Double(rows)
            for j in 0..<rows { for i in 0..<(n - j % 2) {
                let at = CGPoint(x: box.minX + (Double(i) + (j % 2 == 0 ? 0.5 : 1)) * w, y: box.minY + (Double(j) + 0.5) * h)
                stroke(squiggle(at, length: min(w, h) * 0.74, turn: dice.next() * 6.28), w * 0.13)
            } }
        }
    }

    // MARK: Squiggles

    /// A short worm, bent a little as a whole and with a wave in it. The points run along its middle.
    public func squiggle(_ at: CGPoint, length: Double, turn: Double) -> [CGPoint] {
        (0...20).map { i in
            let t = Double(i) / 20 - 0.5, side = sin(t * 10.4) * length * 0.135 + (t * t - 0.08) * length * 0.5
            return CGPoint(x: at.x + cos(turn) * t * length - sin(turn) * side, y: at.y + sin(turn) * t * length + cos(turn) * side)
        }
    }

    public func stroke(_ line: [CGPoint], _ width: Double) {
        page.setLineWidth(width)
        page.addLines(between: line)
        page.strokePath()
    }

    // MARK: Behind a glass

    /// `r` is half of the room to the sides; `foot` is where the glass stands, and nothing here goes much below it.
    public static func shape(_ form: Form, at c: CGPoint, r: Double, top: Double, foot: Double, tilt: Double) -> CGPath {
        let path = CGMutablePath()
        switch form {
        case .disc: path.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        case .triangle:
            path.addLines(between: [CGPoint(x: c.x, y: min(top, foot - r * 1.75)), CGPoint(x: c.x + r, y: foot), CGPoint(x: c.x - r, y: foot)])
            path.closeSubpath()
        case .funnel:
            path.addLines(between: [CGPoint(x: c.x - r, y: top), CGPoint(x: c.x + r, y: top), CGPoint(x: c.x, y: max(foot, top + r * 1.75))])
            path.closeSubpath()
        case .square, .diamond:
            let turn = (form == .square ? 45 + tilt * 9 : 0) * .pi / 180, far = form == .square ? min(r * 1.28, (foot - top) * 0.67) : r * 1.06
            path.addLines(between: (0..<4).map { i in
                let a = turn + Double(i) * .pi / 2
                return CGPoint(x: c.x + cos(a) * far, y: c.y + sin(a) * far * (form == .square ? 1 : 1.1))
            })
            path.closeSubpath()
        case .arch:
            let w = r * 0.92
            path.move(to: CGPoint(x: c.x - w, y: foot))
            path.addLine(to: CGPoint(x: c.x - w, y: top + w))
            path.addArc(center: CGPoint(x: c.x, y: top + w), radius: w, startAngle: .pi, endAngle: 0, clockwise: false)
            path.addLine(to: CGPoint(x: c.x + w, y: foot))
            path.closeSubpath()
        case .burst:
            path.addLines(between: (0..<28).map { i in
                let a = Double(i) * .pi / 14, d = i % 2 == 0 ? r * 1.04 : r * 0.8
                return CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d)
            })
            path.closeSubpath()
        case .bloom:
            path.addLines(between: (0..<180).map { i in
                let a = Double(i) * .pi / 90, d = r * (0.94 + 0.09 * cos(a * 8))
                return CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d)
            })
            path.closeSubpath()
        }
        return path
    }

    // MARK: Under a glass

    /// Where a glass touches the ground: the middle of its foot and how wide that is, in shares of its painted part.
    public static func stance(_ cup: CupCutout) -> (middle: Double, width: Double) {
        let w = 160, h = max(1, cup.image.height * w / max(1, cup.image.width))
        guard let film = PigmentEasel.canvas(w, h, scale: 1) else { return (0.5, 0.6) }
        PigmentEasel.put(cup.image, in: CGRect(x: 0, y: 0, width: w, height: h), on: film)
        guard let pixels = PigmentEasel.pixels(film) else { return (0.5, 0.6) }
        let foot = cup.bounds.maxY * Double(h), deep = cup.bounds.height * Double(h) * 0.07
        var left = w, right = -1
        for y in max(0, Int(foot - deep))..<min(h, max(1, Int(foot))) {
            for x in 0..<w where pixels.bytes[(y * w + x) * 4 + 3] > 70 { (left, right) = (min(left, x), max(right, x)) }
        }
        guard right > left else { return (0.5, 0.6) }
        let across = cup.bounds.width * Double(w)
        return ((Double(left + right + 1) / 2 - cup.bounds.minX * Double(w)) / across, Double(right - left + 1) / across)
    }

    /// The glass stands at `foot`, on the top of a cap in one colour; under it a body in one or two patterns that ends at `floor`.
    /// The cap is seen a little from above, as the glasses are.
    public func plinth(_ kind: Plinth, x: Double, foot: Double, floor: Double, width: Double, stance: Double, cap: RGB, fills: [Fill]) {
        let half = width / 2, deep = max(stance * 0.2, 20), top = foot - deep * 0.62, front = top + deep, edge = 24.0, under = front + edge
        // Shade goes warm, so that yellow turns to amber and not to mud.
        let bright = cap.mix(RGB(hex: "#FFFFFF"), 0.38), shade = RGB(r: cap.r * 0.84, g: cap.g * 0.68, b: cap.b * 0.62)
        func quad(_ y0: Double, _ w0: Double, _ y1: Double, _ w1: Double) -> CGPath {
            let path = CGMutablePath()
            path.addLines(between: [CGPoint(x: x - w0, y: y0), CGPoint(x: x + w0, y: y0), CGPoint(x: x + w1, y: y1), CGPoint(x: x - w1, y: y1)])
            path.closeSubpath()
            return path
        }
        /// An upright tube, round at the foot.
        func tube(_ y0: Double, _ y1: Double, _ w: Double) -> CGPath {
            let path = CGMutablePath(), k = deep / 2
            path.move(to: CGPoint(x: x - w, y: y0))
            path.addLine(to: CGPoint(x: x - w, y: y1))
            path.addCurve(to: CGPoint(x: x + w, y: y1), control1: CGPoint(x: x - w, y: y1 + k * 1.33), control2: CGPoint(x: x + w, y: y1 + k * 1.33))
            path.addLine(to: CGPoint(x: x + w, y: y0))
            path.closeSubpath()
            return path
        }
        let round = kind == .drum || kind == .bowl
        switch kind {
        // Its round foot comes nearer than its sides, and ends on the floor too.
        case .drum: lay(tube(top + deep / 2, max(under, floor - deep / 2), half * 0.8), fills[0])
        case .box: lay(quad(under - 1, half * 0.84, floor, half * 0.84), fills[0])
        case .bowl:
            let path = CGMutablePath(), start = top + deep / 2, h = floor - start
            path.move(to: CGPoint(x: x - half * 0.9, y: start))
            path.addCurve(to: CGPoint(x: x, y: floor + 4), control1: CGPoint(x: x - half * 0.9, y: start + h * 0.72), control2: CGPoint(x: x - half * 0.5, y: floor + 4))
            path.addCurve(to: CGPoint(x: x + half * 0.9, y: start), control1: CGPoint(x: x + half * 0.5, y: floor + 4), control2: CGPoint(x: x + half * 0.9, y: start + h * 0.72))
            path.closeSubpath()
            lay(path, fills[0])
        case .steps:
            // A low one has no room for a step.
            let step = floor - under > 110 ? under + (floor - under) * 0.45 : floor
            lay(quad(under - 1, half * 0.76, step, half * 0.76), fills[0])
            if step < floor { lay(quad(step, half * 1.02, floor, half * 1.02), fills[1]) }
        case .foot: lay(quad(under - 1, half * 0.5, floor, half * 1.04), fills[0])
        case .tower:
            // Every second storey is a thin slab.
            let slab = 26.0, thick = (floor - under - slab * Double(fills.count / 2)) / Double((fills.count + 1) / 2), widths = [0.74, 1.0, 0.86, 1.12, 0.98]
            var y = under
            for (i, fill) in fills.enumerated() {
                let next = y + (i % 2 == 0 ? thick : slab), w = half * widths[i % widths.count]
                lay(quad(y - 1, w, next, w), fill)
                y = next
            }
        }
        // The cap, its lit top, and the glass's own shadow falling to one side of it.
        if round {
            lay(tube(top + deep / 2, front - deep / 2 + edge, half), .flat(cap))
            lay(CGPath(ellipseIn: CGRect(x: x - half, y: top, width: width, height: deep), transform: nil), .flat(bright))
        } else {
            lay(quad(front - 1, half, under, half), .flat(cap))
            lay(quad(top, half * 0.86, front, half), .flat(bright))
        }
        page.saveGState()
        page.addPath(round ? CGPath(ellipseIn: CGRect(x: x - half, y: top, width: width, height: deep), transform: nil) : quad(top, half * 0.86, front, half))
        page.clip()
        page.ink(shade)
        page.fillEllipse(in: CGRect(x: x - stance * 0.5, y: foot - deep * 0.56, width: stance * 1.18, height: deep * 0.64))
        page.restoreGState()
    }
}

extension PigmentEasel {
    /// A glass as a screen print: its picture in five flat inks at the most, a black line round it and a hard black shadow to
    /// the lower right. What is clear in it is one more flat ink, thin enough for the shape behind it to show.
    public func poster(_ cup: Cup, ink: RGB, line: Double = 5, shadow: Double = 8) {
        each(cup, pad: line + shadow + 4) { film in
            let w = film.width, h = film.height, all = w * h, k = scale
            // Broad shapes only: the grain of the watercolour goes before the inks are chosen.
            var planes = [[Float]](repeating: .init(repeating: 0, count: all), count: 4)
            for at in 0..<all {
                let a = Float(film.bytes[at * 4 + 3]) / 255
                for c in 0..<3 { planes[c][at] = Float(film.bytes[at * 4 + c]) / 255 * a }
                planes[3][at] = a
            }
            let sharp = planes[3]
            for c in 0..<4 { planes[c] = Self.soft(planes[c], w, h, max(1, Int(2.8 * k))) }
            var spots = [SIMD3<Float>](repeating: .zero, count: all), sample: [SIMD3<Float>] = []
            for at in 0..<all where planes[3][at] > 0.05 {
                let a = planes[3][at], c = RGB(r: Double(planes[0][at] / a), g: Double(planes[1][at] / a), b: Double(planes[2][at] / a)).lab
                spots[at] = SIMD3(Float(c.x) * 0.8, Float(c.y) * 1.6, Float(c.z) * 1.6)
                if sharp[at] > 0.9, at % 7 == 0 { sample.append(spots[at]) }
            }
            var inks = Self.inks(sample, 5)
            guard !inks.isEmpty else { return }
            inks.sort { $0.x < $1.x }
            // One coat for each ink, its edge pulled smooth; the last is clear glass.
            var coats = [[Float]](repeating: .init(repeating: 0, count: all), count: inks.count + 1)
            for at in 0..<all where sharp[at] > 0.3 {
                var best = inks.count, far = Float.infinity
                if sharp[at] > 0.93 { for (i, ink) in inks.enumerated() { let d = spots[at] - ink, e = (d * d).sum(); if e < far { (far, best) = (e, i) } } }
                coats[best][at] = 1
            }
            for i in coats.indices { coats[i] = Self.soft(coats[i], w, h, max(1, Int(3.4 * k))) }
            let flats = inks.map { lab -> SIMD4<Float> in
                let c = SIMD3(Double(lab.x) / 0.8, Double(lab.y) / 1.6, Double(lab.z) / 1.6), chroma = hypot(c.y, c.z)
                // Print is louder than watercolour; white stays white.
                let gain = chroma < 0.02 ? 0.6 : min(1.35, 0.23 / chroma), rgb = RGB(lab: [c.x > 0.8 ? min(0.99, c.x + 0.05) : c.x, c.y * gain, c.z * gain])
                return SIMD4(Float(rgb.r), Float(rgb.g), Float(rgb.b), 1)
            } + [SIMD4(0.5, 0.496, 0.485, 0.5)]
            // How far every spot is from the glass, for the line round it.
            var body = sharp.map { $0 > 0.3 ? Float(1) : 0 }
            body = Self.soft(body, w, h, max(1, Int(k * 3)))
            var near = Self.reach(body.map { $0 > 0.5 }, w, h)
            for at in 0..<all { near[at] = min(near[at], 40) }
            near = Self.soft(near, w, h, 1)
            let off = Int((shadow * k).rounded()), thick = Float(line * k), black = SIMD4(Float(ink.r), Float(ink.g), Float(ink.b), 1)
            func outer(_ at: Int) -> Float { min(1, max(0, thick - near[at] + 0.5)) }
            for y in 0..<h {
                for x in 0..<w {
                    let at = y * w + x
                    var out = SIMD4<Float>.zero
                    // Premultiplied from here, from the bottom up: shadow, line, inks.
                    if x >= off, y >= off { out = black * outer(at - off * w - off) }
                    let edge = outer(at), inside = min(1, max(0, (body[at] - 0.5) * 9 + 0.5))
                    if edge > 0 {
                        // The thickest coat wins; where two are alike lies the soft line between them.
                        var first = 0, second = 1
                        if coats[1][at] > coats[0][at] { (first, second) = (1, 0) }
                        for i in 2..<max(2, coats.count) {
                            if coats[i][at] > coats[first][at] { (first, second) = (i, first) } else if coats[i][at] > coats[second][at] { second = i }
                        }
                        let share = min(0.5, (coats[first][at] - coats[second][at]) * 4), flat = flats[second] + (flats[first] - flats[second]) * (0.5 + share)
                        // The shadow does not show through the glass that throws it.
                        out = out * (1 - inside) + flat * inside
                        let rim = edge * (1 - inside)
                        out = black * rim + out * (1 - rim)
                    }
                    let a = max(out.w, 1e-4)
                    for c in 0..<3 { film.bytes[at * 4 + c] = UInt8(min(1, max(0, out[c] / a)) * 255 + 0.5) }
                    film.bytes[at * 4 + 3] = UInt8(min(1, out.w) * 255 + 0.5)
                }
            }
        }
    }

    /// The few colours that stand for all of them: each next one is what the others are furthest from, then all settle.
    private static func inks(_ sample: [SIMD3<Float>], _ count: Int) -> [SIMD3<Float>] {
        guard !sample.isEmpty else { return [] }
        var inks = [sample.reduce(.zero, +) / Float(sample.count)]
        var away = sample.map { d2($0, inks[0]) }
        while inks.count < count {
            // Not the one odd pixel, but something there is a little of.
            let ranked = away.indices.sorted { away[$0] > away[$1] }, pick = ranked[min(ranked.count - 1, ranked.count / 60)]
            guard away[pick] > 0.0012 else { break }
            inks.append(sample[pick])
            for i in sample.indices { away[i] = min(away[i], d2(sample[i], sample[pick])) }
        }
        for _ in 0..<8 {
            var sums = [(SIMD3<Float>, Float)](repeating: (.zero, 0), count: inks.count)
            for spot in sample {
                let at = inks.indices.min { d2(spot, inks[$0]) < d2(spot, inks[$1]) } ?? 0
                sums[at].0 += spot
                sums[at].1 += 1
            }
            inks = zip(inks, sums).map { $1.1 > 0 ? $1.0 / $1.1 : $0 }
        }
        return inks
    }
    private static func d2(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { let d = a - b; return (d * d).sum() }

    /// How far every pixel is from the nearest one of `shape`, in pixels.
    private static func reach(_ shape: [Bool], _ w: Int, _ h: Int) -> [Float] {
        var far = shape.map { $0 ? Float(0) : 1e4 }
        for back in [false, true] {
            for j in 0..<h { for i in 0..<w {
                let x = back ? w - 1 - i : i, y = back ? h - 1 - j : j, at = y * w + x, s = back ? 1 : -1
                if x + s >= 0, x + s < w { far[at] = min(far[at], far[at + s] + 1) }
                if y + s >= 0, y + s < h {
                    far[at] = min(far[at], far[at + s * w] + 1)
                    if x + s >= 0, x + s < w { far[at] = min(far[at], far[at + s * w + s] + 1.414) }
                    if x - s >= 0, x - s < w { far[at] = min(far[at], far[at + s * w - s] + 1.414) }
                }
            } }
        }
        return far
    }
}
