import CoreGraphics
import Foundation

/// What the curtain has to know about one glass: its outline, where it touches the table, and the light that comes through it.
public struct CurtainCup: Sendable {
    /// The picture is looked at in this many rows and columns.
    static let fine = 48
    /// From the top down: how far the glass reaches to either side of the middle of its foot, in shares of its width.
    public let rows: [(left: Double, right: Double)?]
    /// The middle of its foot from the left, and the width of the foot, in shares of its width.
    public let axis: Double, stance: Double
    /// The drink itself, without what hangs on the rim.
    public let color: RGB
    fileprivate let film: [UInt8]

    public init(_ cup: CupCutout) {
        let n = Self.fine, w = Double(n) / cup.bounds.width, h = Double(n) / cup.bounds.height
        let film = PigmentEasel.canvas(n, n, scale: 1).flatMap { page -> [UInt8]? in
            PigmentEasel.put(cup.image, in: CGRect(x: -cup.bounds.minX * w, y: -cup.bounds.minY * h, width: w, height: h), on: page)
            return PigmentEasel.pixels(page)?.bytes
        } ?? [UInt8](repeating: 255, count: n * n * 4)
        let sides = (0..<n).map { y -> (Int, Int)? in
            let solid = (0..<n).filter { film[(y * n + $0) * 4 + 3] > 70 }
            return solid.isEmpty ? nil : (solid[0], solid[solid.count - 1] + 1)
        }
        let foot = sides.suffix(4).compactMap { $0 }, left = Double(foot.map(\.0).min() ?? 0) / Double(n), right = Double(foot.map(\.1).max() ?? n) / Double(n)
        let axis = (left + right) / 2
        var sum = SIMD4<Double>.zero
        for y in Int((1 - cup.body * 0.85) * Double(n))..<Int((1 - cup.body * 0.2) * Double(n)) {
            for x in max(0, Int((axis - 0.14) * Double(n)))..<min(n, Int((axis + 0.14) * Double(n))) {
                let i = (y * n + x) * 4, c = SIMD3(Double(film[i]), Double(film[i + 1]), Double(film[i + 2]))
                // The loudest colour counts most; ice, foam and shine say little about a drink.
                let loud = c.max() - c.min(), weight = (loud * loud / 40 + 4) * Double(film[i + 3])
                sum += SIMD4(c * weight / 255, weight)
            }
        }
        (self.axis, stance, self.film) = (axis, right - left, film)
        rows = sides.map { side in side.map { (axis - Double($0.0) / Double(n), Double($0.1) / Double(n) - axis) } }
        color = sum.w > 0 ? RGB(r: sum.x / sum.w, g: sum.y / sum.w, b: sum.z / sum.w) : RGB(hex: "#C9B79A")
    }
}

/// One length of dyed paper from the top of the page to its foot, the glass in front of it, and the darker dye it was dipped in,
/// up to a line just behind the foot of the glass. In the units of `PigmentEasel`.
public struct CurtainHanging: Sendable {
    let left: Double, right: Double, up: RGB, deep: RGB, cup: CurtainCup, axis: Double, foot: Double, width: Double, height: Double
    public init(left: Double, right: Double, up: RGB, deep: RGB, cup: CurtainCup, axis: Double, foot: Double, width: Double, height: Double) {
        (self.left, self.right, self.up, self.deep, self.cup) = (left, right, up, deep, cup)
        (self.axis, self.foot, self.width, self.height) = (axis, foot, width, height)
    }
}

