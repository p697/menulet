import Catalog
import CoreGraphics
import Foundation
import ImageIO

/// A dark green room with one lamp behind the drinks, and the polished counter they stand on. Measured like `PigmentEasel`.
public struct NightRoom {
    public struct Glass {
        /// The drink as it looks in the dark, and the same picture with everything inside its outline covered.
        let image: CGImage, outline: CGImage
        /// Where the whole picture lies, and the painted part of it.
        let picture: CGRect, body: CGRect
        let color: RGB
        /// 1 in the front row, a little less further back.
        let light: Double
        public init(image: CGImage, outline: CGImage, picture: CGRect, body: CGRect, color: RGB, light: Double) {
            (self.image, self.outline, self.picture, self.body, self.color, self.light) = (image, outline, picture, body, color, light)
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
        let whole = CGRect(x: 0, y: 0, width: PigmentEasel.across, height: easel.tall)
        PigmentEasel.put(room, in: whole, on: easel.page)
        for (i, glass) in glasses.enumerated() {
            mirror(glass, on: easel)
            // Through a glass one sees the room, and only a hint of the drinks behind it.
            if glasses[..<i].contains(where: { $0.body.intersects(glass.body) }) { clear(glass, room, whole, on: easel) }
            stand(glass, on: easel)
        }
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
        let glow = Light(0.42, 0.78, 0.58), gold = Light(0.95, 0.75, 0.42), middle = crown + radius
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
                        // The lamp is swept on around itself with a broad dry brush: soft as light, and every hair of the brush to be seen.
                        let reach: Double = (across * across + down * down).squareRoot() + (PigmentEasel.grain(x / 150 + 7, y / 150) - 0.5) * 46, turned: Double = atan2(across, -down), level: Double = 0.5 + 0.5 * cos(turned)
                        func sweep(_ long: Double, _ wide: Double, _ at: Double) -> Double {
                            // Two sets of strokes, each with its seam where the other covers it.
                            let above: Double = PigmentEasel.grain(turned * long + at, reach / wide), below: Double = PigmentEasel.grain((turned < 0 ? turned + 2 * .pi : turned) * long + at + 40, reach / wide)
                            return below + (above - below) * PigmentEasel.smooth(0.25, 0.75, level)
                        }
                        // Close to the lamp there is nothing but light, or the strokes would draw a target there.
                        let hairs: Double = (sweep(3.4, 8, 20) * 0.5 + sweep(2.4, 38, 50) * 0.5 - 0.5) * 1.35 * PigmentEasel.smooth(0.22, 0.72, reach / radius)
                        let light: Double = 0.035 + 0.30 * bell(reach / (radius * 0.80)) * max(0, 1 + hairs)
                        let away: Double = (across * across / 672_400 + down * down / 1_102_500).squareRoot()
                        let brush: Double = PigmentEasel.grain(x / 330 + PigmentEasel.grain(y / 70, 5) * 3, y / 8.5) * 0.62 + PigmentEasel.grain(x / 140, y / 27 + 60) * 0.38 - 0.5
                        let shade: Double = (1.28 - 0.86 * PigmentEasel.smooth(0, 1.15, away)) * (1 + plaster * 0.55 + brush * 0.62)
                        // One stroke of a fine brush around it, thick and thin, and dry in places.
                        let ring: Double = (across * across + turn * turn).squareRoot() - radius + (PigmentEasel.grain(x / 85, y / 85 + 12) - 0.5) * 9
                        let laden: Double = PigmentEasel.grain(x / 52 + 80, y / 52), dry: Double = PigmentEasel.smooth(0.22, 0.5, laden * 0.7 + PigmentEasel.grain(x / 3.1, y / 3.1) * 0.3)
                        let arc: Double = (bell(ring / (0.8 + 1.7 * laden)) * 0.74 * dry + bell(ring / 11.4) * 0.06) * high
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
        // The lamp shines through the drink onto the counter.
        Self.pool(at: CGPoint(x: x, y: foot + 12), wide * 0.62, wide * 0.15, glass.color, 0.22 * glass.light, .screen, page)
        Self.pool(at: CGPoint(x: x, y: foot - 5), wide * 0.36, wide * 0.05, RGB(r: 0, g: 0.02, b: 0.02), 0.62, .normal, page)
        PigmentEasel.put(glass.image, in: glass.picture, on: page)
    }

