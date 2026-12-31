import Catalog
import CoreGraphics
import Foundation
import ImageIO
import Metal

/// Where a print holds its glass, in shares of its side.
public struct PlateBox: Sendable {
    public var cx = 0.5, top = 0.12, foot = 0.90, left = 0.30, right = 0.70
    /// The drink itself, from its surface to the bottom of the glass.
    public var surface = 0.34, floor = 0.84

    init() {}
    init(_ cut: PaintCut) {
        (cx, top, foot, left, right) = (cut.cx / 100, cut.top / 100, cut.foot / 100, cut.left / 100, cut.right / 100)
        if let first = cut.profile.first?.first, let last = cut.profile.last?.first, last > first { (surface, floor) = (first / 100, last / 100) }
    }
    public static func of(_ key: String?) -> PlateBox { key.flatMap { PaintCut.all[$0] }.map(PlateBox.init) ?? PlateBox() }
}

/// Lays, runs and dries the paint of a printed menu (`Pigment.metal`) and hands it back as ink on clear film. Preview and
/// export use the same sheet. It draws one sheet at a time and keeps nothing between them.
public final class PigmentPress: @unchecked Sendable {
    public static let shared = PigmentPress()

    /// A finished sheet and the pixels it was made from, so a name can ask what it lies on.
    public struct Sheet: @unchecked Sendable {
        public let image: CGImage
        private let bytes: Data
        private let width: Int, height: Int

        init?(_ bytes: [UInt8], width: Int, height: Int) {
            let bytes = Data(bytes)
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: bytes as CFData),
                  let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data,
                                      decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
            (self.image, self.bytes, self.width, self.height) = (image, bytes, width, height)
        }

        public var cost: Int { bytes.count }