extension PigmentEasel {
    /// Hangs them side by side on `paper`, down to `floor`. Colour is laid as dye is: more of it is deeper and louder, never greyer.
    public func hang(_ hangings: [CurtainHanging], paper: RGB, floor: Double) {
        guard let data = page.data, !hangings.isEmpty else { return }
        let n = hangings.count, w = width, h = height, row = page.bytesPerRow, unit = 1 / scale, ground = SIMD3(paper.r, paper.g, paper.b)
        let bytes = data.assumingMemoryBound(to: UInt8.self), shade = CurtainShade(hangings, tall: tall, floor: floor)
        func dye(_ color: RGB, on under: RGB) -> SIMD3<Double> {
            SIMD3(log(max(0.01, min(1, color.r / under.r))), log(max(0.01, min(1, color.g / under.g))), log(max(0.01, min(1, color.b / under.b))))
        }
        let thin = hangings.map { dye($0.up, on: paper) }, strong = hangings.map { dye($0.deep, on: $0.up) }
        // Where every length is dipped to, and where it ends, all along the page.
        var dip = [Double](repeating: 0, count: n * w), hem = dip
        for (i, hanging) in hangings.enumerated() {
            let own = Double(i) * 13.7, line = hanging.foot - hanging.cup.stance * hanging.width * 0.12 - 8, uneven = [0.0, 5, -4, 3, -2, 4][i % 6]
            for px in 0..<w {
                let x = (Double(px) + 0.5) * unit
                dip[i * w + px] = line + (Self.grain(x * 0.005 + own, 3) - 0.5) * 30 + (Self.grain(x * 0.017 + own, 7) - 0.5) * 9 + (Self.grain(x * 0.06, 11 + Double(i)) - 0.5) * 2.5
                hem[i * w + px] = floor - 6 + uneven + (Self.grain(x * 0.011, Double(i * 5 + 1)) - 0.5) * 8 + (Self.grain(x * 0.06, Double(i + 40)) - 0.5) * 2
            }
        }
        var edges = [Double](repeating: -40, count: n + 1)
        edges[n] = 1120
        for py in 0..<h {
            let y = (Double(py) + 0.5) * unit
            for i in 1..<max(2, n) where i < n {
                edges[i] = hangings[i].left + (Self.grain(y * 0.006, Double(i * 7)) - 0.5) * 6 + (Self.grain(y * 0.05, Double(i * 9 + 3)) - 0.5) * 1.5
            }
            // The tooth of the paper ends before the page does, so that it runs into the plain strip below.
            let tooth = 0.03 * Self.smooth(0, 60, tall - y), top = 1.06 + 0.16 * (1 - Self.smooth(0, 420, y))
            var i = 0
            for px in 0..<w {
                let x = (Double(px) + 0.5) * unit
                while i < n - 1, x > edges[i + 1] { i += 1 }
                let grit = Self.grain(x * 0.52, y * 0.52) * 0.55 + Self.grain(x * 1.07 + 9, y * 1.07) * 0.45 - 0.5
                let edge = min(x - edges[i], edges[i + 1] - x, hem[i * w + px] - y), cover = Self.smooth(0.9, 2.6, edge + grit * 1.6)
                var color = ground
                if cover > 0 {
                    let hanging = hangings[i], own = Double(i) * 13.7
                    let wide = Self.grain(x * 0.0042 + own, y * 0.0031 + own * 0.4), middle = Self.grain(x * 0.0115 + own * 2, y * 0.0085), small = Self.grain(x * 0.034 + own, y * 0.03)
                    let cloud = wide * 0.5 + middle * 0.32 + small * 0.18 - 0.5
                    // Light comes through behind the glass.
                    let hx = (x - hanging.axis) / (hanging.width * 0.72), hy = (y - hanging.foot + hanging.height * 0.6) / (hanging.height * 0.62)
                    var dye = top + cloud * 0.8 - 0.42 * exp(-(hx * hx + hy * hy))
                    // The rim of an old puddle, sharp on the outside.
                    let pool = wide * 0.62 + middle * 0.3 + small * 0.08 - 0.56
                    dye += pool > 0 ? 0.13 * exp(-pool / 0.03) - 0.07 * Self.smooth(0, 0.05, pool) : pool > -0.03 ? 0.13 * exp(pool / 0.004) : 0
                    // Colour gathers along the edges.
                    if edge < 90 { dye += 0.34 * exp(-edge / 4.2) + 0.07 * exp(-edge / 20) }
                    let under = y - dip[i * w + px], drag = 1 + grit * 0.34
                    var deep = 0.0
                    if under > -2 {
                        deep = Self.smooth(-1.5, 2.5, under) * max(0, 0.46 + 0.34 * exp(-max(0, under) / 8) + 0.2 * exp(-under / 60) + cloud * 0.35 + 0.16 * Self.smooth(floor - 180, floor, y))
                    }
                    let laid = thin[i] * (max(0.2, dye) * drag) + strong[i] * (deep * drag)
                    let wash = ground * SIMD3(exp(laid.x), exp(laid.y), exp(laid.z)) * shade.at(x, y)
                    color = ground + (wash - ground) * cover
                }
                color = (color * (1 + grit * tooth) * 255).clamped(lowerBound: SIMD3(repeating: 0), upperBound: SIMD3(repeating: 255)).rounded(.toNearestOrAwayFromZero)
                let at = py * row + px * 4
                (bytes[at], bytes[at + 1], bytes[at + 2], bytes[at + 3]) = (UInt8(color.x), UInt8(color.y), UInt8(color.z), 255)
            }
        }
    }
}

