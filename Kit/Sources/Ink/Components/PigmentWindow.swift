import Catalog
import CoreGraphics
import Foundation
import Metal
import Synchronization

/// A drink cut out of its picture, for a page that is made from the picture itself and not only laid over it.
public struct CupCutout: @unchecked Sendable {
    public let image: CGImage
    /// Where the painted part lies, in shares of the picture.
    public let bounds: CGRect
    /// The glass without its garnish, as a share of the painted height.
    public let body: Double

    public init(image: CGImage, bounds: CGRect, body: Double) { (self.image, self.bounds, self.body) = (image, bounds, body) }

    /// Width over height of the painted part.
    public var aspect: Double { bounds.width * Double(image.width) / max(1, bounds.height * Double(image.height)) }

    /// The catalog's own print. How far a garnish stands above the rim is not measured, but the surface and the width of the
    /// drink are, and each kind of glass has its own proportions: the height it is filled to, and its height to its width.
    public static func print(_ key: String, glass: Glassware, small: Bool = false) -> CupCutout? {
        guard let image = MenuPlate.print(key, clipped: true, small: small) else { return nil }
        let box = PlateBox.of(key), tall = box.foot - box.top
        let (filled, slender): (Double, Double) = switch glass {
        case .coupe, .margarita: (1.16, 1.38)
        case .martini: (1.16, 1.89)
        case .nickAndNora: (1.16, 2.2)
        case .flute: (1.12, 4.6)
        case .collins, .hurricane: (1.22, 2.9)
        case .highball: (1.22, 2.5)
        case .wine: (1.22, 1.93)
        case .irishCoffee: (1.27, 2.18)
        case .shot: (1.27, 1.44)
        case .rocks, .snifter: (1.35, 1.28)
        case .teacup: (1.35, 1.12)
        case .copperMug: (1.45, 1.45)
        case .julep: (1.45, 1.9)
        case .tiki: (1.45, 2.7)
        }
        let byDepth = (box.foot - box.surface) * filled, widest = PaintCut.all[key]?.profile.compactMap { $0.count > 1 ? $0[1] / 50 : nil }.max()
        let body = widest.map { (byDepth * $0 * slender).squareRoot() } ?? byDepth
        return .init(image: image, bounds: CGRect(x: box.left, y: box.top, width: box.right - box.left, height: tall), body: min(1, max(0.4, body / max(0.01, tall))))
    }

    /// The painted part of a still on clear film, as shares of its picture.
    public static func painted(_ image: CGImage) -> CGRect? {
        let w = min(180, image.width), h = max(1, image.height * w / max(1, image.width))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { buffer in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let page = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            page.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var (left, right, top, foot) = (w, -1, h, -1)
        for y in 0..<h {
            for x in 0..<w where bytes[(y * w + x) * 4 + 3] > 40 { (left, right, top, foot) = (min(left, x), max(right, x), min(top, y), max(foot, y)) }
        }
        guard right > left, foot > top else { return nil }
        return CGRect(x: Double(left) / Double(w), y: Double(top) / Double(h), width: Double(right - left + 1) / Double(w), height: Double(foot - top + 1) / Double(h))
    }
}

/// Stills of the drinks nobody painted. The app's counter makes them; the package's own tests lend one.
public enum CupStills {
    public typealias Counter = @Sendable (DrinkSpec, Int) async -> CGImage?
    private static let counter = Mutex<Counter?>(nil)
    private static let shelf = Shelf()

    public static func serve(_ make: @escaping Counter) { counter.withLock { $0 = make } }

    public static func cutout(_ spec: DrinkSpec) async -> CupCutout? {
        guard let make = counter.withLock({ $0 }) else { return nil }
        return await shelf.cutout(spec, make)
    }