    private func clear(_ glass: Glass, _ room: CGImage, _ whole: CGRect, on easel: PigmentEasel) {
        let area = glass.body.insetBy(dx: -4, dy: -4)
        guard let film = PigmentEasel.canvas(Int(area.width * easel.scale), Int(area.height * easel.scale), scale: easel.scale) else { return }
        PigmentEasel.put(room, in: whole.offsetBy(dx: -area.minX, dy: -area.minY), on: film)
        film.setBlendMode(.destinationIn)
        PigmentEasel.put(glass.outline, in: glass.picture.offsetBy(dx: -area.minX, dy: -area.minY), on: film)
        if let image = film.makeImage() { PigmentEasel.put(image, in: area, on: easel.page, alpha: 0.74) }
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
    /// lines on white paper: here the lines are the light on its edges, and the white between them is the room. A `solid` cup is all paint.
    public static func lit(_ key: String, crushed: Bool, solid: Bool, light: Double) -> CGImage? {
        let name = "\(key)/\(Int(light * 100))" as NSString
        if let ready = shelf.object(forKey: name) { return ready }
        guard let image = develop(key, crushed: crushed, solid: solid, light: light) else { return nil }
        shelf.setObject(image, forKey: name, cost: image.bytesPerRow * image.height)
        return image
    }

    /// The glasses of the last few evenings, so that a menu with one drink changed is not developed all over again.
    nonisolated(unsafe) private static let shelf: NSCache<NSString, CGImage> = {
        let shelf = NSCache<NSString, CGImage>()
        shelf.totalCostLimit = 24_000_000
        return shelf
    }()

    private static func develop(_ key: String, crushed: Bool, solid: Bool, light: Double) -> CGImage? {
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

        var cover = film { step(0.4, 0.9, Float(max(mask[$0 * 4], mask[$0 * 4 + 2])) / 255) }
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
        let clear = PaintRest.all[key]?.isOpaque == true || PlateGuide.crowns.contains(key) ? 0 : 1 - step(0.125, 0.17, held / max(1, all))

        // White paper that runs on from the outside between a garnish and the rim is the room as well; cream and ice are less white.
        let rim = min(h, max(0, Int(level * Float(side)) - top))
        var bare = [Float](repeating: 0, count: count), seen = [Bool](repeating: false, count: count)
        func white(_ i: Int) -> UInt8 { min(paint[i * 4], paint[i * 4 + 1], paint[i * 4 + 2]) }
        for start in 0..<(rim * w) where !solid && !seen[start] && cover.v[start] >= 0.5 && white(start) > 240 {
            var piece = [start], at = 0, open = false
            seen[start] = true
            while at < piece.count {
                let i = piece[at]
                at += 1
                for j in [i - 1, i + 1, i - w, i + w] where j >= 0 && j < rim * w && !seen[j] {
                    if cover.v[j] < 0.5 { open = true } else if white(j) > 240 { seen[j] = true; piece.append(j) }
                }
            }
            if open, piece.count < 150 || Double(piece.count { white($0) > 252 }) > Double(piece.count) * (crushed && piece.count > 300 ? 0.6 : 0.44) { for i in piece { bare[i] = 1 } }
        }
        // The outline was cut on white paper, where nobody saw the holes it has in cream and in white cups. A hole that has
        // garnish round it, over crushed ice, is a real one.
        var cream = [Float](repeating: 0, count: count), known = cover.v.map { $0 >= 0.5 }
        for start in 0..<count where !known[start] {
            var piece = [start], at = 0, open = false, round = 0, pale = 0
            known[start] = true
            while at < piece.count {
                let i = piece[at]
                at += 1
                if i < w || i >= count - w || i % w == 0 || i % w == w - 1 { open = true }
                for j in [i - 1, i + 1, i - w, i + w] where j >= 0 && j < count {
                    if cover.v[j] >= 0.5 { round += 1; if bright.v[j] > 0.72, chroma.v[j] < 0.3 { pale += 1 } } else if !known[j] { known[j] = true; piece.append(j) }
                }
            }
            if !open, !crushed || pale * 4 > round * 3 {
                for i in piece where i < rim * w && abs(Float(Double(i % w + left) / side) - center) < across { (cover.v[i], bare[i], cream[i]) = (1, 0, 1) }
            }
        }
        let whipped = Film(w, h, cream).soft(2)
        let paper = Film(w, h, bare).soft(1)

        let colored = film { step(0.09, 0.26, chroma.v[$0]) }, about = colored.soft(1)
        // Salt on the rim is paint too, however white; so is ice that is heaped over it.
        let salt = film { Float(mask[$0 * 4 + 2]) / 255 }.soft(1)
        // How high crushed ice is heaped in every column: up to where the white lies still.
        var heap = [Float](repeating: Float(h), count: w)
        if crushed {
            let near = bright.soft(2)
            let tops = (0..<w).map { x -> Float in
                let p = (Float(Double(x + left) / side) - center) / max(1, across)
                var y = min(h, rim - Int(arch * max(0, 1 - p * p).squareRoot() * Float(side))), still = 0
                while y > 0, still < 12, cover.v[(y - 1) * w + x] > 0.5 {
                    y -= 1
                    let i = y * w + x
                    still = bright.v[i] > 0.8 && abs(bright.v[i] - near.v[i]) < 0.012 ? still + 1 : 0
                }
                // Cream has still places as well, with more cream over them.
                var top = y + still, run = 0
                while y > 0, cover.v[(y - 1) * w + x] > 0.5 {
                    y -= 1
                    let i = y * w + x
                    run = bright.v[i] > 0.7 && chroma.v[i] > 0.14 && chroma.v[i] < 0.4 ? run + 1 : 0
                    if run > 7 { top = y }
                }
                return Float(top)
            }
            // A few columns that found no end to it do not make a tower.
            let level = tops.indices.map { x in let near = tops[max(0, x - 24)...min(w - 1, x + 24)].sorted(); return near[near.count * 2 / 3] }
            heap = level.indices.map { x in let near = level[max(0, x - 9)...min(w - 1, x + 9)]; return near.reduce(0, +) / Float(near.count) }
        }
        let fine = bright.soft(1), hue = (0..<3).map { k in film { Float(paint[$0 * 4 + k]) / 255 }.soft(7) }

        typealias Light = SIMD3<Float>
        let ivory = Light(1, 0.955, 0.86), frost = Light(0.90, 0.955, 0.94), lamp = Light(1.03, 0.985, 0.925)
        var out = [UInt8](repeating: 0, count: count * 4)
        for i in 0..<count where cover.v[i] > 0 {
            let c = Light(Float(paint[i * 4]), Float(paint[i * 4 + 1]), Float(paint[i * 4 + 2])) / 255
            var body: Float = max(colored.v[i], about.v[i], inside.v[i] * (1 - clear))
            let above: Float = 1 - step(level - 1, level + 2, Float(Double(i / w + top) / side)), heaped: Float = step(-3, 3, Float(i / w) - heap[i % w])
            body = solid ? 1 : max(body, max(step(0.2, 0.6, salt.v[i]), heaped) * above * 0.96)
            body = max(body, min(1, whipped.v[i] * 3)) * (1 - paper.v[i])
            // Glass: ivory light along the lines, with a breath of whatever colour they were drawn in.
            let line: Float = pow(step(0.03, 0.6, 1 - fine.v[i]), 0.75), shine: Float = 0.94 - 0.2 * line, breath: Float = step(0, 0.12, chroma.v[i]) * 0.35
            let own: Light = c * (shine * breath / max(0.01, c.max()))
            var glass: Light = ivory * (shine * (1 - breath)) + own, veil: Float = 0.045 + 0.955 * line
            let water: Float = inside.v[i] * clear
            if water > 0 {
                // On white paper water was drawn with its shadows. In the dark those are its lights: the edges of the ice, the
                // bubbles, the line of the surface. Between them is the room, with a breath of cold light in it and no colour.
                let far: Float = (hue[0].v[i] + hue[1].v[i] + hue[2].v[i]) / 3, relief: Float = min(1, max(0, bright.v[i] - far - 0.01) * 5)
                let drawn: Float = pow(step(0.04, 0.42, 1 - fine.v[i]), 0.8)
                glass = glass * (1 - water) + (frost * (0.80 + 0.2 * relief)) * water
                veil = veil * (1 - water) + min(0.92, 0.085 + 0.62 * drawn + 0.34 * relief) * water
            }
            let grey: Float = c.sum() / 3, warm: Light = ((c - grey) * 1.2 + grey) * lamp
            let through: Float = (1 - body) * (1 - paper.v[i]) * veil, alpha: Float = body + through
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
