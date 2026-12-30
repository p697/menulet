import CoreGraphics
import Foundation

/// Oil paint straight from the tube, one loaded stroke at a time, on bare paper. Every pixel holds a colour, how well it is
/// covered and how high the paint stands there; when the last stroke is down, one low light from the upper left goes over all of
/// it, so ridges shine, folds throw shadows and the paper lies below. Measured like `PigmentEasel`.
public final class ThickPaint {
    public struct Stroke {
        /// The brush goes smoothly through these, lands full at the first and runs dry at the last.
        public var path: [CGPoint]
        /// Half of its breadth, and how high the paint stands on it.
        public var half: Double, thick: Double
        /// The colour it was dipped in, and two that were never quite mixed in.
        public var colors: (RGB, RGB, RGB)
        /// How much of its way it goes before the first hairs run out, of 1.
        public var full: Double
        public var seed: Int
        public init(path: [CGPoint], half: Double, thick: Double, colors: (RGB, RGB, RGB), full: Double = 0.62, seed: Int) {
            (self.path, self.half, self.thick, self.colors, self.full, self.seed) = (path, half, thick, colors, full, seed)
        }
    }

    private let width: Int, height: Int, scale: Float
    /// Red, green, blue, cover, all 0–1.
    private var paint: [SIMD4<Float>]
    private var relief: [Float]

    public init(on easel: PigmentEasel) {
        (width, height, scale) = (easel.width, easel.height, Float(easel.scale))
        paint = .init(repeating: .zero, count: width * height)
        relief = .init(repeating: 0, count: width * height)
    }

    private static func tint(_ color: RGB) -> SIMD4<Float> { SIMD4(Float(color.r), Float(color.g), Float(color.b), 1) }

    // MARK: The way of the brush

    /// A point of the way, which way it runs there, and how far along it is.
    private struct Step { var x: Float, y: Float, dx: Float = 0, dy: Float = 0, s: Float = 0 }

