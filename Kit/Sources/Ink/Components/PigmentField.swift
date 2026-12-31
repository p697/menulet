import CoreGraphics
import Foundation

/// Great soft fields of colour on a dark ground: many thin glazes one over the other, each a little smaller than the last, with
/// edges like breath on glass and more light where a glass will stand. Measured like `PigmentEasel`.
public final class ColourField {
    /// The colours of one field at one end of it, from the bottom glaze to the light on top.
    public struct Glazes: Sendable {
        public var rim: RGB, deep: RGB, main: RGB, light: RGB
        public init(rim: RGB, deep: RGB, main: RGB, light: RGB) { (self.rim, self.deep, self.main, self.light) = (rim, deep, main, light) }
    }
    public struct Field {
        public var area: CGRect
        /// Evenly spaced colours from its left side to its right; one for a field of one colour.
        public var glazes: [Glazes]
        /// Where it shines from within, around each glass.
        public var lamps: [CGRect]
        /// The colours run from side to side; otherwise each keeps its end, and they meet in the middle.
        public var even: Bool
        public init(area: CGRect, glazes: [Glazes], lamps: [CGRect], even: Bool = false) { (self.area, self.glazes, self.lamps, self.even) = (area, glazes, lamps, even) }
    }

    private let width: Int, height: Int, scale: Float
    private var paint: [SIMD4<Float>]
    /// Everything here is soft, so half the page's pixels are enough.
    private let film: PigmentEasel

    /// `haze` is what the fields leave in the air around them. The ground is itself again from `calm` down.
    public init?(on easel: PigmentEasel, ground: RGB, haze: RGB, calm: Double) {
        guard let film = PigmentEasel(width: easel.width / 2, tall: easel.tall / PigmentEasel.across) else { return nil }
        let w = film.width, h = film.height, scale = Float(film.scale), base = Self.tint(ground), air = Self.tint(haze) - base, calm = Float(calm)
        (self.film, width, height, self.scale) = (film, w, h, scale)
        paint = .init(repeating: base, count: w * h)
        Grain.lend { grain in
            for y in 0..<h {
                let Y = (Float(y) + 0.5) / scale, left = (1 - smooth(calm - 200, calm, Y)) * smooth(0, 60, Y)
                guard left > 0 else { continue }
                for x in 0..<w { paint[y * w + x] += air * ((0.10 + 0.16 * grain((Float(x) + 0.5) / scale / 230, Y / 150)) * left) }
            }
        }
    }

    private static func tint(_ color: RGB) -> SIMD4<Float> { SIMD4(Float(color.r), Float(color.g), Float(color.b), 0) * 255 }

