import Catalog
import CoreGraphics
import Foundation
import ImageIO

/// A dark room with one warm lamp behind the drinks, and the polished counter they stand on. Measured like `PigmentEasel`.
public struct NightRoom {
    public struct Glass {
        let image: CGImage
        /// Where the whole picture lies, and the painted part of it.
        let picture: CGRect, body: CGRect
        let color: RGB
        /// 1 in the front row, a little less further back.
        let light: Double
        public init(image: CGImage, picture: CGRect, body: CGRect, color: RGB, light: Double) {
            (self.image, self.picture, self.body, self.color, self.light) = (image, picture, body, color, light)
        }
    }

    let ground: RGB
    /// The far edge of the counter, the top of the golden arc and its radius, and the height the lamp hangs at.
    let edge: Double, crown: Double, radius: Double, lamp: Double
    /// From the back of the room to the front.
    let glasses: [Glass]

    public init(ground: RGB, edge: Double, crown: Double, radius: Double, lamp: Double, glasses: [Glass]) {
        (self.ground, self.edge, self.crown, self.radius, self.lamp, self.glasses) = (ground, edge, crown, radius, lamp, glasses)
    }

    public func paint(on easel: PigmentEasel) -> PigmentPress.Sheet? {
        guard let room = room(easel) else { return nil }
        PigmentEasel.put(room, in: CGRect(x: 0, y: 0, width: PigmentEasel.across, height: easel.tall), on: easel.page)
        for glass in glasses { stand(glass, on: easel) }
        // The counter goes dark before the page ends, whatever is still mirrored in it.
        easel.page.drawLinearGradient(Self.fade([(ground, 0), (ground, 1)]), start: CGPoint(x: 0, y: easel.tall - 64), end: CGPoint(x: 0, y: easel.tall - 2), options: .drawsAfterEndLocation)
        return easel.finish()
    }

    // MARK: The room

    /// Wall, lamp light, arc and counter, pixel by pixel: so much dark needs a grain, or it falls into bands.
    private func room(_ easel: PigmentEasel) -> CGImage? {
        let w = easel.width, h = easel.height, unit = 1 / easel.scale, tall = easel.tall
        typealias Light = SIMD3<Double>
        let wall = Light(10, 41, 33) / 255, wood = Light(7, 25, 21) / 255, end = Light(ground.r, ground.g, ground.b)
        let glow = Light(1, 0.58, 0.24), gold = Light(0.95, 0.75, 0.42), middle = crown + radius
        func bell(_ v: Double) -> Double { exp(-v * v) }
        var bytes = [UInt8](repeating: 255, count: w * h * 4), dice = PigmentDice(9)
        bytes.withUnsafeMutableBufferPointer { out in
            for row in 0..<h {
                let y: Double = (Double(row) + 0.5) * unit
                let under = PigmentEasel.smooth(edge - 1.2, edge + 1.2, y), depth: Double = max(0, (y - edge) / max(1, tall - edge))
                let lip = bell((y - edge) / 1.5), last = PigmentEasel.smooth(tall - 130, tall - 4, y), down: Double = y - lamp, turn: Double = y - middle
                let high: Double = 0.62 + 0.38 * PigmentEasel.smooth(middle, crown, y), dim: Double = exp(-depth * 1.5) * 0.25
                for column in 0..<w {
                    let x: Double = (Double(column) + 0.5) * unit, across: Double = x - 540
                    var c = Light.zero
                    if under < 1 {
                        let coarse: Double = PigmentEasel.grain(x / 210, y / 150) * 0.6, medium: Double = PigmentEasel.grain(x / 64 + 40, y / 47) * 0.27
                        let plaster: Double = coarse + medium + PigmentEasel.grain(x / 21, y / 17 + 90) * 0.13 - 0.5
                        let far: Double = (across * across + down * down) / (radius * radius)
                        let light: Double = exp(-far * 2.1) * 0.43 + exp(-far * 0.55) * 0.045
                        let away: Double = (across * across / 672_400 + down * down / 1_102_500).squareRoot()
                        // Where the lamp is, its gold takes the place of the green instead of turning it to olive.
                        let shade: Double = (1.28 - 0.86 * PigmentEasel.smooth(0, 1.15, away)) * (1 + plaster * 0.5) * (1 - light * 1.5)
                        let ring: Double = (across * across + turn * turn).squareRoot() - radius
                        let arc: Double = (bell(ring / 1.22) * 0.74 + bell(ring / 11.4) * 0.085) * high
                        let warm: Double = light * (1 + plaster * 0.32) + (ring < 1 ? 0.022 : 0)
                        c = wall * shade
                        c += glow * warm
                        c += gold * arc
                    }
                    if under > 0 {
                        let sheen: Double = bell(across / (radius * 1.02)) * dim * (0.72 + 0.56 * PigmentEasel.grain(x / 420, y / 6)), deep: Double = 1.25 - 0.45 * depth
                        let counter: Light = wood * deep + glow * sheen
                        c = c * (1 - under) + counter * under
                    }
                    let rim: Double = lip * bell(across / (radius * 1.3)) * 0.4
                    c += gold * rim
                    c = c * (1 - last) + end * last
                    let speck: Double = (dice.next() - 0.5) * 2.6 * (1 - last) + 0.5, i = (row * w + column) * 4
                    for k in 0..<3 {
                        let v: Double = c[k] * 255 + speck
                        out[i + k] = UInt8(max(0, min(255, v)))
                    }
                }
            }
        }
        return PigmentEasel.image(.init(width: w, height: h, bytes: bytes))
    }