    private static func way(_ path: [CGPoint]) -> [Step] {
        let run = zip(path, path.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        let count = max(24, Int(run / 7)), last = path.count - 1
        var way = (0...count).map { i -> Step in
            let at = min(Double(last) - 1e-6, Double(i) / Double(count) * Double(last)), k = Int(at), u = at - Double(k)
            let a = path[max(0, k - 1)], b = path[k], c = path[k + 1], d = path[min(last, k + 2)]
            func one(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Float {
                Float(0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u))
            }
            return Step(x: one(a.x, b.x, c.x, d.x), y: one(a.y, b.y, c.y, d.y))
        }
        for i in way.indices {
            let a = way[max(0, i - 1)], b = way[min(count, i + 1)], long = max(1e-4, hypot(b.x - a.x, b.y - a.y))
            (way[i].dx, way[i].dy) = ((b.x - a.x) / long, (b.y - a.y) / long)
            if i > 0 { way[i].s = way[i - 1].s + hypot(way[i].x - way[i - 1].x, way[i].y - way[i - 1].y) }
        }
        return way
    }

    // MARK: One stroke

    public func lay(_ stroke: Stroke) {
        let way = Self.way(stroke.path), long = way[way.count - 1].s, w = width, h = height, scale = scale
        var dice = PigmentDice(stroke.seed)
        let a = Float(dice.next() * 200), b = Float(dice.next() * 200), half = Float(stroke.half), thick = Float(stroke.thick), full = Float(stroke.full)
        // Long ledges, where the paint folded over itself: where across the brush, facing which side, and how high.
        let ledges = (0..<4).map { i -> SIMD4<Float> in
            let v = -0.7 + 1.4 * (Double(i) + 0.2 + dice.next() * 0.6) / 4, side = dice.next() < 0.6 ? 1.0 : -1, own = dice.next() * 99
            return SIMD4(Float(v), Float(side), Float(own), Float(0.5 + dice.next() * 0.6))
        }
        let one = Self.tint(stroke.colors.0), two = Self.tint(stroke.colors.1), three = Self.tint(stroke.colors.2), wide = half * 1.12
        Grain.lend { grain in
            paint.withUnsafeMutableBufferPointer { paint in
                relief.withUnsafeMutableBufferPointer { relief in
                    for (p, q) in zip(way, way.dropFirst()) {
                        let xs = [p.x - p.dy * wide, p.x + p.dy * wide, q.x - q.dy * wide, q.x + q.dy * wide]
                        let ys = [p.y - p.dx * wide, p.y + p.dx * wide, q.y - q.dx * wide, q.y + q.dx * wide]
                        let left = max(0, Int(xs.min()! * scale)), right = min(w - 1, Int(xs.max()! * scale) + 1)
                        let top = max(0, Int(ys.min()! * scale)), low = min(h - 1, Int(ys.max()! * scale) + 1)
                        guard left <= right, top <= low else { continue }
                        for y in top...low {
                            for x in left...right {
                                // How far along the way this spot is, and how far beside it.
                                let X = (Float(x) + 0.5) / scale, Y = (Float(y) + 0.5) / scale
                                let from = (X - p.x) * p.dx + (Y - p.y) * p.dy, to = (X - q.x) * q.dx + (Y - q.y) * q.dy
                                guard from >= 0, to < 0 else { continue }
                                let f = from / (from - to), nx = -(p.dy + (q.dy - p.dy) * f), ny = p.dx + (q.dx - p.dx) * f
                                let off = (X - p.x - (q.x - p.x) * f) * nx + (Y - p.y - (q.y - p.y) * f) * ny
                                guard abs(off) <= wide else { continue }
                                let s = p.s + (q.s - p.s) * f, side: Float = off < 0 ? 0 : 1

                                // The outline: never quite even, a ragged heap where it lands, narrower where it leaves.
                                var reach = half * (1 - 0.13 * grain(s / 120 + a, side * 9 + 0.5) - 0.06 * grain(s / 31 + b, side * 7 + 0.5) - 0.025 * grain(s / 8, side * 5 + 0.5))
                                if s > long - half * 0.7 { let m = (s - long + half * 0.7) / (half * 0.7); reach *= 1 - 0.45 * m * m }
                                let landed = s - half * 0.12 + (grain(off / (half * 0.5) + a, b) - 0.5) * half * 0.36 + (grain(off / 19 + b, a) - 0.5) * 11 + (grain(off / 6 + b, a) - 0.5) * 3
                                guard landed > 0 else { continue }
                                if landed < half * 0.62 { let m = 1 - landed / (half * 0.62); reach *= pow(max(0, 1 - m * m), 0.42) }
                                let edge = min(reach - abs(off), landed * 0.9)
                                guard edge > 0 else { continue }

                                // The hairs, which waver a little; and what is left in each of them.
                                let hair = off + (grain(s / 210 + a, off / 120 + b) - 0.5) * 22 + (grain(s / 60 + b, off / 70) - 0.5) * 4
                                let fine = grain(hair / 3.7 + a, s / 260), small = grain(hair / 7.5 + b, s / 330), broad = grain(hair / 24 + a, s / 520 + 3)
                                let load = 0.36 * grain(hair / 30 + b, s / 2600) + 0.30 * grain(hair / 10 + a, s / 700) + 0.34 * grain(hair / 3 + a, s / 130)
                                let run = max(0, (s / long - full) / (1 - full)), dry = run * run * 0.35 + run * 0.62 - 0.02
                                let cover = min(1, edge * 0.9) * smooth(0, 0.05 + 0.05 * run, load - dry)
                                guard cover > 0.01 else { continue }
                                let wet = 1 - smooth(0.25, 1, run)

                                // How high it stands.
                                var high = thick * (0.34 + 0.5 * grain(hair / 70 + b, s / 700 + 9)) * (0.35 + 0.65 * wet)
                                high += (0.5 - abs(2 * fine - 1)) * 2.2 * (0.5 + wet * 0.5) + (small - 0.5) * 4.6 + (broad - 0.5) * 5.5
                                for ledge in ledges {
                                    let tall = smooth(0.38, 0.62, grain(s / 190 + ledge.z, 3.3 + ledge.z)) * thick * ledge.w * wet
                                    guard tall > 0 else { continue }
                                    let away = (hair - (ledge.x + (grain(s / 330 + ledge.z, ledge.z) - 0.5) * 0.42) * half) * ledge.y
                                    high += tall * exp(away < 0 ? away / 2.2 : -away / (half * 0.16))
                                }
                                // Pressed out from under the brush, it gathers in folds along both sides.
                                let lip = thick * (0.45 + 1.9 * smooth(0.3, 0.78, grain(s / 88 + a, side * 31 + 4))) * (1 - run * 0.9), broadth = 9 + 13 * grain(s / 70, side * 3 + b)
                                let fold = 1 - abs(2 * grain((s + edge * 1.3 + 30 * grain(s / 50, edge / 20)) / 24 + b, edge / 22 + side * 17) - 1), t = (edge - broadth) / broadth
                                high += lip * exp(-t * t) * (0.55 + 0.75 * fold)
                                if s < half * 1.3 {
                                    let m = 1 - s / (half * 1.3), sway = (grain(s / 70 + a, off / 70 + b) - 0.5) * 90
                                    let swirl = 1 - abs(2 * grain((s + sway) / 30 + a, (off + sway * 0.6) / 75 + b) - 1), curl = 1 - abs(2 * grain((s - sway) / 13 + b, (off + sway) / 40 + a) - 1)
                                    high = high * (1 - m * 0.55) + thick * m * (1.7 * swirl + 0.5 * curl)
                                }
                                high = max(0.6, high * min(1, 0.25 + edge / 7))

                                // The colours lie side by side in streaks.
                                let second = smooth(0.5, 0.58, 0.56 * grain(hair / 40 + b * 2, s / 620) + 0.24 * grain(hair / 9 + a, s / 500) + 0.2 * fine)
                                let third = smooth(0.56, 0.63, 0.52 * grain(hair / 30 + a * 3, s / 520 + 7) + 0.26 * grain(hair / 8 + b, s / 420) + 0.22 * grain(hair / 2.4 + b, s / 200)) * 0.9
                                var color = one + (two - one) * second
                                color += (three - color) * third
                                Self.set(color, high, cover, under: 0.3, at: y * w + x, paint, relief)
                            }
                        }
                    }
                }
            }
        }
    }

    /// New paint on whatever is there already; `under` is how much of what it lies on still lifts it.
    @inline(__always) private static func set(_ color: SIMD4<Float>, _ high: Float, _ cover: Float, under: Float, at i: Int,
                                              _ paint: UnsafeMutableBufferPointer<SIMD4<Float>>, _ relief: UnsafeMutableBufferPointer<Float>) {
        let old = paint[i]
        var new = old.w > 0 ? old + (color - old) * cover : color
        new.w = max(old.w, cover)
        paint[i] = new
        relief[i] += (relief[i] * under + high - relief[i]) * cover
    }

    /// A drop that flew off the brush.
    public func drip(x: Double, y: Double, radius: Double, color: RGB, seed: Int) {
        var dice = PigmentDice(seed)
        let flat = Float(0.75 + dice.next() * 0.25), turn = dice.next() * 3.14, c = Float(cos(turn)), s = Float(sin(turn)), r = Float(radius), x = Float(x), y = Float(y), w = width
        let left = max(0, Int((x - r * 1.4) * scale)), right = min(w - 1, Int((x + r * 1.4) * scale)), top = max(0, Int((y - r * 1.4) * scale)), low = min(height - 1, Int((y + r * 1.4) * scale))
        guard left <= right, top <= low else { return }
        let color = Self.tint(color)
        Grain.lend { grain in
            paint.withUnsafeMutableBufferPointer { paint in
                relief.withUnsafeMutableBufferPointer { relief in
                    for j in top...low {
                        for i in left...right {
                            let X = (Float(i) + 0.5) / scale - x, Y = (Float(j) + 0.5) / scale - y, u = (X * c + Y * s) / (r * 1.25), v = (Y * c - X * s) / (r * flat)
                            let away = (u * u + v * v).squareRoot() + (grain(Float(i) / 9 + Float(seed), Float(j) / 9) - 0.5) * 0.25
                            guard away < 1 else { continue }
                            Self.set(color, r * 0.55 * (1 - away * away).squareRoot(), min(1, (1 - away) * r * scale), under: 1, at: j * w + i, paint, relief)
                        }
                    }
                }
            }
        }
    }

    // MARK: Light

    /// Puts the light on it and lays it on the easel, over the whole page. Bare paper takes `paper`, and the shadows on it.
    public func dry(on easel: PigmentEasel, paper: RGB) {
        guard easel.width == width, easel.height == height, let data = easel.page.data else { return }
        let w = width, h = height, scale = scale, bare = Self.tint(paper), row = easel.page.bytesPerRow, out = data.assumingMemoryBound(to: UInt8.self)
        // Seven looks towards the light, each at a spot a little further off.
        let looks = (1...7).map { q -> (x: Int, y: Int, rise: Float) in
            (Int((Float(q) * 1.056 * scale).rounded()), Int((Float(q) * 1.2 * scale).rounded()), Float(q) * 1.52)
        }
        paint.withUnsafeBufferPointer { paint in
            relief.withUnsafeBufferPointer { relief in
                for y in 0..<h {
                    let up = max(0, y - 1) * w, down = min(h - 1, y + 1) * w
                    for x in 0..<w {
                        let i = y * w + x, z = relief[i], spot = paint[i]
                        var over: Float = 0
                        for look in looks where look.x <= x && look.y <= y { over = max(over, relief[i - look.y * w - look.x] - z - look.rise) }
                        let shade = min(1, over / 5)
                        var c = bare * (1 - shade * SIMD4<Float>(0.36, 0.40, 0.42, 0))
                        if spot.w > 0.01 {
                            let gx = (relief[y * w + min(w - 1, x + 1)] - relief[y * w + max(0, x - 1)]) * scale * 0.5, gy = (relief[down + x] - relief[up + x]) * scale * 0.5
                            let n = 1 / (gx * gx + gy * gy + 1).squareRoot(), facing = max(0, (gx * 0.52 + gy * 0.62 + 0.585) * n) / 0.585
                            let lit = min(1.5, 0.28 + 0.72 * facing) * (1 - 0.45 * shade)
                            // Shaded paint keeps its colour and gets deeper; lit paint goes towards white.
                            let deep = spot * spot * SIMD4<Float>(0.66, 0.66, 0.62, 0) + spot * 0.10
                            var own = lit < 1 ? deep + (spot - deep) * pow(max(0, (lit - 0.28) / 0.72), 0.8) : spot + (1 - spot) * (lit - 1) * 0.55
                            // Still wet.
                            let mirror = max(0, (gx * 0.30 + gy * 0.38 + 0.873) * n)
                            if mirror > 0.95 { own += (1 - own) * 0.62 * pow(mirror, 90) * smooth(0.1, 0.5, (gx * gx + gy * gy).squareRoot()) * (1 - shade) }
                            c += (own - c) * spot.w
                        }
                        c = (c * 255 + 0.5).clamped(lowerBound: .zero, upperBound: SIMD4(repeating: 255))
                        let to = y * row + x * 4
                        (out[to], out[to + 1], out[to + 2], out[to + 3]) = (UInt8(c.x), UInt8(c.y), UInt8(c.z), 255)
                    }
                }
            }
        }
    }
}

/// The noise of `PigmentEasel`, borrowed once for a whole stroke.
struct Grain {
    let from: UnsafePointer<Float>
    private static let table: [Float] = { var dice = PigmentDice(5); return (0..<65_536).map { _ in Float(dice.next()) } }()
    static func lend(_ work: (Grain) -> Void) { table.withUnsafeBufferPointer { work(Grain(from: $0.baseAddress!)) } }

