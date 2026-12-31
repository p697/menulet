import CoreGraphics
import Foundation
import ImageIO

/// A page painted stroke by stroke. Everything is measured in 1/1080 of the page's width, from the top left corner, so a brush
/// keeps its size whatever the page is printed at. Used from one thread, thrown away when the sheet is done.
public final class PigmentEasel {
    public static let across = 1080.0

    public struct Cup {
        public let image: CGImage
        /// Where the whole picture lies, and the painted part of it.
        public let picture: CGRect, body: CGRect
        public let color: RGB
        /// Leaning around the middle of its foot.
        public var degrees: Double
        /// The name of the print, where it is one.
        public var plate: String?
        public init(image: CGImage, picture: CGRect, body: CGRect, color: RGB, degrees: Double = 0, plate: String? = nil) {
            (self.image, self.picture, self.body, self.color, self.degrees, self.plate) = (image, picture, body, color, degrees, plate)
        }
    }

    /// Straight (not premultiplied) RGBA bytes.
    public struct Pixels {
        public let width: Int, height: Int
        public var bytes: [UInt8]
    }

    public let width: Int, height: Int
    /// Height of the page in its own units, and pixels to one unit.
    public let tall: Double, scale: Double
    /// Draw here, in page units. Images go through `put`, which keeps them upright.
    public let page: CGContext

    /// `tall` is in page widths, as `MenuPigments` measures.
    public init?(width: Int, tall: Double) {
        let height = Int((Double(width) * tall).rounded())
        guard let page = Self.canvas(width, height, scale: Double(width) / Self.across) else { return nil }
        (self.width, self.height, self.tall, scale, self.page) = (width, height, tall * Self.across, Double(width) / Self.across, page)
    }

    static func canvas(_ width: Int, _ height: Int, scale: Double) -> CGContext? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let page = CGContext(data: nil, width: max(1, width), height: max(1, height), bitsPerComponent: 8, bytesPerRow: max(1, width) * 4, space: space,
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        page.interpolationQuality = .high
        page.setLineCap(.round)
        page.setLineJoin(.round)
        page.translateBy(x: 0, y: CGFloat(height))
        page.scaleBy(x: scale, y: -scale)
        return page
    }

    public func finish() -> PigmentPress.Sheet? {
        Self.read(page).flatMap { PigmentPress.Sheet($0, width: width, height: height) }
    }

    private static func read(_ page: CGContext) -> [UInt8]? {
        page.data.map { Array(UnsafeRawBufferPointer(start: $0, count: page.bytesPerRow * page.height)) }
    }

    // MARK: Pictures