    public func glaze(_ field: Field, seed: Int) {
        let area = field.area, minX = Float(area.minX), maxX = Float(area.maxX), minY = Float(area.minY), maxY = Float(area.maxY), midY = Float(area.midY), foot = Float(film.tall)
        let own = Float(seed), w = width, scale = scale, last = field.glazes.count - 1
        let colors = field.glazes.map { [Self.tint($0.rim), Self.tint($0.deep), Self.tint($0.main), Self.tint($0.main), Self.tint($0.light)] }
        // Where in the breadth of the edge each glaze ends, over how much of it it fades, and how much of what is below it covers.
        let glazes: [(inset: Float, soft: Float, cover: Float)] = [(-0.55, 0.75, 0.55), (-0.15, 0.7, 0.66), (0.35, 0.8, 0.78), (0.8, 1, 0.62)]
        let lamps = field.lamps.map { SIMD4(Float($0.midX), Float($0.minY + $0.height * 0.42), Float($0.width * 0.85), Float($0.height * 0.62)) }
        let top = max(0, Int((minY - 110) * scale)), low = min(height - 1, Int((maxY + 110) * scale) + 1)
        guard top <= low else { return }
        Grain.lend { grain in
            paint.withUnsafeMutableBufferPointer { paint in
                for y in top...low {
                    let Y = (Float(y) + 0.5) / scale, dy = min(Y - minY, maxY - Y), high: Float = Y < midY ? 0 : 5, above = (1 - smooth(foot - 70, foot - 4, Y)) * smooth(-14, 46, Y)
                    for x in 0..<w {
                        let X = (Float(x) + 0.5) / scale, dx = min(X - minX, maxX - X), side: Float = X < 540 ? 3.5 : 9.5
                        guard min(dx, dy) > -100 else { continue }
                        // The edge breathes in slow waves. It is crisp above, where the light comes from, and sinks away below.
                        let ex = (dx + (grain(Y / 120 + own, side) - 0.5) * 34 + (grain(Y / 60 + own, side + 10) - 0.5) * 16) / 34
                        let ey = (dy + (grain(X / 210 + own, 1.5 + high) - 0.5) * 22 + (grain(X / 70 + own, 21.5 + high) - 0.5) * 8) / (Y < midY ? 20 : 70), round: Float = 1.6
                        let inside = ex < round && ey < round ? round - ((round - ex) * (round - ex) + (round - ey) * (round - ey)).squareRoot() : min(ex, ey)
                        let cloud = (grain(X / 230 + own, Y / 130 + own) - 0.5) * 1.2 + (grain(X / 90 + own, Y / 46) - 0.5) * 0.7
                        let brush = (grain(X / 420 + own, Y / 11) - 0.5) + (grain(X / 260, Y / 4.2 + own) - 0.5) * 0.7
                        // One colour goes over into the next slowly, and not along a straight line.
                        let far = (X - minX) / (maxX - minX) + (grain(X / 210 + own, Y / 120) - 0.5) * (field.even ? 0.12 : 0.26)
                        let along = last == 0 ? 0 : (field.even ? min(1, max(0, far)) : smooth(0.24, 0.76, far)) * Float(last)
                        let k = min(max(0, last - 1), Int(along)), next = min(last, k + 1), part = along - Float(k), from = colors[k], to = colors[next]
                        var c = paint[y * w + x]
                        for (i, glaze) in glazes.enumerated() {
                            let cover = smooth(-glaze.soft, glaze.soft, inside - glaze.inset + brush * glaze.soft * 0.12) * glaze.cover * (1 + cloud * 0.28) * above
                            if cover > 0.003 { c += (from[i] + (to[i] - from[i]) * part - c) * min(1, cover) }
                        }
                        var lamp: Float = 0
                        for at in lamps {
                            let u = (X - at.x) / at.z, v = (Y - at.y) / at.w
                            lamp = max(lamp, exp(-(u * u + v * v)))
                        }
                        let light = smooth(0.4, 3, inside) * max(0, 0.26 + cloud * 0.36 + lamp * 0.56 + brush * 0.12) * above
                        c += (from[4] + (to[4] - from[4]) * part - c) * min(1, light)
                        paint[y * w + x] = c
                    }
                }
            }
        }
    }

    /// The darkest and the lightest paint under `area`, as relative luminance; the extreme tenths do not count.
    public func light(under area: CGRect) -> (low: Double, middle: Double, high: Double) {
        var found: [Double] = []
        for y in stride(from: area.minY, through: area.maxY, by: 9) {
            for x in stride(from: area.minX, through: area.maxX, by: 9) {
                let i = min(height - 1, max(0, Int(Float(y) * scale))) * width + min(width - 1, max(0, Int(Float(x) * scale))), c = paint[i] / 255
                found.append(RGB(r: Double(c.x), g: Double(c.y), b: Double(c.z)).relativeLuminance)
            }
        }
        found.sort()
        return found.isEmpty ? (0, 0, 0) : (found[found.count / 10], found[found.count / 2], found[found.count - 1 - found.count / 10])
    }