        /// The dark, middle and light of the paper under `area` (in page widths), as relative luminance.
        public func light(under area: CGRect, on paper: RGB) -> (low: Double, middle: Double, high: Double) {
            let side = Double(width), step = max(1, width / 90)
            let xs = stride(from: max(0, Int(area.minX * side)), to: min(width, Int(area.maxX * side)), by: step)
            let ys = stride(from: max(0, Int(area.minY * side)), to: min(height, Int(area.maxY * side)), by: step)
            var found: [Double] = []
            for y in ys {
                for x in xs {
                    let at = (y * width + x) * 4, clear = 1 - Double(bytes[at + 3]) / 255
                    found.append(RGB(r: Double(bytes[at]) / 255 + paper.r * clear, g: Double(bytes[at + 1]) / 255 + paper.g * clear,
                                     b: Double(bytes[at + 2]) / 255 + paper.b * clear).relativeLuminance)
                }
            }
            guard !found.isEmpty else { return (1, 1, 1) }
            found.sort()
            return (found[found.count * 8 / 100], found[found.count / 2], found[found.count * 92 / 100])
        }
    }

    let device: MTLDevice
    private let queue: MTLCommandQueue, noise: MTLTexture, lattice: MTLBuffer
    private var ready = false
    private let pipelines: [String: MTLRenderPipelineState]
    private let lock = NSLock()
    private static let paint = MTLPixelFormat.rgba16Float, film = MTLPixelFormat.rgba8Unorm

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let library = Self.library(device),
              let page = library.makeFunction(name: "pigmentPage"), let cast = library.makeFunction(name: "pigmentCast") else { return nil }
        var pipelines: [String: MTLRenderPipelineState] = [:]
        for (name, format) in [("Noise", Self.paint), ("Run", Self.paint), ("Blur", Self.paint), ("Dusk", Self.paint), ("DuskPrint", Self.film),
                               ("Swatch", Self.paint), ("SwatchPrint", Self.film), ("Dye", Self.paint), ("Body", Self.paint), ("Film", Self.paint),
                               ("Reach", Self.paint), ("Shade", Self.paint), ("Cloth", Self.film), ("Room", Self.film), ("Lead", Self.film)] {
            let shape = MTLRenderPipelineDescriptor()
            shape.vertexFunction = name == "Shade" ? cast : page
            shape.fragmentFunction = library.makeFunction(name: "pigment" + name)
            shape.colorAttachments[0].pixelFormat = format
            if name == "Shade" {
                shape.colorAttachments[0].isBlendingEnabled = true
                shape.colorAttachments[0].sourceRGBBlendFactor = .destinationColor
                shape.colorAttachments[0].destinationRGBBlendFactor = .zero
            }
            guard let state = try? device.makeRenderPipelineState(descriptor: shape) else { return nil }
            pipelines[name] = state
        }
        let lattice = Self.lattice()
        guard let grid = device.makeBuffer(bytes: lattice, length: lattice.count * 4),
              let noise = Self.texture(device, 512, 512, Self.paint) else { return nil }
        (self.device, self.queue, self.pipelines, self.noise, self.lattice) = (device, queue, pipelines, noise, grid)
    }

    /// The noise every sheet reads. An app on its way to the background may be refused; the next sheet asks again.
    private func prepare() -> Bool {
        if ready { return true }
        guard let command = queue.makeCommandBuffer(), let state = pipelines["Noise"],
              let encoder = command.makeRenderCommandEncoder(descriptor: Self.onto(noise)) else { return false }
        encoder.setRenderPipelineState(state)
        encoder.setFragmentBuffer(lattice, offset: 0, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        ready = command.status == .completed
        return ready
    }

    private static func library(_ device: MTLDevice) -> MTLLibrary? {
        if let library = device.makeDefaultLibrary(), library.functionNames.contains("pigmentPage") { return library }
        #if os(macOS)
        // The gallery and the package tests run outside the app; they compile its shader.
        let file = URL(filePath: #filePath).appending(path: "../../../../../App/Sources/Atelier/Pigment.metal").standardized
        return (try? String(contentsOf: file, encoding: .utf8)).flatMap { try? device.makeLibrary(source: $0, options: nil) }
        #else
        return nil
        #endif
    }

    /// The gradients and the shuffle behind the noise: 256 directions, then 1,024 indices.
    private static func lattice() -> [Float] {
        var draw = PigmentDice(20_261_226)
        let shuffle = (0..<1024).map { _ in Float(Int(draw.next() * 256)) }
        return (0..<256).flatMap { _ -> [Float] in let a = draw.next() * 6.2832; return [Float(cos(a)), Float(sin(a))] } + shuffle
    }

    private static func texture(_ device: MTLDevice, _ width: Int, _ height: Int, _ format: MTLPixelFormat) -> MTLTexture? {
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, width), height: max(1, height), mipmapped: false)
        shape.usage = [.renderTarget, .shaderRead]
        shape.storageMode = format == film ? .shared : .private
        return device.makeTexture(descriptor: shape)
    }

    private static func onto(_ target: MTLTexture, clear: Double? = nil) -> MTLRenderPassDescriptor {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = clear == nil ? .dontCare : .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: clear ?? 1, green: clear ?? 1, blue: clear ?? 1, alpha: 1)
        pass.colorAttachments[0].storeAction = .store
        return pass
    }

    struct Bench {
        fileprivate let press: PigmentPress, command: MTLCommandBuffer
        func texture(_ width: Int, _ height: Int, _ format: MTLPixelFormat = .rgba16Float) -> MTLTexture? {
            PigmentPress.texture(press.device, width, height, format)
        }
        func draw(_ name: String, onto target: MTLTexture, _ values: [[Float]], _ textures: [MTLTexture?]) {
            guard let state = press.pipelines[name], let encoder = command.makeRenderCommandEncoder(descriptor: PigmentPress.onto(target)) else { return }
            encoder.setRenderPipelineState(state)
            for (index, value) in values.enumerated() { encoder.setFragmentBytes(value, length: value.count * 4, index: index) }
            for (index, texture) in textures.enumerated() { encoder.setFragmentTexture(texture, index: index) }
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        func blur(_ source: MTLTexture, through middle: MTLTexture, onto target: MTLTexture, sigma: Float, step: Float = 1) {
            draw("Blur", onto: middle, [[step / Float(source.width), 0, sigma]], [source])
            draw("Blur", onto: target, [[0, step / Float(source.height), sigma]], [middle])
        }
    }

    func work(width: Int, height: Int, _ body: (Bench, MTLTexture) -> Bool) -> Sheet? {
        lock.lock()
        defer { lock.unlock() }
        guard prepare(), let command = queue.makeCommandBuffer(), let target = Self.texture(device, width, height, Self.film),
              body(Bench(press: self, command: command), target) else { return nil }
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        target.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return Sheet(bytes, width: width, height: height)
    }

    // MARK: Wet pages

    public enum Wash: Sendable { case dusk(flow: Float), swatch(spare: Float) }

    /// `page` is the shader's own struct, field for field; its first number is the painted height in page widths and its sixth the sheet's.
    /// On a dark board the paint needs a `ground` to show on.
    public func wash(_ kind: Wash, _ page: [Float], ground: RGB? = nil, width: Int) -> Sheet? {
        var wide: Float = 1
        if case .swatch(let spare) = kind { wide += 2 * spare }
        let tall = Float(page[0]), base = min(720, Int(Double(width) * 0.62)), w = Int(Float(base) * wide), h = Int(Float(base) * tall)
        return work(width: Int(Float(width) * wide), height: Int(Float(width) * page[5])) { bench, target in
            guard let a = bench.texture(w, h), let b = bench.texture(w, h), let c = bench.texture(w, h) else { return false }
            let name: String, runs: Int, run: [Float], spread: Float
            switch kind {
            case .dusk(let flow): (name, runs, run, spread) = ("Dusk", 26, [1 / Float(w), 1 / Float(h), flow, 0.62, 0.26, wide], 1.5)
            case .swatch: (name, runs, run, spread) = ("Swatch", 24, [1 / Float(w), 1 / Float(h), 0.0013, 0.5, 0.42, wide], 1.7)
            }
            bench.draw(name, onto: a, [page], [noise])
            var (now, next) = (a, b)
            for _ in 0..<runs {
                bench.draw("Run", onto: next, [Array(page.prefix(88)), run], [noise, now])
                (now, next) = (next, now)
            }
            bench.blur(now, through: c, onto: next, sigma: 2.65, step: spread)
            let under: [Float] = ground.map { [Float($0.r), Float($0.g), Float($0.b), 1] } ?? [1, 1, 1, 0]
            bench.draw(name + "Print", onto: target, [page, under], [noise, now, next])
            return true
        }
    }

    // MARK: Long shadows

    public struct Shadow: Sendable {
        let key: String?, colors: [RGB], shade: [Float]
        /// `shade` is `Shade` in the shader.
        public init(key: String?, colors: [RGB], shade: [Float]) { (self.key, self.colors, self.shade) = (key, colors, shade) }
    }

    public func shadows(_ drinks: [Shadow], width: Int, height tall: Double) -> Sheet? {
        let height = Int(Double(width) * tall)
        return work(width: width, height: height) { bench, target in
            guard let light = bench.texture(width, height) else { return false }
            // The glasses are worked on one after the other, on the same scratch paper.
            let pages = (0..<8).compactMap { _ in bench.texture(Self.side, Self.side) }
            let films = drinks.map { film($0, on: bench, pages) }
            guard let encoder = bench.command.makeRenderCommandEncoder(descriptor: Self.onto(light, clear: 1)), let state = pipelines["Shade"] else { return false }
            encoder.setRenderPipelineState(state)
            for (drink, film) in zip(drinks, films) {
                guard let film else { continue }
                encoder.setVertexBytes(drink.shade, length: drink.shade.count * 4, index: 0)
                encoder.setFragmentBytes(drink.shade, length: drink.shade.count * 4, index: 0)
                encoder.setFragmentTexture(film.dye, index: 0)
                encoder.setFragmentTexture(film.reach, index: 1)
                encoder.setFragmentTexture(film.lens, index: 2)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
            encoder.endEncoding()
            bench.draw("Cloth", onto: target, [[Float(tall)]], [light])
            return true
        }
    }

    private static let side = 256

    /// What one glass does to the light: its colour, how far its edge reaches, and how wide the drink is at every height.
    private func film(_ drink: Shadow, on bench: Bench, _ pages: [MTLTexture]) -> (dye: MTLTexture, reach: MTLTexture, lens: MTLTexture)? {
        let n = Self.side
        guard let plate = picture(drink), let cut = Self.cutout(drink.key), let mask = upload(cut.mask, n, n), let lens = upload(cut.lens, 1, n) else { return nil }
        guard pages.count == 8, let dye = bench.texture(n, n), let reach = bench.texture(n, n), let base = drink.colors.first else { return nil }
        bench.draw("Dye", onto: pages[0], [], [plate, mask])
        for (index, sigma) in [Float(5), 14, 36].enumerated() { bench.blur(pages[0], through: pages[1], onto: pages[2 + index], sigma: sigma) }
        bench.draw("Body", onto: pages[0], [], [nil, mask])
        bench.blur(pages[0], through: pages[1], onto: pages[5], sigma: 2.6)
        bench.draw("Film", onto: dye, [[Float(base.r), Float(base.g), Float(base.b)]], [pages[2], pages[3], pages[4], pages[5]])
        for (index, sigma) in [Float(1.5), 6, 13].enumerated() { bench.blur(pages[0], through: pages[1], onto: pages[5 + index], sigma: sigma) }
        bench.draw("Reach", onto: reach, [], [pages[5], pages[6], pages[7]])
        return (dye, reach, lens)
    }

    func upload(_ bytes: [UInt8], _ width: Int, _ height: Int) -> MTLTexture? {
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        guard let texture = device.makeTexture(descriptor: shape) else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes, bytesPerRow: width * 4)
        return texture
    }

    private static func pixels(_ image: CGImage, _ n: Int) -> [UInt8]? {
        var bytes = [UInt8](repeating: 255, count: n * n * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let page = CGContext(data: buffer.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: space,
                                       bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            page.interpolationQuality = .high
            page.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        return drawn ? bytes : nil
    }

    private func picture(_ drink: Shadow) -> MTLTexture? {
        let n = Self.side
        if let key = drink.key, let art = CoastArt.master(key), let bytes = Self.pixels(art, n) { return upload(bytes, n, n) }
        guard let low = drink.colors.first, let high = drink.colors.last else { return nil }
        var bytes = [UInt8](repeating: 255, count: n * n * 4)
        for y in 0..<n {
            let c = high.mix(low, min(1, max(0, Double(y) / Double(n) * 2 - 0.6)))
            let row = [UInt8(c.r * 255), UInt8(c.g * 255), UInt8(c.b * 255)]
            for x in 0..<n { for k in 0..<3 { bytes[(y * n + x) * 4 + k] = row[k] } }
        }
        return upload(bytes, n, n)
    }

    /// Object, drink and garnish as three masks; and the half width of the drink row by row, with the rim beside it. A glass nobody painted gets a plain tumbler's.
    private static func cutout(_ key: String?) -> (mask: [UInt8], lens: [UInt8])? {
        let n = side, box = PlateBox.of(key), cut = key.flatMap { PaintCut.all[$0] }
        var mask = [UInt8](repeating: 0, count: n * n * 4)
        if let key, cut != nil {
            guard let url = Bundle.drinkArt.url(forResource: key, withExtension: "webp", subdirectory: "Coast/pour"),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  let bytes = pixels(image, n) else { return nil }
            mask = bytes
        }
        var liquid = [Double](repeating: 0, count: n), object = liquid
        mask.withUnsafeMutableBufferPointer { m in
            for y in 0..<n {
                let row = (Double(y) + 0.5) / Double(n), inside = row > box.surface && row < box.floor
                let half = inside ? cut.map { $0.halfWidth(at: row * 100) / 100 } ?? 0.17 : 0, middle = cut.map { $0.middle(at: row * 100) / 100 } ?? box.cx
                liquid[y] = half
                var first = n, last = -1
                for x in 0..<n {
                    let at = (y * n + x) * 4, column = (Double(x) + 0.5) / Double(n)
                    if cut == nil { m[at] = row > box.top && row < box.foot && abs(column - box.cx) < 0.19 ? 255 : 0 }
                    m[at + 1] = abs(column - middle) < half ? 255 : 0
                    if m[at] > 110 { first = min(first, x); last = x }
                }
                object[y] = last > first ? Double(last - first) / 2 / Double(n) : 0
            }
        }
        let widest = liquid.max() ?? 0
        func even(_ row: [Double], _ reach: Int, _ times: Int) -> [Double] {
            (0..<times).reduce(row) { row, _ in
                row.indices.map { y in (-reach...reach).reduce(0) { $0 + row[min(n - 1, max(0, y + $1))] } / Double(2 * reach + 1) }
            }
        }
        let on = even(liquid.map { $0 > 0.02 ? 1 : 0 }, 4, 3)
        let half = even(zip(liquid, object).map { max($0, min($1, widest * 1.06)) }, 3, 2)
        // Where the rim is, which is as wide as the drink ever gets, and how wide that is.
        let rim = object.firstIndex { $0 > widest * 0.93 } ?? 0
        let lens = (0..<n).flatMap { [UInt8(min(1, half[$0] / 0.45) * 255), UInt8(on[$0] * 255), UInt8(rim * 255 / n), UInt8(min(1, widest / 0.45) * 255)] }
        return (mask, lens)
    }

    // MARK: The room of a group portrait

    public struct Seat: Sendable {
        public let key: String?, x: Double, foot: Double, side: Double, stem: Bool, back: Bool
        public init(key: String?, x: Double, foot: Double, side: Double, stem: Bool, back: Bool) {
            (self.key, self.x, self.foot, self.side, self.stem, self.back) = (key, x, foot, side, stem, back)
        }
    }

    /// `page` is `Room` in the shader; `sun` is how far a shadow leans and how long it is, in heights of its glass.
    public static func pictures(_ seats: [Seat], small: Bool = false) -> [CGImage?] { seats.map { $0.key.flatMap { MenuPlate.print($0, clipped: true, small: small) } } }

    public func room(_ page: [Float], seats: [Seat], pictures: [CGImage?], sun: CGSize, width: Int) -> Sheet? {
        let height = Int(Float(width) * page[0]), w = width / 2, h = height / 2
        guard let cast = Self.shadows(seats, pictures, sun: sun, w, h), let paper = upload(cast, w, h) else { return nil }
        return work(width: width, height: height) { bench, target in
            guard let a = bench.texture(w, h), let b = bench.texture(w, h) else { return false }
            bench.blur(paper, through: a, onto: b, sigma: max(1, Float(w) * 0.0034))
            bench.draw("Room", onto: target, [page], [noise, b])
            return true
        }
    }

    /// Each glass, laid over on the table in its own colours.
    private static func shadows(_ seats: [Seat], _ pictures: [CGImage?], sun: CGSize, _ w: Int, _ h: Int) -> [UInt8]? {
        var bytes = [UInt8](repeating: 255, count: w * h * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let page = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let fade = CGGradient(colorSpace: space, colorComponents: [0, 0, 0, 1, 0, 0, 0, 0.8, 0, 0, 0, 0.2], locations: [0, 0.45, 1], count: 3),
                  let dark = CGGradient(colorSpace: space, colorComponents: [0.20, 0.23, 0.22, 0.62, 0.27, 0.30, 0.28, 0.34, 0.35, 0.38, 0.35, 0],
                                        locations: [0, 0.55, 1], count: 3) else { return false }
            page.translateBy(x: 0, y: CGFloat(h))
            page.scaleBy(x: 1, y: -1)
            let unit = CGFloat(w)
            for (seat, picture) in zip(seats, pictures) {
                let box = PlateBox.of(seat.key), k = seat.side * unit, x = seat.x * unit, foot = seat.foot * unit, dim = seat.back ? 0.7 : 1
                if let picture {
                    for (tinted, strength) in [(false, 0.36), (true, 0.82)] {
                        page.saveGState()
                        page.setBlendMode(.multiply)
                        page.setAlpha(strength * dim)
                        page.beginTransparencyLayer(auxiliaryInfo: nil)
                        page.saveGState()
                        page.concatenate(CGAffineTransform(a: k, b: 0, c: -k * sun.width, d: -k * sun.height,
                                                           tx: x - box.cx * k + box.foot * k * sun.width, ty: foot + box.foot * k * sun.height - 0.015 * k))
                        page.translateBy(x: 0, y: 1)
                        page.scaleBy(x: 1, y: -1)
                        page.draw(picture, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                        page.restoreGState()
                        if !tinted {
                            page.setBlendMode(.sourceIn)
                            page.setFillColor(red: 0.50, green: 0.55, blue: 0.53, alpha: 1)
                            page.fill(CGRect(x: 0, y: 0, width: w, height: h))
                        }
                        page.setBlendMode(.destinationIn)
                        page.drawLinearGradient(fade, start: CGPoint(x: 0, y: foot), end: CGPoint(x: 0, y: foot + (box.foot - box.top) * k * sun.height),
                                                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                        page.endTransparencyLayer()
                        page.restoreGState()
                    }
                }
                let breadth = (box.right - box.left) * k, reach = seat.stem ? 0.40 : 0.56
                page.saveGState()
                page.setBlendMode(.multiply)
                page.translateBy(x: x, y: foot - breadth * reach * (seat.stem ? 0.10 : 0.13))
                page.scaleBy(x: breadth * reach * 1.13, y: breadth * reach * 0.30)
                page.drawRadialGradient(dark, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
                page.restoreGState()
            }
            return true
        }
        return drawn ? bytes : nil
    }
}

/// The same draws on every device and platform.
public struct PigmentDice: Sendable {
    private var a: UInt32
    public init(_ seed: Int) { a = UInt32(truncatingIfNeeded: seed) &* 2_654_435_761 }
    public mutating func next() -> Double {
        a = a &+ 0x6D2B_79F5
        var t = (a ^ a >> 15) &* (1 | a)
        t = (t &+ ((t ^ t >> 7) &* (61 | t))) ^ t
        return Double(t ^ t >> 14) / 4_294_967_296
    }
}

extension RGB {
    private static func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    private static func display(_ v: Double) -> Double { v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055 }
    public var relativeLuminance: Double { 0.2126 * Self.linear(r) + 0.7152 * Self.linear(g) + 0.0722 * Self.linear(b) }

    /// Close to OKLab: lightness, green to red, blue to yellow. Blue weighs 0.0815 in the first sum where OKLab has 0.0515.
    /// The painted menus of both platforms were tuned with it, and it decides which drink becomes the sea: change it on both or not at all.
    public var lab: SIMD3<Double> {
        let (r, g, b) = (Self.linear(r), Self.linear(g), Self.linear(b))
        let l = cbrt(0.4122 * r + 0.5363 * g + 0.0815 * b), m = cbrt(0.2119 * r + 0.6807 * g + 0.1074 * b), s = cbrt(0.0883 * r + 0.2817 * g + 0.63 * b)
        return [0.2105 * l + 0.7936 * m - 0.0041 * s, 1.978 * l - 2.4286 * m + 0.4506 * s, 0.0259 * l + 0.7828 * m - 0.8087 * s]
    }

    /// OKLab with its own weight for blue, 0.0515. `lab` has 0.0815 there on purpose, which moves the hue of a pale drink by up to
    /// sixty degrees and turns pale greens to gold after a few steps. `init(lab:)` goes back from this one.
    public var oklab: SIMD3<Double> {
        let (r, g, b) = (Self.linear(r), Self.linear(g), Self.linear(b))
        let l = cbrt(0.4122 * r + 0.5363 * g + 0.0515 * b), m = cbrt(0.2119 * r + 0.6807 * g + 0.1074 * b), s = cbrt(0.0883 * r + 0.2817 * g + 0.63 * b)
        return [0.2105 * l + 0.7936 * m - 0.0041 * s, 1.978 * l - 2.4286 * m + 0.4506 * s, 0.0259 * l + 0.7828 * m - 0.8087 * s]
    }

    public init(lab c: SIMD3<Double>) {
        let l = pow(c.x + 0.3963 * c.y + 0.2158 * c.z, 3), m = pow(c.x - 0.1056 * c.y - 0.0639 * c.z, 3), s = pow(c.x - 0.0895 * c.y - 1.2915 * c.z, 3)
        func out(_ v: Double) -> Double { Self.display(min(1, max(0.0005, v))) }
        self.init(r: out(4.0767 * l - 3.3077 * m + 0.231 * s), g: out(-1.2685 * l + 2.6098 * m - 0.3413 * s), b: out(-0.0042 * l - 0.7034 * m + 1.7076 * s))
    }
}