/// What the glasses keep of the light: soft where they touch, and beyond that their own colours lying on the table.
private struct CurtainShade {
    static let cell = 6.0, wide = 180
    let high: Int
    private var film: [SIMD3<Double>]

    init(_ hangings: [CurtainHanging], tall: Double, floor: Double) {
        let cell = Self.cell, wide = Self.wide, fine = CurtainCup.fine
        high = Int((tall / cell).rounded(.up)) + 1
        film = Array(repeating: SIMD3(repeating: 1), count: high * wide)
        for hanging in hangings {
            let run = max(1, min(0.42 * hanging.height, floor - hanging.foot)), half = hanging.cup.stance * hanging.width / 2
            for j in max(0, Int((hanging.foot - hanging.height * 0.1) / cell))..<min(high, max(1, Int((hanging.foot + run) / cell) + 2)) {
                for i in 0..<wide {
                    let x = (Double(i) + 0.5) * cell, y = (Double(j) + 0.5) * cell, along = (y - hanging.foot + hanging.height * 0.02) / run
                    let across = (x - hanging.axis - along * hanging.height * 0.34) / hanging.width + hanging.cup.axis
                    if along >= 0, along < 1, across >= 0, across < 1 {
                        let at = (Int((1 - along) * Double(fine - 1)) * fine + Int(across * Double(fine))) * 4, film = hanging.cup.film
                        let through = SIMD3(Double(film[at]), Double(film[at + 1]), Double(film[at + 2])) / 255 * 0.75 + 0.05
                        self.film[j * wide + i] *= 1 - (1 - through) * (Double(film[at + 3]) / 255 * pow(1 - along, 1.5) * 0.6)
                    }
                    let ex = (x - hanging.axis - half * 0.1) / (half * 1.12), ey = (y - hanging.foot + half * 0.1) / (half * 0.26 + 5)
                    film[j * wide + i] *= 1 - SIMD3(0.62, 0.7, 0.72) * (0.55 * exp(-1.4 * (ex * ex + ey * ey)))
                }
            }
        }
        for _ in 0..<2 { for step in [1, wide] {
            let from = film
            for k in step..<(film.count - step) { film[k] = (from[k - step] + from[k] * 2 + from[k + step]) / 4 }
        } }
    }

    @inline(__always) func at(_ x: Double, _ y: Double) -> SIMD3<Double> {
        let fx = max(0, min(Double(Self.wide) - 1.001, x / Self.cell - 0.5)), fy = max(0, min(Double(high) - 1.001, y / Self.cell - 0.5))
        let i = Int(fx), j = Int(fy), u = fx - Double(i), v = fy - Double(j), k = j * Self.wide + i
        return (film[k] * (1 - u) + film[k + 1] * u) * (1 - v) + (film[k + Self.wide] * (1 - u) + film[k + Self.wide + 1] * u) * v
    }
}