    /// A backdrop from `Coast/scenes`.
    public static func scene(_ name: String) -> CGImage? {
        guard let url = Bundle.drinkArt.url(forResource: name, withExtension: "webp", subdirectory: "Coast/scenes"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// An image, upright, into `frame`. `degrees` turns it around the middle of its foot.
    public static func put(_ image: CGImage, in frame: CGRect, on page: CGContext, alpha: Double = 1, degrees: Double = 0, around foot: CGPoint? = nil) {
        page.saveGState()
        page.setAlpha(alpha)
        if degrees != 0 {
            let foot = foot ?? CGPoint(x: frame.midX, y: frame.maxY)
            page.translateBy(x: foot.x, y: foot.y)
            page.rotate(by: degrees * .pi / 180)
            page.translateBy(x: -foot.x, y: -foot.y)
        }
        page.translateBy(x: 0, y: frame.minY + frame.maxY)
        page.scaleBy(x: 1, y: -1)
        page.draw(image, in: frame)
        page.restoreGState()
    }

    public static func put(_ cup: Cup, on page: CGContext, alpha: Double = 1) {
        put(cup.image, in: cup.picture, on: page, alpha: alpha, degrees: cup.degrees, around: CGPoint(x: cup.body.midX, y: cup.body.maxY))
    }

    /// Fills the page with a 3:4 scene, cropped at the sides or the foot when the page is taller or shorter than that.
    public func cover(_ image: CGImage, on other: CGContext? = nil, alpha: Double = 1) {
        let shape = Double(image.height) / Double(image.width), wide = max(Self.across, tall / shape), high = wide * shape
        Self.put(image, in: CGRect(x: (Self.across - wide) / 2, y: 0, width: wide, height: high), on: other ?? page, alpha: alpha)
    }

    /// The same outline in one flat colour.
    public static func silhouette(_ image: CGImage, _ color: RGB) -> CGImage? {
        guard let page = canvas(image.width, image.height, scale: 1) else { return nil }
        let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        put(image, in: all, on: page)
        page.setBlendMode(.sourceIn)
        page.setFillColor(red: color.r, green: color.g, blue: color.b, alpha: 1)
        page.fill(all)
        return page.makeImage()
    }

    // MARK: Working from a small draft

    /// A small copy of the page to take colours from, and where the glasses are on it.
    public struct Draft {
        public let width: Int, height: Int, scale: Double
        /// Premultiplied RGBA of everything, and the coverage of the glasses alone, both 0–255.
        public let bytes: [UInt8], mask: [UInt8]

        @inline(__always) public func index(_ x: Double, _ y: Double) -> Int {
            min(height - 1, max(0, Int(y * scale))) * width + min(width - 1, max(0, Int(x * scale)))
        }
        /// 0–255 each.
        @inline(__always) public func color(_ x: Double, _ y: Double) -> SIMD4<Double> {
            let i = index(x, y) * 4
            return SIMD4(Double(bytes[i]), Double(bytes[i + 1]), Double(bytes[i + 2]), Double(bytes[i + 3]))
        }
        /// How much of this spot is glass, 0–1.
        @inline(__always) public func cup(_ x: Double, _ y: Double) -> Double { Double(mask[index(x, y)]) / 255 }
    }

    /// `draw` paints the draft in page units; `cups` are the glasses it holds.
    public func draft(scale: Double = 0.5, cups: [Cup], _ draw: (CGContext) -> Void) -> Draft? {
        let w = Int((Self.across * scale).rounded()), h = Int((tall * scale).rounded())
        guard let all = Self.canvas(w, h, scale: scale), let only = Self.canvas(w, h, scale: scale) else { return nil }
        draw(all)
        for cup in cups { Self.put(cup, on: only) }
        guard let bytes = Self.read(all), let glass = Self.read(only) else { return nil }
        return Draft(width: w, height: h, scale: scale, bytes: bytes, mask: (0..<(w * h)).map { glass[$0 * 4 + 3] })
    }

    /// Which way the drawing runs at every spot, for strokes that follow it.
    public struct Flow {
        let width: Int, height: Int, scale: Double
        let angle: [Float], strength: [Float]
        @inline(__always) func index(_ x: Double, _ y: Double) -> Int {
            min(height - 1, max(0, Int(y * scale))) * width + min(width - 1, max(0, Int(x * scale)))
        }
        /// Along the edge, in radians; and how clear an edge it is, 0 to about 0.5.
        @inline(__always) public func at(_ x: Double, _ y: Double) -> (angle: Double, strength: Double) {
            let i = index(x, y)
            return (Double(angle[i]), Double(strength[i]))
        }
    }

    /// `glassOnly` follows the outline of the glasses and nothing behind them.
    public static func flow(_ draft: Draft, soft: Int = 2, glassOnly: Bool = false) -> Flow {
        let step = max(1, Int((draft.scale / 0.25).rounded())), w = draft.width / step, h = draft.height / step
        var light = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * step * draft.width + x * step
                light[y * w + x] = glassOnly ? 1 - Float(draft.mask[i]) / 255
                    : (Float(draft.bytes[i * 4]) * 0.3 + Float(draft.bytes[i * 4 + 1]) * 0.59 + Float(draft.bytes[i * 4 + 2]) * 0.11) / 255 + 1 - Float(draft.bytes[i * 4 + 3]) / 255
            }
        }
        var xx = [Float](repeating: 0, count: w * h), yy = xx, xy = xx
        for y in 1..<max(2, h - 1) where h > 2 {
            for x in 1..<max(2, w - 1) where w > 2 {
                let i = y * w + x, gx = light[i + 1] - light[i - 1], gy = light[i + w] - light[i - w]
                (xx[i], yy[i], xy[i]) = (gx * gx, gy * gy, gx * gy)
            }
        }
        for _ in 0..<2 { blur(&xx, w, h, soft); blur(&yy, w, h, soft); blur(&xy, w, h, soft) }
        var angle = [Float](repeating: 0, count: w * h), strength = angle
        for i in 0..<(w * h) {
            angle[i] = 0.5 * atan2(2 * xy[i], xx[i] - yy[i]) + .pi / 2
            strength[i] = (xx[i] + yy[i]).squareRoot()
        }
        return Flow(width: w, height: h, scale: draft.scale / Double(step), angle: angle, strength: strength)
    }

    private static func blur(_ values: inout [Float], _ w: Int, _ h: Int, _ reach: Int) {
        guard reach > 0 else { return }
        var other = values
        for (along, count, lines, jump) in [(1, w, h, w), (w, h, w, 1)] {
            values.withUnsafeBufferPointer { from in
                other.withUnsafeMutableBufferPointer { to in
                    for line in 0..<lines {
                        for k in 0..<count {
                            var sum: Float = 0, n: Float = 0
                            for q in max(0, k - reach)...min(count - 1, k + reach) { sum += from[line * jump + q * along]; n += 1 }
                            to[line * jump + k * along] = sum / n
                        }
                    }
                }
            }
            swap(&values, &other)
        }
    }

    /// Averaged twice over `reach` pixels to every side, as quickly for a wide reach as for a narrow one.
    static func soft(_ values: [Float], _ w: Int, _ h: Int, _ reach: Int) -> [Float] {
        var from = values, to = values
        for (along, count, lines, jump) in [(1, w, h, w), (w, h, w, 1), (1, w, h, w), (w, h, w, 1)] {
            from.withUnsafeBufferPointer { from in
                to.withUnsafeMutableBufferPointer { to in
                    for line in 0..<lines {
                        let start = line * jump
                        var sum: Float = 0
                        for k in -reach...reach { sum += from[start + min(count - 1, max(0, k)) * along] }
                        for k in 0..<count {
                            to[start + k * along] = sum / Float(2 * reach + 1)
                            sum += from[start + min(count - 1, k + reach + 1) * along] - from[start + max(0, k - reach) * along]
                        }
                    }
                }
            }
            swap(&from, &to)
        }
        return from
    }