    private actor Shelf {
        private var kept: [(spec: DrinkSpec, cup: CupCutout)] = []

        func cutout(_ spec: DrinkSpec, _ make: Counter) async -> CupCutout? {
            if let found = kept.first(where: { $0.spec == spec }) { return found.cup }
            guard let image = await make(spec, 420), let bounds = CupCutout.painted(image) else { return nil }
            // The same glass with nothing on its rim tells how much of the picture is garnish.
            var bare = spec
            bare.garnish = []
            bare.look = DrinkLook(colors: spec.look.colors, layered: spec.look.layered, opacity: spec.look.opacity, fill: spec.look.fill)
            var body = 1.0
            if bare != spec, let plain = await make(bare, 120).flatMap(CupCutout.painted) { body = min(1, max(0.4, plain.height / bounds.height)) }
            let cup = CupCutout(image: image, bounds: bounds, body: body)
            kept.append((spec, cup))
            if kept.count > 24 { kept.removeFirst() }
            return cup
        }
    }
}

// MARK: 彩窗. The page is cut into pieces of glass, and every piece takes the colour of what stood behind it.

extension PigmentPress {
    /// Everything is measured in page widths, from the top left corner.
    public struct Glow: Sendable {
        let x: Double, y: Double, r: Double, color: RGB
        public init(x: Double, y: Double, r: Double, color: RGB) { (self.x, self.y, self.r, self.color) = (x, y, r, color) }
    }

    /// The loose grid the pieces grow from: one point in every square, and the colour it took.
    private struct Pieces { let gap: Double, across: Int, down: Int, points: [Float], colors: [UInt8] }

    /// `cups` are the whole pictures and the rectangles they fill. `lead` is how wide the strips are, of their usual width.
    public func window(ground: RGB, glows: [Glow], cups: [(image: CGImage, frame: CGRect)], coarse: Double, fine: Double, lead: Double = 1, seed: Int,
                       width: Int, height tall: Double) -> Sheet? {
        let w = lead < 1 ? 1080 : 540, h = Int((Double(w) * tall).rounded()), height = Int((Double(width) * tall).rounded())
        guard let scene = Self.sketch(w, h, { page in
            page.setFillColor(red: ground.r, green: ground.g, blue: ground.b, alpha: 1)
            page.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for glow in glows { Self.shine(glow, on: page, unit: Double(w)) }
            for cup in cups { Self.stand(cup, on: page, unit: Double(w), white: true) }
        }), var outline = Self.sketch(w, h, { page in
            for cup in cups { Self.stand(cup, on: page, unit: Double(w), white: false) }
        }) else { return nil }
        Self.settle(&outline, w, h)
        var dice = PigmentDice(seed)
        let big = Self.pieces(coarse, tall, scene, outline, w, h, inside: false, &dice), small = Self.pieces(fine, tall, scene, outline, w, h, inside: true, &dice)
        guard let mask = upload(outline, w, h), let bigAt = upload(big), let bigInk = upload(big.colors, big.across, big.down),
              let smallAt = upload(small), let smallInk = upload(small.colors, small.across, small.down) else { return nil }
        let page: [Double] = [tall, 1 / Double(width), big.gap, Double(big.across), Double(big.down), small.gap, Double(small.across), Double(small.down), lead]
        return work(width: width, height: height) { bench, target in
            bench.draw("Lead", onto: target, [page.map(Float.init)], [mask, bigAt, bigInk, smallAt, smallInk])
            return true
        }
    }

