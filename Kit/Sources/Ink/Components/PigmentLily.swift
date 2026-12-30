import CoreGraphics
import Foundation

/// Oil paint on canvas. Every pixel holds a colour and how thick the paint lies there; a stroke drags both along under the
/// hairs of a flat brush, and one low light from the upper left shows them when the page is done. Measured like `PigmentEasel`.
public final class OilPaint {
    public struct Stroke {
        public var x: Double, y: Double
        /// Half of its length and of its width, and which way it runs.
        public var reach: Double, breadth: Double, angle: Double
        /// How far both ends curl away from the straight line.
        public var bend = 0.0
        /// 0–255. The brush carries two colours that were never quite mixed.
        public var color: SIMD4<Double>, other: SIMD4<Double>
        public var body = 1.0, relief = 1.0
        public init(x: Double, y: Double, reach: Double, breadth: Double, angle: Double, color: SIMD4<Double>, other: SIMD4<Double>) {
            (self.x, self.y, self.reach, self.breadth, self.angle, self.color, self.other) = (x, y, reach, breadth, angle, color, other)
        }
    }

    private let width: Int, height: Int, scale: Float
    /// Red, green, blue, thickness.
    private var wet: [SIMD4<Float>]

    /// Starts from the draft itself, so nothing bare shows between the strokes.
    public init(_ draft: PigmentEasel.Draft, on easel: PigmentEasel) {
        (width, height, scale) = (easel.width, easel.height, Float(easel.scale))
        let w = width, h = height, across = Float(draft.width) / Float(w), down = Float(draft.height) / Float(h)
        wet = [SIMD4<Float>](unsafeUninitializedCapacity: w * h) { page, count in
            draft.bytes.withUnsafeBufferPointer { from in
                for y in 0..<h {
                    let v = max(0, (Float(y) + 0.5) * down - 0.5), top = min(Int(v), draft.height - 1), low = min(top + 1, draft.height - 1), q = v - Float(top)
                    for x in 0..<w {
                        let u = max(0, (Float(x) + 0.5) * across - 0.5), left = min(Int(u), draft.width - 1), right = min(left + 1, draft.width - 1), p = u - Float(left)
                        func at(_ x: Int, _ y: Int) -> SIMD4<Float> {
                            let i = (y * draft.width + x) * 4
                            return SIMD4(Float(from[i]), Float(from[i + 1]), Float(from[i + 2]), 0.4)
                        }
                        let a = at(left, top), b = at(right, top), c = at(left, low), d = at(right, low)
                        page[y * w + x] = (a + (b - a) * p) * (1 - q) + (c + (d - c) * p) * q
                    }
                }
            }
            count = w * h
        }
    }

    /// How much paint each hair of a brush holds, 256 hairs by 64 steps along the stroke.
    private static let hairs: [Float] = {
        var dice = PigmentDice(41), hairs = [Float](repeating: 0, count: 256 * 64)
        for hair in 0..<256 {
            let load = Float(dice.next()), marks = (0..<9).map { _ in Float(dice.next()) }
            for step in 0..<64 {
                let t = Float(step) / 8, i = Int(t), p = t - Float(i)
                hairs[hair * 64 + step] = load * 0.62 + (marks[i] * (1 - p) + marks[i + 1] * p) * 0.38
            }
        }
        return hairs
    }()

    /// Lays what is drawn on clear film over the paint, at the page's own resolution: glasses that show the water behind them.
    public func lay(_ film: CGContext) {
        guard film.width == width, film.height == height, let data = film.data else { return }
        let from = UnsafeRawBufferPointer(start: data, count: film.bytesPerRow * height), row = film.bytesPerRow, w = width
        wet.withUnsafeMutableBufferPointer { page in
            for y in 0..<height {
                for x in 0..<w {
                    let i = y * row + x * 4
                    guard from[i + 3] > 0 else { continue }
                    let left = 1 - Float(from[i + 3]) / 255, c = page[y * w + x]
                    page[y * w + x] = c * left + SIMD4(Float(from[i]), Float(from[i + 1]), Float(from[i + 2]), 0.4 * (1 - left))
                }
            }
        }
    }