    /// Smooth, 0–1.
    @inline(__always) func callAsFunction(_ x: Float, _ y: Float) -> Float {
        let fx = x.rounded(.down), fy = y.rounded(.down), u = x - fx, v = y - fy, i = Int(fx), j = Int(fy)
        let up = (j & 255) << 8, low = ((j + 1) & 255) << 8, left = i & 255, right = (i + 1) & 255
        let a = from[up | left], b = from[up | right], c = from[low | left], d = from[low | right], s = u * u * (3 - 2 * u), t = v * v * (3 - 2 * v)
        return (a + (b - a) * s) * (1 - t) + (c + (d - c) * s) * t
    }
}

@inline(__always) func smooth(_ a: Float, _ b: Float, _ v: Float) -> Float {
    let t = min(1, max(0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)
}

extension PigmentEasel {
    /// Stands a glass in front of strong colour. Its white was lifted off with the paper it was painted on, and here and there a
    /// hole with it; so a thin veil lies behind the whole of it, and white behind what is missing.
    public func stand(_ cup: Cup, veil: Double) {
        each(cup) { film in
            let w = film.width, h = film.height
            film.bytes.withUnsafeMutableBufferPointer { p in
                let lost = Self.lost(p, w, h)
                for at in 0..<w * h {
                    let i = at * 4, own = Double(p[i + 3]) / 255, closed = own + (1 - own) * lost[at], all = closed + (1 - closed) * veil * closed
                    guard all > 0 else { continue }
                    func over(_ color: UInt8, _ white: Double) -> UInt8 { UInt8(min(255, (Double(color) * own + white * (all - own)) / all)) }
                    (p[i], p[i + 1], p[i + 2]) = (over(p[i], 255), over(p[i + 1], 251), over(p[i + 2], 243))
                    p[i + 3] = UInt8(all * 255)
                }
            }
        }
    }

    /// How much white is missing at every pixel: some of it within the outlines of the stem and the foot, most of it in a hole in
    /// cream or porcelain, none around the glass, between it and a smaller one, or in the ring of a handle.
    private static func lost(_ p: UnsafeMutableBufferPointer<UInt8>, _ w: Int, _ h: Int) -> [Double] {
        guard w > 8, h > 8 else { return .init(repeating: 0, count: w * h) }
        func solid(_ at: Int) -> Bool { p[at * 4 + 3] > 60 }
        var seen = [Bool](repeating: false, count: w * h)
        /// Everything the air reaches from here. It keeps one pixel away from paint, so it does not pass a crack in an outline.
        func air(from start: [Int]) -> [Int] {
            var region: [Int] = [], next = 0
            func enter(_ at: Int) {
                let x = at % w
                guard !seen[at], !solid(at), x == 0 || !solid(at - 1), x == w - 1 || !solid(at + 1), at < w || !solid(at - w), at >= w * (h - 1) || !solid(at + w) else { return }
                seen[at] = true
                region.append(at)
            }
            start.forEach(enter)
            while next < region.count {
                let at = region[next], x = at % w
                next += 1
                if x > 0 { enter(at - 1) }
                if x < w - 1 { enter(at + 1) }
                if at >= w { enter(at - w) }
                if at < w * (h - 1) { enter(at + w) }
            }
            return region
        }
        var open = air(from: (0..<w).flatMap { [$0, $0 + w * (h - 1)] } + (0..<h).flatMap { [$0 * w, $0 * w + w - 1] }), holes: [[Int]] = []
        for at in 0..<w * h where !seen[at] && !solid(at) {
            let hole = air(from: [at])
            guard hole.count * 300 > w * h else { continue }
            let rows = hole.map { $0 / w }, first = rows.min() ?? 0, last = rows.max() ?? 0
            // The ring of a handle is tall and below the rim; what the paper took is neither.
            if Double(last - first) > 0.12 * Double(h), Double(first + last) > 0.6 * Double(h) { open += hole } else { holes.append(hole) }
        }
        var lost = (0..<w * h).map { 0.6 * min(1, max(0, (Double($0 / w) / Double(h) - 0.5) / 0.06)) }
        // Up to the soft edge of the paint around it, but never outside the glass.
        for hole in holes {
            for at in hole { for dy in -3...3 { for dx in -3...3 { lost[min(w * h - 1, max(0, at + dy * w + dx))] = 0.8 } } }
        }
        for at in open {
            lost[at] = 0
            for near in [at - 1, at + 1, at - w, at + w] where near >= 0 && near < w * h && !solid(near) { lost[near] = 0 }
        }
        return lost
    }
}