    // MARK: Pixel by pixel

    /// Draws one glass by itself at the page's own resolution, `pad` units of clear film around its picture, lets `work` change
    /// it, and lays it on the page where the glass stands (leaning, if it leans).
    public func each(_ cup: Cup, pad: Double = 14, _ work: (inout Pixels) -> Void) {
        let area = cup.body.insetBy(dx: -pad, dy: -pad), w = Int((area.width * scale).rounded(.up)), h = Int((area.height * scale).rounded(.up))
        guard w > 0, h > 0, let film = Self.canvas(w, h, scale: scale) else { return }
        Self.put(cup.image, in: cup.picture.offsetBy(dx: -area.minX, dy: -area.minY), on: film)
        guard var pixels = Self.pixels(film) else { return }
        work(&pixels)
        guard let image = Self.image(pixels) else { return }
        Self.put(image, in: CGRect(x: area.minX, y: area.minY, width: Double(w) / scale, height: Double(h) / scale), on: page,
                 degrees: cup.degrees, around: CGPoint(x: cup.body.midX, y: cup.body.maxY))
    }

    /// Lets `work` change the whole finished page.
    public func finish(_ work: (inout Pixels) -> Void) -> PigmentPress.Sheet? {
        guard var pixels = Self.pixels(page) else { return nil }
        work(&pixels)
        Self.premultiply(&pixels.bytes)
        return PigmentPress.Sheet(pixels.bytes, width: width, height: height)
    }

    public static func pixels(_ page: CGContext) -> Pixels? {
        guard var bytes = read(page) else { return nil }
        bytes.withUnsafeMutableBufferPointer { p in
            for i in stride(from: 0, to: p.count, by: 4) where p[i + 3] > 0 && p[i + 3] < 255 {
                let a = Int(p[i + 3])
                for k in 0..<3 { p[i + k] = UInt8(min(255, (Int(p[i + k]) * 255 + a / 2) / a)) }
            }
        }
        return Pixels(width: page.width, height: page.height, bytes: bytes)
    }

    private static func premultiply(_ bytes: inout [UInt8]) {
        bytes.withUnsafeMutableBufferPointer { p in
            for i in stride(from: 0, to: p.count, by: 4) where p[i + 3] < 255 {
                let a = Int(p[i + 3])
                for k in 0..<3 { p[i + k] = UInt8((Int(p[i + k]) * a + 127) / 255) }
            }
        }
    }

    public static func image(_ pixels: Pixels) -> CGImage? {
        var bytes = pixels.bytes
        premultiply(&bytes)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: pixels.width, height: pixels.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: pixels.width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil, shouldInterpolate: true,
                       intent: .defaultIntent)
    }

    // MARK: Small arithmetic

    /// Smooth noise, 0–1, the same on every page.
    @inline(__always) public static func grain(_ x: Double, _ y: Double) -> Double {
        let fx = x.rounded(.down), fy = y.rounded(.down), u = x - fx, v = y - fy, i = Int(fx), j = Int(fy)
        func at(_ i: Int, _ j: Int) -> Double { Double(speckle[((j & 255) << 8) | (i & 255)]) }
        let s = u * u * (3 - 2 * u), t = v * v * (3 - 2 * v)
        let a = at(i, j), b = at(i + 1, j), c = at(i, j + 1), d = at(i + 1, j + 1)
        return (a + (b - a) * s) * (1 - t) + (c + (d - c) * s) * t
    }
    private static let speckle: [Float] = { var dice = PigmentDice(5); return (0..<65_536).map { _ in Float(dice.next()) } }()

    @inline(__always) public static func smooth(_ a: Double, _ b: Double, _ v: Double) -> Double {
        let t = min(1, max(0, (v - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    /// Louder by `amount`, away from grey. 0–255 in, not clamped.
    @inline(__always) public static func loud(_ c: SIMD4<Double>, _ amount: Double) -> SIMD4<Double> {
        let grey = (c.x + c.y + c.z) / 3
        return SIMD4(grey + (c.x - grey) * amount, grey + (c.y - grey) * amount, grey + (c.z - grey) * amount, c.w)
    }

    /// 0–255 in, 0–1 out.
    @inline(__always) public static func light(_ c: SIMD4<Double>) -> Double { (c.x * 0.3 + c.y * 0.59 + c.z * 0.11) / 255 }
}

extension CGContext {
    public func ink(_ color: RGB, _ alpha: Double = 1) {
        setStrokeColor(red: color.r, green: color.g, blue: color.b, alpha: alpha)
        setFillColor(red: color.r, green: color.g, blue: color.b, alpha: alpha)
    }
}