    public func lay(_ stroke: Stroke, _ dice: inout PigmentDice) {
        let w = width, h = height, first = Int(dice.next() * 256)
        let cx = Float(stroke.x) * scale, cy = Float(stroke.y) * scale, reach = max(1, Float(stroke.reach) * scale), breadth = max(0.8, Float(stroke.breadth) * scale)
        let c = Float(cos(stroke.angle)), s = Float(sin(stroke.angle)), bend = Float(stroke.bend) * scale
        let wide = abs(c) * reach + abs(s) * (breadth + abs(bend)) + 1, high = abs(s) * reach + abs(c) * (breadth + abs(bend)) + 1
        let left = max(0, Int(cx - wide)), right = min(w - 1, Int(cx + wide) + 1), top = max(0, Int(cy - high)), low = min(h - 1, Int(cy + high) + 1)
        guard left <= right, top <= low else { return }
        func paint(_ c: SIMD4<Double>) -> SIMD4<Float> { SIMD4(Float(c.x), Float(c.y), Float(c.z), 0) }
        let one = paint(stroke.color), two = paint(stroke.other), body = Float(stroke.body), relief = Float(stroke.relief)
        // One hair is about two pixels wide; the edge is soft over one.
        let count = max(1.5, breadth * 0.55), soft = breadth
        Self.hairs.withUnsafeBufferPointer { hairs in
            wet.withUnsafeMutableBufferPointer { page in
                for y in top...low {
                    let dy = Float(y) - cy
                    for x in left...right {
                        let dx = Float(x) - cx, t = (dx * c + dy * s) / reach
                        guard t > -1, t < 1 else { continue }
                        let v = (dy * c - dx * s - bend * t * t) / breadth, away = 1 - abs(v)
                        guard away > 0 else { continue }
                        let hair = hairs[((first + Int((v + 1) * count)) & 255) << 6 | Int((t + 1) * 31.9)]
                        // It lands full and runs dry, hair by hair, towards the end; the corners are rubbed off.
                        let start = (1 + t) * 5 - (1 - away) * (1 - away) * 0.8, end = (1 - t) * 2.6 - (1 - hair) * 1.25 - (1 - away) * 0.5
                        let cover = min(1, max(0, min(start, end))) * min(1, away * soft) * body
                        guard cover > 0.01 else { continue }
                        let k = min(1, max(0, (hair - 0.3) * 1.9))
                        var to = one + (two - one) * k
                        to.w = 0.4 + ((hair - 0.4) * 0.6 + (1 - away) * (1 - away) * 0.5) * relief
                        let i = y * w + x
                        page[i] += (to - page[i]) * cover
                    }
                }
            }
        }
    }

    /// Dry, with the light on it. `thick` is how much of the paint's relief shows.
    public func finish(thick: Double = 34) -> PigmentPress.Sheet? {
        let w = width, h = height, depth = Float(thick)
        let bytes = [UInt8](unsafeUninitializedCapacity: w * h * 4) { out, count in
            wet.withUnsafeBufferPointer { page in
                for y in 0..<h {
                    let up = max(0, y - 1) * w, down = min(h - 1, y + 1) * w
                    for x in 0..<w {
                        let c = page[y * w + x], rise = (page[down + min(w - 1, x + 1)].w - page[up + max(0, x - 1)].w) * depth
                        // Lit ridges are warm, their shadows violet.
                        let lit = rise > 0 ? SIMD4<Float>(1, 0.95, 0.84, 0) * min(rise, 34) : SIMD4<Float>(0.95, 1, 0.74, 0) * max(rise, -30)
                        let v = (c + lit).clamped(lowerBound: .zero, upperBound: SIMD4(repeating: 255)), i = (y * w + x) * 4
                        out[i] = UInt8(v.x); out[i + 1] = UInt8(v.y); out[i + 2] = UInt8(v.z); out[i + 3] = 255
                    }
                }
            }
            count = w * h * 4
        }
        return PigmentPress.Sheet(bytes, width: w, height: h)
    }
}

extension PigmentEasel.Draft {
    /// The draft as a picture, to work over without drawing it again.
    public var picture: CGImage? { PigmentEasel.image(.init(width: width, height: height, bytes: bytes)) }
}