    private func upload(_ pieces: Pieces) -> MTLTexture? {
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg32Float, width: pieces.across, height: pieces.down, mipmapped: false)
        guard let texture = device.makeTexture(descriptor: shape) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, pieces.across, pieces.down), mipmapLevel: 0, withBytes: pieces.points, bytesPerRow: pieces.across * 8)
        return texture
    }

    private static func sketch(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let page = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            page.interpolationQuality = .high
            page.translateBy(x: 0, y: CGFloat(h))
            page.scaleBy(x: 1, y: -1)
            draw(page)
            return true
        }
        return drawn ? bytes : nil
    }

    /// Watercolour frays at the rim, lead does not: even out the edge the strip will follow.
    private static func settle(_ bytes: inout [UInt8], _ w: Int, _ h: Int) {
        var from = [UInt8](repeating: 0, count: w * h), to = from
        for i in 0..<(w * h) { from[i] = bytes[i * 4 + 3] }
        for step in [1, w, 1, w] {
            from.withUnsafeBufferPointer { a in
                to.withUnsafeMutableBufferPointer { b in
                    for i in 0..<(w * h) {
                        var sum = 0
                        for k in -1...1 { sum += Int(a[min(w * h - 1, max(0, i + k * step))]) }
                        b[i] = UInt8(sum / 3)
                    }
                }
            }
            swap(&from, &to)
        }
        for i in 0..<(w * h) { bytes[i * 4 + 3] = from[i] }
    }

    private static func shine(_ glow: Glow, on page: CGContext, unit: Double) {
        let c = glow.color
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let light = CGGradient(colorSpace: space, colorComponents: [c.r, c.g, c.b, 1, c.r, c.g, c.b, 0], locations: [0, 1], count: 2) else { return }
        let middle = CGPoint(x: glow.x * unit, y: glow.y * unit)
        page.drawRadialGradient(light, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: glow.r * unit, options: [])
    }

    /// The glass, over a pale shape of itself so that what is clear in it still lets light through.
    private static func stand(_ cup: (image: CGImage, frame: CGRect), on page: CGContext, unit: Double, white: Bool) {
        let frame = CGRect(x: cup.frame.minX * unit, y: cup.frame.minY * unit, width: cup.frame.width * unit, height: cup.frame.height * unit)
        page.saveGState()
        page.translateBy(x: 0, y: frame.minY + frame.maxY)
        page.scaleBy(x: 1, y: -1)
        if white {
            page.saveGState()
            page.setAlpha(0.55)
            page.beginTransparencyLayer(in: frame, auxiliaryInfo: nil)
            page.draw(cup.image, in: frame)
            page.setBlendMode(.sourceIn)
            page.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            page.fill(frame)
            page.endTransparencyLayer()
            page.restoreGState()
        }
        page.draw(cup.image, in: frame)
        page.restoreGState()
    }

    /// Each piece averages nine places around its point. Inside a glass only the glass counts, so its colour stays its own.
    private static func pieces(_ gap: Double, _ tall: Double, _ scene: [UInt8], _ outline: [UInt8], _ w: Int, _ h: Int, inside: Bool, _ dice: inout PigmentDice) -> Pieces {
        let across = Int((1 / gap).rounded(.up)) + 3, down = Int((tall / gap).rounded(.up)) + 3
        func at(_ x: Double, _ y: Double) -> Int { min(h - 1, max(0, Int((y * Double(w)).rounded()))) * w + min(w - 1, max(0, Int((x * Double(w)).rounded()))) }
        var points: [Float] = [], colors: [UInt8] = []
        points.reserveCapacity(across * down * 2)
        colors.reserveCapacity(across * down * 4)
        for j in 0..<down {
            for i in 0..<across {
                let x = (Double(i - 1) + 0.12 + dice.next() * 0.76) * gap, y = (Double(j - 1) + 0.12 + dice.next() * 0.76) * gap, light = 0.86 + dice.next() * 0.26
                points += [Float(x), Float(y)]
                var sum = SIMD3<Double>(), count = 0.0
                for k in 0..<9 {
                    let spot = at(x + Double(k % 3 - 1) * gap * 0.3, y + Double(k / 3 - 1) * gap * 0.3) * 4
                    if inside, outline[spot + 3] < 77 { continue }
                    sum += SIMD3(Double(scene[spot]), Double(scene[spot + 1]), Double(scene[spot + 2]))
                    count += 1
                }
                if count == 0 {
                    let spot = at(x, y) * 4
                    (sum, count) = (SIMD3(Double(scene[spot]), Double(scene[spot + 1]), Double(scene[spot + 2])), 1)
                }
                let c = sum / count, grey = (c.x + c.y + c.z) / 3
                for value in [c.x, c.y, c.z] { colors.append(UInt8(min(255, max(0, (grey + (value - grey) * 1.5) * light)))) }
                colors.append(255)
            }
        }
        return Pieces(gap: gap, across: across, down: down, points: points, colors: colors)
    }
}