    // MARK: The glasses

    private func stand(_ glass: Glass, on easel: PigmentEasel) {
        let page = easel.page, foot = glass.body.maxY, x = glass.body.midX, wide = glass.body.width
        mirror(glass, on: easel)
        // The lamp shines through the drink onto the counter.
        Self.pool(at: CGPoint(x: x, y: foot + 12), wide * 0.62, wide * 0.15, glass.color, 0.22 * glass.light, .screen, page)
        Self.pool(at: CGPoint(x: x, y: foot - 5), wide * 0.36, wide * 0.05, RGB(r: 0, g: 0.02, b: 0.02), 0.62, .normal, page)
        PigmentEasel.put(glass.image, in: glass.picture, on: page)
    }

    /// The upper part fades first, and the wood blurs what is left.
    private func mirror(_ glass: Glass, on easel: PigmentEasel) {
        let area = glass.body.insetBy(dx: -8, dy: 0), scale = easel.scale * 0.42, deep = min(area.height, 240)
        guard let film = PigmentEasel.canvas(Int(area.width * scale), Int(deep * scale), scale: scale) else { return }
        film.saveGState()
        film.translateBy(x: 0, y: area.height)
        film.scaleBy(x: 1, y: -1)
        PigmentEasel.put(glass.image, in: glass.picture.offsetBy(dx: -area.minX, dy: -area.minY), on: film)
        film.restoreGState()
        film.setBlendMode(.destinationIn)
        let black = RGB(r: 0, g: 0, b: 0)
        film.drawLinearGradient(Self.fade([(black, 1), (black, 0.42), (black, 0)]), start: .zero, end: CGPoint(x: 0, y: min(deep, area.height * 0.46)), options: .drawsAfterEndLocation)
        guard let image = film.makeImage() else { return }
        PigmentEasel.put(image, in: CGRect(x: area.minX, y: glass.body.maxY - 5, width: area.width, height: deep), on: easel.page, alpha: 0.46 * glass.light)
    }