    /// Lays it all on the easel, with the tooth of the canvas in it down to `calm`.
    public func dry(on easel: PigmentEasel, calm: Double) {
        guard let half = film.page.data?.assumingMemoryBound(to: UInt8.self), let whole = easel.page.data?.assumingMemoryBound(to: UInt8.self) else { return }
        for y in 0..<height {
            for x in 0..<width {
                let c = (paint[y * width + x] + 0.5).clamped(lowerBound: .zero, upperBound: SIMD4(repeating: 255)), i = y * film.page.bytesPerRow + x * 4
                (half[i], half[i + 1], half[i + 2], half[i + 3]) = (UInt8(c.x), UInt8(c.y), UInt8(c.z), 255)
            }
        }
        film.page.makeImage().map { PigmentEasel.put($0, in: CGRect(x: 0, y: 0, width: PigmentEasel.across, height: easel.tall), on: easel.page) }
        var dice = PigmentDice(77)
        for y in 0..<easel.height {
            let tooth = 0.024 * (1 - PigmentEasel.smooth(calm - 100, calm, Double(y) / easel.scale))
            guard tooth > 0 else { break }
            for x in 0..<easel.width {
                let i = y * easel.page.bytesPerRow + x * 4, m = 1 + (dice.next() - 0.5) * tooth
                for k in 0..<3 { whole[i + k] = UInt8(min(255, Double(whole[i + k]) * m + dice.next())) }
            }
        }
    }
}

extension PigmentEasel {
    /// A glass that is only light: what is bright in its picture shines, what is dark lets the field through, and its outline is
    /// drawn in light as well. A little of the light hangs in the air around it.
    public func shine(_ cup: Cup, light: RGB) {
        each(cup, pad: 40) { film in
            let w = film.width, h = film.height, all = w * h, k = Float(scale)
            var own = [SIMD4<Float>](repeating: .zero, count: all), body = [Float](repeating: 0, count: all), line = body
            for at in 0..<all {
                let i = at * 4, a = Float(film.bytes[i + 3]) / 255
                own[at] = SIMD4(Float(film.bytes[i]), Float(film.bytes[i + 1]), Float(film.bytes[i + 2]), 0) / 255
                own[at].w = a
                body[at] = (own[at].x * 0.3 + own[at].y * 0.59 + own[at].z * 0.11) * a
            }
            body = Self.soft(body, w, h, max(1, Int(k * 1.2)))
            for y in 1..<h - 1 { for x in 1..<w - 1 {
                let at = y * w + x, gx = own[at + 1].w - own[at - 1].w + body[at + 1] - body[at - 1], gy = own[at + w].w - own[at - w].w + body[at + w] - body[at - w]
                line[at] = min(1, (gx * gx + gy * gy).squareRoot() * 1.2)
            } }
            line = Self.soft(line, w, h, max(1, Int(k)))
            let glow = Self.soft(body, w, h, Int(12 * k))
            let tint = SIMD4(Float(light.r), Float(light.g), Float(light.b), 0)
            for at in 0..<all {
                let c = own[at], a = c.w, lum = body[at]
                // Milk is bright all over; what models it is how much brighter a place is than those around it.
                let rise = min(1, max(0, (lum - 0.25) / 0.75)), form = min(1, max(0, 0.62 + (lum - glow[at]) * 2.6)), bright = rise * rise * (3 - 2 * rise) * a * form
                let shine = min(1, max(bright, line[at] * 0.8) + glow[at] * 0.2)
                // The drink keeps its colour, turned towards the light.
                let grey = max(c.x, max(c.y, c.z)), low = min(c.x, min(c.y, c.z)), hue = grey > 0.01 ? (grey - low) / grey : 0
                let color = tint + (c / max(0.2, grey) - tint) * (hue * 0.75 * a)
                let cover = min(1, shine + hue * a * 0.35)
                for k in 0..<3 { film.bytes[at * 4 + k] = UInt8(min(1, max(0, color[k])) * 255) }
                film.bytes[at * 4 + 3] = UInt8(cover * 255)
            }
        }
    }
}