    private static func pool(at middle: CGPoint, _ wide: Double, _ high: Double, _ color: RGB, _ alpha: Double, _ mode: CGBlendMode, _ page: CGContext) {
        page.saveGState()
        page.setBlendMode(mode)
        page.translateBy(x: middle.x, y: middle.y)
        page.scaleBy(x: wide, y: high)
        page.drawRadialGradient(fade([(color, alpha), (color, alpha * 0.45), (color, 0)]), startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        page.restoreGState()
    }

    private static func fade(_ stops: [(RGB, Double)]) -> CGGradient {
        CGGradient(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colorComponents: stops.flatMap { [$0.0.r, $0.0.g, $0.0.b, $0.1] }, locations: nil, count: stops.count)!
    }

    // MARK: Out of the white paper

    /// The print of a drink as it would stand in the dark. Its paint stays paint, lit from behind. Glass was drawn with grey
    /// lines on white paper: here the lines are the light on its edges, and the white between them is the room.
    public static func lit(_ key: String, crushed: Bool, light: Double) -> CGImage? {
        let name = "\(key)/\(Int(light * 100))" as NSString
        if let ready = shelf.object(forKey: name) { return ready }
        guard let image = develop(key, crushed: crushed, light: light) else { return nil }
        shelf.setObject(image, forKey: name, cost: image.bytesPerRow * image.height)
        return image
    }

    /// The glasses of the last few evenings, so that a menu with one drink changed is not developed all over again.
    nonisolated(unsafe) private static let shelf: NSCache<NSString, CGImage> = {
        let shelf = NSCache<NSString, CGImage>()
        shelf.totalCostLimit = 24_000_000
        return shelf
    }()

    private static func develop(_ key: String, crushed: Bool, light: Double) -> CGImage? {
        guard let cut = PaintCut.all[key], let source = CoastArt.master(key), let url = Bundle.drinkArt.url(forResource: key, withExtension: "webp", subdirectory: "Coast/pour"),
              let file = CGImageSourceCreateWithURL(url as CFURL, nil), let matte = CGImageSourceCreateImageAtIndex(file, 0, nil),
              let surface = cut.profile.first, let floor = cut.profile.last, surface.count > 3 else { return nil }
        let n = min(source.width, 632), side = Double(n) / 100
        let left = max(0, Int((cut.left - 2) * side)), top = max(0, Int((cut.top - 2) * side))
        let w = min(n, Int((cut.right + 2) * side)) - left, h = min(n, Int((cut.foot + 2) * side)) - top
        func read(_ image: CGImage) -> [UInt8]? {
            guard let page = PigmentEasel.canvas(w, h, scale: 1) else { return nil }
            PigmentEasel.put(image, in: CGRect(x: -left, y: -top, width: n, height: n), on: page)
            return PigmentEasel.pixels(page)?.bytes
        }
        guard w > 8, h > 8, let paint = read(source), let mask = read(matte) else { return nil }
        let count = w * h
        func film(_ value: (Int) -> Float) -> Film { Film(w, h, (0..<count).map(value)) }
        func step(_ a: Float, _ b: Float, _ v: Float) -> Float { let t = min(1, max(0, (v - a) / (b - a))); return t * t * (3 - 2 * t) }

        let cover = film { step(0.55, 0.98, Float(max(mask[$0 * 4], mask[$0 * 4 + 2])) / 255) }
        let bright = film { i in
            let red = Float(paint[i * 4]) * 0.3, green = Float(paint[i * 4 + 1]) * 0.59, blue = Float(paint[i * 4 + 2]) * 0.11
            return (red + green + blue) / 255
        }
        let chroma = film { i in
            let r = paint[i * 4], g = paint[i * 4 + 1], b = paint[i * 4 + 2]
            return Float(max(r, g, b) - min(r, g, b)) / 255
        }

        // The room inside the wall, from the surface of the drink to its floor.
        let across = Float(surface[1]), arch = max(0.6, Float(surface[1] * surface[3]) * 0.9), level = Float(surface[0]), center = Float(surface[2]), bottom = Float(floor[0])
        var room = [Float](repeating: 0, count: count)
        for y in 0..<h {
            let at = Double(y + top) / side, v = Float(at), half = Float(cut.halfWidth(at: at)), middle = Float(cut.middle(at: at))
            let below = step(level - arch * 0.5, level + 0.8, v) * (1 - step(bottom - 0.5, bottom + 2, v))
            for x in 0..<w {
                let u = Float(Double(x + left) / side), p: Float = (u - center) / max(1, across), q: Float = (v - level) / arch
                let within: Float = step(-1.2, 0.8, half - abs(u - middle)) * below, top: Float = 1 - step(0.85, 1.1, p * p + q * q)
                room[y * w + x] = max(within, top)
            }
        }
        let inside = Film(w, h, room).soft(1)
        var held: Float = 0, all: Float = 0
        for i in 0..<count { let v = inside.v[i] * cover.v[i]; held += chroma.v[i] * v; all += v }
        // How nearly the drink is water. Water holds light, not milk.
        let clear = 1 - step(0.10, 0.22, held / max(1, all))

        let colored = film { step(0.09, 0.26, chroma.v[$0]) }, about = colored.soft(1)
        // Salt on the rim is paint too, however white; so is ice that is heaped over it.
        let salt = film { Float(mask[$0 * 4 + 2]) / 255 }.soft(1)
        var heap: Film?
        if crushed {
            let near = bright.soft(1), rough = film { i in let d: Float = bright.v[i] - near.v[i]; return d * d }.soft(3), core = cover.soft(3)
            // Joined up, then freed of everything as thin as the line of a rim.
            let joined = film { rough.v[$0] > 0.00014 && core.v[$0] > 0.95 ? 1 : 0 }.soft(4), whole = film { joined.v[$0] > 0.3 ? 1 : 0 }.soft(9)
            let thick = film { whole.v[$0] > 0.8 ? 1 : 0 }.soft(9)
            heap = film { step(0.04, 0.2, thick.v[$0]) }
        }
        let fine = bright.soft(1), near = bright.soft(7), wide = bright.soft(11)
        let hue = (0..<3).map { k in film { Float(paint[$0 * 4 + k]) / 255 }.soft(7) }

        typealias Light = SIMD3<Float>
        let ivory = Light(1, 0.955, 0.86), pale = Light(1, 0.93, 0.70), lamp = Light(1.03, 0.985, 0.925)
        var out = [UInt8](repeating: 0, count: count * 4)
        for i in 0..<count where cover.v[i] > 0 {
            let c = Light(Float(paint[i * 4]), Float(paint[i * 4 + 1]), Float(paint[i * 4 + 2])) / 255
            var body: Float = max(colored.v[i], about.v[i], inside.v[i] * (1 - clear))
            body = max(body, step(0.2, 0.6, salt.v[i]) * 0.96)
            if let heap {
                let above: Float = 1 - step(level - 1, level + 2, Float(Double(i / w + top) / side))
                body = max(body, heap.v[i] * above * 0.96)
            }
            // Glass: ivory light along the lines, with a breath of whatever colour they were drawn in.
            let line: Float = pow(step(0.03, 0.75, 1 - bright.v[i]), 0.75), shine: Float = 0.94 - 0.2 * line, breath: Float = step(0, 0.12, chroma.v[i]) * 0.35
            let own: Light = c * (shine * breath / max(0.01, c.max()))
            var glass: Light = ivory * (shine * (1 - breath)) + own, veil: Float = 0.045 + 0.955 * line
            let water: Float = inside.v[i] * clear
            if water > 0 {
                let soft = Light(hue[0].v[i], hue[1].v[i], hue[2].v[i]), grey: Float = soft.sum() / 3
                let tint: Light = (pale + (soft - grey) * 1.5).clamped(lowerBound: .zero, upperBound: .one)
                let edge: Float = min(1, max(0, (wide.v[i] - fine.v[i]) * 3.4)), gleam: Float = min(1, max(0, (fine.v[i] - near.v[i]) * 5))
                let full: Float = min(0.97, 0.20 + edge + gleam * 2.2)
                glass = glass * (1 - water) + tint * water
                veil = veil * (1 - water) + full * water
            }
            let grey: Float = c.sum() / 3, warm: Light = ((c - grey) * 1.2 + grey) * lamp
            let through: Float = (1 - body) * veil, alpha: Float = body + through
            let mixed: Light = (warm * body + glass * through) * (Float(light) / max(0.001, alpha))
            for k in 0..<3 { out[i * 4 + k] = UInt8(min(1, max(0, mixed[k])) * 255) }
            out[i * 4 + 3] = UInt8(min(1, alpha * cover.v[i]) * 255)
        }
        guard let image = PigmentEasel.image(.init(width: w, height: h, bytes: out)), let page = PigmentEasel.canvas(n, n, scale: 1) else { return nil }
        PigmentEasel.put(image, in: CGRect(x: left, y: top, width: w, height: h), on: page)
        return page.makeImage()
    }

    /// One value for every pixel.
    private struct Film {
        let w: Int, h: Int
        var v: [Float]
        init(_ w: Int, _ h: Int, _ v: [Float]) { (self.w, self.h, self.v) = (w, h, v) }

        /// Averaged twice over `reach` pixels to every side.
        func soft(_ reach: Int) -> Film {
            var from = v, to = v
            for (along, count, lines, jump) in [(1, w, h, w), (w, h, w, 1), (1, w, h, w), (w, h, w, 1)] {
                from.withUnsafeBufferPointer { from in
                    to.withUnsafeMutableBufferPointer { to in
                        for line in 0..<lines {
                            let start = line * jump
                            var sum: Float = 0
                            for k in 0..<min(count, reach) { sum += from[start + k * along] }
                            for k in 0..<count {
                                if k + reach < count { sum += from[start + (k + reach) * along] }
                                if k > reach { sum -= from[start + (k - reach - 1) * along] }
                                to[start + k * along] = sum / Float(min(count - 1, k + reach) - max(0, k - reach) + 1)
                            }
                        }
                    }
                }
                swap(&from, &to)
            }
            return Film(w, h, from)
        }
    }
}
