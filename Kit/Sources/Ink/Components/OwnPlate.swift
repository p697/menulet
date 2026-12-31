import Accelerate
import Catalog
import CoreGraphics
import Foundation
import ImageIO
import Synchronization

/// The picture of a drink nobody painted: somebody's own recipe, or a catalog drink they changed. Glass, ice and fruit are
/// lifted from the finished plates (`scripts/animation/own-plates/make.py`), the colours are the recipe's. What comes out is
/// what a finished plate is: ink on white paper, the cut it is lifted with, and where everything lies in it.
struct OwnPlate: @unchecked Sendable {
    let image: CGImage
    /// Red the object, green how far inside the wall, blue what lies on or in it, as in `Coast/pour`.
    let matte: CGImage
    /// The ice and foam standing out of the drink, white on black.
    let heap: CGImage?
    let cut: PaintCut

    // MARK: Names

    /// Every picture in the app is asked for by name. This is the name of a drink that has none of its own.
    static func key(_ spec: DrinkSpec) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        func add(_ text: String) { for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }; hash = (hash ^ 31) &* 1_099_511_628_211 }
        let look = spec.look
        for part in [spec.glass.rawValue, spec.ice.rawValue, look.colors.joined(separator: ","), spec.garnish.map(\.rawValue).joined(separator: ","),
                     (look.garnishSides ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key)\($0.value)" }.joined(separator: ","),
                     "\(look.layered) \(look.opacity) \(look.foam) \(look.bubbles) \(look.fill) \(look.foamRise) \(look.straw) \(look.muddled ?? false) \(spec.seed)"] { add(part) }
        let key = "own-" + String(hash, radix: 36)
        names.withLock { $0[key] = spec }
        return key
    }
    private static let names = Mutex<[String: DrinkSpec]>([:])
    static func spec(_ key: String) -> DrinkSpec? { key.hasPrefix("own-") ? names.withLock { $0[key] } : nil }

    /// The last few, whole. Pages keep what they make of them.
    private static let shelf = Mutex<[(key: String, plate: OwnPlate)]>([])
    static func of(_ key: String) -> OwnPlate? {
        guard let spec = spec(key) else { return nil }
        if let found = shelf.withLock({ $0.first { $0.key == key }?.plate }) { return found }
        guard let plate = paint(spec) else { return nil }
        shelf.withLock { kept in
            kept.removeAll { $0.key == key }
            kept.append((key, plate))
            if kept.count > 4 { kept.removeFirst() }
        }
        return plate
    }
    /// A quarter of the picture's pixels, for the row of a list.
    static func small(_ key: String) -> CGImage? {
        spec(key).flatMap { paint($0, side: NightPrint.smallSide)?.image }
    }
    /// Where it stands, without painting it.
    static func cut(_ key: String) -> PaintCut? {
        guard let spec = spec(key) else { return nil }
        if let found = shelf.withLock({ $0.first { $0.key == key }?.plate.cut }) { return found }
        return Stand(spec)?.cut
    }

    /// Whether foam or ice stands so high that nothing is seen through the glass above the drink.
    static func isBrimming(_ key: String) -> Bool {
        guard let spec = spec(key) else { return false }
        return spec.look.foamRise > 0
    }

    /// The ice and foam standing out of the drink, white on black: on white paper nothing tells them from empty glass.
    static func heap(_ key: String) -> CGImage? { of(key)?.heap }

    // MARK: What it is made of

    private struct Parts: Decodable {
        struct Glass: Decodable { let rim: [Double], profile: [[Double]], box: [Double], across: Double, solid: Int? }
        enum Seat: String, Decodable { case wall, drink, across, whole, heap, dust, within }
        struct Fruit: Decodable { let box: [Double], unit: [Double], sits: Seat, at: [Double]? }
        let glasses: [String: Glass], ice: [String: [Double]], fruit: [String: Fruit]
        /// Where each lump lies, by the half width of the surface: x, y, half its edge, and how it is turned.
        let lumps: [String: [[Double]]]
        static let all: Parts? = Bundle.drinkArt.url(forResource: "own", withExtension: "json", subdirectory: "Coast")
            .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(Parts.self, from: $0) }
    }

    private static func art(_ name: String) -> CGImage? {
        Bundle.drinkArt.url(forResource: name, withExtension: "webp", subdirectory: "Coast/own").flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }
            .flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    /// One thing taken from a plate, in memory: its ink; how much paint lies on it; and side by side, half as large, where the drink
    /// can be and where the thing itself is.
    private final class Film: @unchecked Sendable {
        /// The size of the ink.
        let w: Int, h: Int
        private struct Sheet { let page: CGContext, bytes: UnsafePointer<UInt8>, row: Int, w: Int, h: Int, share: Float }
        private let sheets: [Sheet]

        /// The files are read side by side: that is most of the time a drink takes.
        init?(_ name: String) {
            struct Page: @unchecked Sendable { let context: CGContext }
            let pages = Mutex<[Int: Page]>([:])
            DispatchQueue.concurrentPerform(iterations: 3) { k in
                guard let image = art(name + ["", "-t", "-m"][k]), let page = canvas(image.width, image.height) else { return }
                page.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                let done = Page(context: page)
                pages.withLock { $0[k] = done }
            }
            let read = pages.withLock { $0 }
            guard let ink = read[0]?.context, let paint = read[1]?.context, let masks = read[2]?.context else { return nil }
            (w, h) = (ink.width, ink.height)
            func sheet(_ page: CGContext, _ x: Int, _ w: Int) -> Sheet? {
                page.data.map { Sheet(page: page, bytes: UnsafePointer($0.assumingMemoryBound(to: UInt8.self)) + x * 4, row: page.bytesPerRow, w: w, h: page.height, share: Float(w) / Float(ink.width)) }
            }
            sheets = [sheet(ink, 0, ink.width), sheet(paint, 0, paint.width), sheet(masks, 0, masks.width / 2), sheet(masks, masks.width / 2, masks.width / 2)].compactMap(\.self)
            guard sheets.count == 4 else { return nil }
        }
        /// One channel at height `y`, at each place in `xs`, between its pixels.
        func read(_ channel: Int, _ sheet: Int, _ xs: Row, _ y: Float, _ out: Row, _ desk: Desk) {
            let from = sheets[sheet], y = min(Float(from.h) - 1.001, max(0, y * from.share)), j = Int(y), count = vDSP_Length(from.w), n = vDSP_Length(desk.n)
            let p = from.bytes + j * from.row + channel, above = desk[0], below = desk[1], places = desk[2]
            vDSP_vfltu8(p, 4, above, 1, count)
            vDSP_vfltu8(p + from.row, 4, below, 1, count)
            var part = (y - Float(j)), least: Float = 0, most = Float(from.w) - 1.01, share: Float = 1 / 255, size = from.share
            vDSP_vintb(above, 1, below, 1, &part, above, 1, count)
            vDSP_vsmul(above, 1, &share, above, 1, count)
            vDSP_vsmul(xs, 1, &size, places, 1, n)
            vDSP_vclip(places, 1, &least, &most, places, 1, n)
            vDSP_vlint(above, places, 1, out, 1, n, count)
        }
        /// The same for a single place.
        func at(_ x: Float, _ y: Float, _ sheet: Int) -> SIMD4<Float> {
            let from = sheets[sheet], x = min(Float(from.w) - 1.001, max(0, x * from.share)), y = min(Float(from.h) - 1.001, max(0, y * from.share))
            let i = Int(x), j = Int(y), u = x - Float(i), v = y - Float(j), row = from.row, p = from.bytes + j * row + i * 4
            func pixel(_ p: UnsafePointer<UInt8>) -> SIMD4<Float> { SIMD4(Float(p[0]), Float(p[1]), Float(p[2]), Float(p[3])) }
            let above = pixel(p) * (1 - u) + pixel(p + 4) * u, below = pixel(p + row) * (1 - u) + pixel(p + row + 4) * u
            return (above * (1 - v) + below * v) / 255
        }
    }

    private typealias Row = UnsafeMutablePointer<Float>

    /// Rows of numbers to work on, one desk to a thread. Everything is done a row at a time by Accelerate, so that a build for debugging paints as fast.
    private final class Desk {
        let n: Int
        private let rows: Row, wide: Int
        init(_ n: Int, _ wide: Int, rows count: Int) {
            (self.n, self.wide) = (n, max(n, wide) + 4)
            rows = .allocate(capacity: self.wide * count)
            rows.initialize(repeating: 0, count: self.wide * count)
        }
        deinit { rows.deallocate() }
        subscript(_ i: Int) -> Row { rows + i * wide }
        private var size: vDSP_Length { vDSP_Length(n) }

        func fill(_ a: Row, _ v: Float) { var v = v; vDSP_vfill(&v, a, 1, size) }
        func ramp(_ a: Row, _ from: Float, _ step: Float) { var from = from, step = step; vDSP_vramp(&from, &step, a, 1, size) }
        /// a × k + b
        func scale(_ a: Row, _ k: Float, _ b: Float, _ out: Row) { var k = k, b = b; vDSP_vsmsa(a, 1, &k, &b, out, 1, size) }
        func clip(_ a: Row, _ low: Float = 0, _ high: Float = 1) { var low = low, high = high; vDSP_vclip(a, 1, &low, &high, a, 1, size) }
        func times(_ a: Row, _ b: Row, _ out: Row) { vDSP_vmul(a, 1, b, 1, out, 1, size) }
        func most(_ a: Row, _ b: Row, _ out: Row) { vDSP_vmax(a, 1, b, 1, out, 1, size) }
        /// `a` goes over to `b` by as much as `w` says.
        func mix(_ a: Row, _ b: Row, _ w: Row) { let d = self[3]; vDSP_vsub(a, 1, b, 1, d, 1, size); vDSP_vma(d, 1, w, 1, a, 1, a, 1, size) }
        func mix(_ a: Row, _ b: Float, _ w: Row) { let d = self[3]; scale(a, -1, b, d); vDSP_vma(d, 1, w, 1, a, 1, a, 1, size) }
        /// 0 below `from`, 1 above `to`, and round at both ends.
        func step(_ a: Row, _ from: Float, _ to: Float, _ out: Row) {
            let d = self[3]
            scale(a, 1 / (to - from), -from / (to - from), out)
            clip(out)
            scale(out, -2, 3, d)
            times(out, out, out)
            times(out, d, out)
        }
        /// Adds `k` × `w`.
        func add(_ a: Row, _ w: Row, _ k: Float) { var k = k; vDSP_vsma(w, 1, &k, a, 1, a, 1, size) }
        /// `ink` seen through `depth` of `paint`, as bytes.
        func dry(_ ink: Row, _ depth: Row, _ paint: Row, _ out: UnsafeMutablePointer<UInt8>) {
            let d = self[3]
            var count = Int32(n), full: Float = 255
            vDSP_vneg(depth, 1, d, 1, size)
            times(d, paint, d)
            vvexpf(d, d, &count)
            times(d, ink, d)
            vDSP_vsmul(d, 1, &full, d, 1, size)
            clip(d, 0, 255)
            vDSP_vfixru8(d, 1, out, 4, size)
        }
    }

    // MARK: Where it stands

    private struct Piece { let name: String, fruit: Parts.Fruit, x: Double, y: Double, sx: Double, sy: Double, flipped: Bool, behind: Bool }

    /// The glass on its page. A tall garnish moves it back a little, as in the finished plates.
    private struct Stand {
        let glass: Parts.Glass, solid: Bool, pieces: [Piece]
        /// How far the drink stays below the painted line, and the drink from there down.
        let lower: Double, profile: [[Double]]
        let scale: Double, shift: Double, foot: Double, cut: PaintCut

        init?(_ spec: DrinkSpec) {
            guard let parts = Parts.all, let glass = parts.glasses[spec.glass.rawValue], let first = glass.profile.first, let last = glass.profile.last else { return nil }
            self.glass = glass
            solid = glass.solid == 1
            // Most glasses are painted about four fifths full. Only a really short pour is drawn lower, and foam that stands over the rim is carried up to it.
            let lower = solid ? 0 : spec.look.foamRise > 0 ? min(0, glass.rim[1] + glass.rim[3] + 2 - first[0]) : (last[0] - first[0]) * min(0.7, max(0, 0.66 - spec.look.fill))
            func measure(_ column: Int, _ row: Double) -> Double {
                for (a, b) in zip(glass.profile, glass.profile.dropFirst()) where row <= b[0] { return a[column] + (b[column] - a[column]) * max(0, (row - a[0]) / max(0.001, b[0] - a[0])) }
                return last[column]
            }
            self.lower = lower
            let level = first[0] + lower
            let profile = (0...12).map { k -> [Double] in let row = level + (last[0] - level) * Double(k) / 12; return [row] + (1...3).map { measure($0, row) } }
            self.profile = profile
            let surface = profile[0], rim = glass.rim, unit = 2 * rim[2] / glass.across

            var names = spec.garnish.map(\.rawValue)
            if spec.look.straw { names.insert("straw", at: 0) }
            if spec.look.muddled == true, !solid { names.insert("leaves", at: 0) }
            if spec.look.foamRise > 0 { names.insert("crown", at: 0) }
            if spec.ice == .hot { names.insert("steam", at: 0) }
            var left = false, right = false, spread = 0
            var pieces: [Piece] = []
            for name in names {
                guard let fruit = parts.fruit[name] else { continue }
                var side = 1.0
                if let garnish = Garnish(rawValue: name) {
                    if garnish.canPlaceByHand {
                        side = Double(garnish.rimSide(preferred: spec.look.garnishSides?[name] ?? (left || right || fruit.sits != .wall ? 0 : 1), hasLeft: left, hasRight: right))
                    } else if fruit.sits == .wall { side = right ? -1 : 1 }
                    if fruit.sits == .wall || garnish.canPlaceByHand { if side < 0 { left = true } else { right = true } }
                }
                let k = min(1.22, max(0.74, unit / fruit.unit[0]))
                var (x, y, sx, sy) = (rim[0] + side * rim[2], rim[1], k, k)
                switch fruit.sits {
                case .wall: break
                case .across: (x, y) = (rim[0] + (fruit.at?[0] ?? 0) * rim[2], rim[1] + (fruit.at?[1] ?? 0) * rim[3])
                case .drink:
                    // Ice and cream carry what is laid on them.
                    let raised = spec.look.foamRise > 0 ? rim[2] * 0.9 : spec.ice == .crushed ? surface[1] * 0.16 : 0, at = fruit.at ?? [0, 0]
                    let along = names.count > 1 && Garnish(rawValue: name)?.canPlaceByHand == true ? max(0.42, abs(at[0])) * side : at[0] * (spread > 0 && abs(at[0]) < 0.2 ? -1 : 1)
                    (x, y) = (surface[2] + along * surface[1], surface[0] + at[1] * surface[1] * surface[3] - raised)
                    side = along < 0 && abs(along) >= 0.3 ? -1 : 1
                    spread += 1
                case .whole: (x, y, sx, sy, side) = (rim[0], rim[1], rim[2] / fruit.unit[0], rim[3] / fruit.unit[1], 1)
                case .heap: (x, y, sx, sy) = (rim[0], rim[1] + rim[3] * 0.7, rim[2] / fruit.unit[0] * 1.08, rim[2] / fruit.unit[0])
                case .dust: (x, y, sx, sy) = (surface[2], surface[0], surface[1] / fruit.unit[0], surface[1] * surface[3] / fruit.unit[1])
                case .within: (x, y, sx, sy) = (surface[2], surface[0], surface[1] / fruit.unit[0], (last[0] - surface[0]) / 62)
                }
                if name == "saltRim" || name == "sugarRim" { sy = min(1.5, max(0.7, sy)) }
                pieces.append(Piece(name: name, fruit: fruit, x: x, y: y, sx: sx, sy: sy, flipped: side < 0, behind: fruit.sits == .drink || fruit.sits == .within || fruit.sits == .dust))
            }
            // What stands in the drink is behind what hangs on the wall.
            self.pieces = pieces.enumerated().sorted { ($0.element.behind ? 0 : 1, $0.offset) < ($1.element.behind ? 0 : 1, $1.offset) }.map(\.element)

            var box = glass.box
            for piece in pieces {
                var b = piece.fruit.box
                // The end of the steam is gone before the paper is.
                if piece.name == "steam" { b[1] *= 0.5 }
                let x = piece.flipped ? -b[0] - b[2] : b[0]
                box = [min(box[0], piece.x + x * piece.sx), min(box[1], piece.y + b[1] * piece.sy), max(box[2], piece.x + (x + b[2]) * piece.sx), box[3]]
            }
            foot = box[3]
            scale = min(1, (foot - 3.5) / (foot - box[1]), 93 / (box[2] - box[0]))
            let (l, r) = ((box[0] - 50) * scale + 50, (box[2] - 50) * scale + 50), k = scale, foot = foot
            shift = l < 3.5 ? 3.5 - l : r > 96.5 ? 96.5 - r : 0
            let shift = shift
            func across(_ x: Double) -> Double { (x - 50) * k + 50 + shift }
            func down(_ y: Double) -> Double { foot + (y - foot) * k }
            cut = PaintCut(cx: across(surface[2]), foot: foot, top: down(box[1]), left: across(box[0]), right: across(box[2]), profile: profile.map { [down($0[0]), $0[1] * k, across($0[2]), $0[3]] })
        }
    }

    // MARK: Colour

    /// A swatch as the book paints it: clearer than the hex a recipe keeps.
    private static func pigment(_ hex: String) -> SIMD4<Float> {
        let c = RGB(hex: hex), high = max(c.r, c.g, c.b), low = min(c.r, c.g, c.b), chroma = high > 0 ? (high - low) / high : 0
        let ease = min(1, chroma / 0.22), full = pow(chroma, 0.88) * ease + chroma * (1 - ease), light = pow(high, 0.6)
        func channel(_ v: Double) -> Float {
            let away = high > low ? (high - v) / (high - low) : 0, taken: Double = -log(max(0.012, light * (1 - full * away)))
            return Float(taken)
        }
        return SIMD4(channel(c.r), channel(c.g), channel(c.b), 0)
    }

    @inline(__always) private static func step(_ x: Float, _ a: Float, _ b: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
    private static let cream = SIMD4<Float>(0.015, 0.051, 0.122, 0) / 0.2

    private static func ice(_ spec: DrinkSpec) -> String? {
        let tall = [.highball, .collins, .flute, .hurricane].contains(spec.glass), bowl = [.coupe, .martini, .nickAndNora, .margarita].contains(spec.glass)
        return switch spec.ice {
        case .none, .hot: nil
        case .cubes: tall ? "cubesTall" : bowl ? "cubesBowl" : "cubes"
        case .bigCube: "bigCube"
        case .sphere: "sphere"
        case .crushed: tall ? "crushedTall" : "crushed"
        }
    }

    /// Where everything lies in it, for the glass to be filled up to the picture.
    static func rest(_ key: String) -> PaintRest? {
        guard let spec = spec(key), let stand = Stand(spec) else { return nil }
        let colours = (spec.look.colors.isEmpty ? ["#E2C79A"] : spec.look.colors).map(pigment), last = colours.count - 1, top = colours[last], layered = spec.look.layered && last > 0
        func hex(_ taken: SIMD4<Float>) -> String { (0..<3).map { String(format: "%02X", Int((exp(-taken[$0]) * 250).rounded())) }.joined() }
        let rows = (0..<16).map { row -> String in
            let up = 1 - (Float(row) + 0.5) / 16, at = up * Float(last), i = min(last, Int(at))
            return hex(stand.solid ? top : layered ? colours[min(last, Int(up * Float(last + 1)))] : colours[i] + (colours[min(last, i + 1)] - colours[i]) * (at - Float(i)))
        }
        let surface = stand.profile[0], k = stand.scale, rim = stand.glass.rim
        func across(_ x: Double) -> Double { ((x - 50) * k + 50 + stand.shift) / 100 }
        func down(_ y: Double) -> Double { (stand.foot + (y - stand.foot) * k) / 100 }
        let lumps = stand.solid ? [] : (ice(spec).flatMap { Parts.all?.lumps[$0] } ?? []).map { lump -> [Double] in
            let x = across(surface[2] + lump[0] * surface[1]), y = down(surface[0] + lump[1] * surface[1]), half: Double = lump[2] * surface[1] * k / 100
            return [x, y, half] + lump.dropFirst(3)
        }
        let laid = stand.pieces.filter { !["steam", "crown", "leaves", "nutmeg", "saltRim", "sugarRim"].contains($0.name) }.map { piece -> [Double] in
            let b = piece.fruit.box, x = piece.x + (piece.flipped ? -b[0] - b[2] : b[0]) * piece.sx, y = piece.y + b[1] * piece.sy
            return [max(0, across(x)), max(0, down(y)), min(1, across(x + b[2] * piece.sx)), min(1, down(y + b[3] * piece.sy))]
        }
        return PaintRest(rim: [across(rim[0]), down(rim[1]), rim[2] * k / 100, rim[3] * k / 100], rows: rows.joined(), lid: spec.look.foam || spec.look.foamRise > 0 ? hex(top * 0.12 + cream * 0.4) : hex(top * 0.62),
                         lumps: lumps, fruit: laid, isOpaque: stand.solid, hasCrust: stand.pieces.contains { $0.name == "saltRim" || $0.name == "sugarRim" })
    }

    private struct Paper: @unchecked Sendable { let ink, heap: UnsafeMutablePointer<UInt8> }

    static func paint(_ spec: DrinkSpec, side n: Int = 840) -> OwnPlate? {
        guard let stand = Stand(spec), let glass = Film(spec.glass.rawValue), let page = canvas(n), let fruit = canvas(270),
              let ink = page.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        guard let heaped = canvas(270), let heap = heaped.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        heaped.setFillColor(gray: 0, alpha: 1)
        heaped.fill(CGRect(x: 0, y: 0, width: 270, height: 270))
        lay(glass, spec, stand, Paper(ink: ink, heap: heap), n)
        if spec.look.bubbles, !stand.solid { for bead in beads(stand, seed: spec.seed) { bead.draw(on: page, stand, n) } }
        for piece in stand.pieces { put(piece, on: page, fruit, stand, glass, n) }
        guard let image = page.makeImage(), let matte = matte(spec.glass, fruit, stand) else { return nil }
        return OwnPlate(image: image, matte: matte, heap: heaped.makeImage(), cut: stand.cut)
    }

    private static func canvas(_ w: Int, _ h: Int? = nil) -> CGContext? {
        let page = CGColorSpace(name: CGColorSpace.sRGB).flatMap { CGContext(data: nil, width: w, height: h ?? w, bitsPerComponent: 8, bytesPerRow: w * 4, space: $0, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) }
        page?.interpolationQuality = .high
        return page
    }

    /// The glass with its ice and foam, in the colours of the drink.
    private static func lay(_ glass: Film, _ spec: DrinkSpec, _ stand: Stand, _ paper: Paper, _ n: Int) {
        let kind = ice(spec)
        func shape(_ name: String) -> [Float] { (Parts.all?.ice[name] ?? [1, 0.2]).map { Float($0) } }
        let ice = kind.flatMap(Film.init), iceDepth = shape(kind ?? "")[0], foam = spec.look.foam || spec.look.foamRise > 0 ? Film("foam") : nil, foamShape = shape("foam")

        let bare = spec.look.fill <= 0.001, colours = bare ? [SIMD4<Float>.zero] : (spec.look.colors.isEmpty ? ["#E2C79A"] : spec.look.colors).map(pigment), top = colours[colours.count - 1]
        let paints = stand.solid ? [top] : colours
        let mean = paints.reduce(SIMD4<Float>.zero, +) / Float(paints.count), weight = (mean * mean).sum().squareRoot()
        // How much of the light a drink takes: next to nothing in a gin, nearly all of it in a crème de cassis.
        let dense = stand.solid || bare ? 0 : step(weight, 0.4, 1.5)
        // The wash behind stays a wash, however dark the drink is.
        let washed = mean * min(1, 0.8 / max(0.001, weight)) * 1.2, foamed = top * min(0.6, 0.75 / max(0.001, (top * top).sum().squareRoot())) + cream
        let cloudy = step(Float(spec.look.opacity), 0.8, 1) * 0.6, layered = spec.look.layered, seed = Float(spec.seed % 628) / 100, mirrored = spec.seed % 2 == 1 && ![.copperMug, .teacup, .irishCoffee].contains(spec.glass), solid = stand.solid

        let profile = stand.glass.profile.map { $0.map { Float($0) } }, level = stand.profile[0].map { Float($0) }, bottom = profile[profile.count - 1][0], painted = profile[0][0]
        let unit = 100 / Float(n), scale = Float(stand.scale), shift = Float(stand.shift), foot = Float(stand.foot), pixels = Float(glass.w) / 100, moved = stand.lower != 0
        let arch = level[1] * level[3], rim = stand.glass.rim.map { Float($0) }, brim = rim[1] + rim[3] + 0.9
        // The far edge of the surface where it was painted, and where it is now.
        let oldEdge = painted - profile[0][1] * profile[0][3] - 0.6, newEdge = max(brim + 0.1, level[0] - arch - 0.6), squash = profile[0][1] * profile[0][3] / max(0.1, arch)
        /// Half width and middle of the room at a row; over the painted drink the wall runs on to the rim.
        @Sendable func room(_ row: Float) -> SIMD2<Float> {
            guard row > painted else {
                let up = min(1, max(0, (painted - row) / max(0.5, painted - rim[1])))
                return SIMD2(profile[0][1] * (1 - up) + (rim[2] - 0.5) * up, profile[0][2] * (1 - up) + rim[0] * up)
            }
            let at = min(Float(profile.count) - 1.001, (row - painted) / (bottom - painted) * Float(profile.count - 1)), i = Int(at), f = at - Float(i)
            return SIMD2(profile[i][1] * (1 - f) + profile[i + 1][1] * f, profile[i][2] * (1 - f) + profile[i + 1][2] * f)
        }

        let bands = 12
        DispatchQueue.concurrentPerform(iterations: bands) { band in
            let d = Desk(n, max(glass.w, ice?.w ?? 0), rows: 40)
            // 0 to 3 are for reading and sums.
            let x = d[4], places = d[5], other = d[6], along = d[7], gate = d[8], icePlaces = d[9], wave = d[10], object = d[11], within = d[12], t = d[13], wall = d[14], out = d[15], spare = d[16], lies = d[17], up = d[18]
            let c = [d[19], d[20], d[21]], paint = [d[22], d[23], d[24]], more = [d[25], d[26], d[27]]
            let from = (0 - 50 - shift) / scale + 50, stride = unit / scale
            d.ramp(x, from, stride)
            d.scale(x, pixels, 0, places)
            d.scale(x, -pixels, 2 * level[2] * pixels, other)
            d.scale(x, 1 / level[1], -level[2] / level[1], along)
            for i in 0..<n {
                gate[i] = abs(along[i]) < 1.05 ? 1 : 0
                wave[i] = 0.02 * sin(x[i] * 0.21 + seed) + 0.014 * sin(x[i] * 0.47 + seed * 2.3)
            }
            if let ice { d.scale(along, 0.985 / 2.12 * Float(ice.w), 1.06 / 2.12 * Float(ice.w), icePlaces) }

            for j in (n * band / bands)..<(n * (band + 1) / bands) {
                let y = foot + (Float(j) * unit - foot) / scale, line = paper.ink + j * n * 4
                guard y > -2 else { for i in 0..<n * 4 { line[i] = 255 }; continue }
                let down = (y - level[0]) / level[1], inside = y > level[0] - arch - 2 && y < bottom + 3
                glass.read(0, 3, places, y * pixels, object, d)
                for k in 0..<3 { glass.read(k, 0, places, y * pixels, c[k], d) }
                glass.read(0, 1, places, y * pixels, t, d)
                if y > min(painted, level[0]) - arch - 6, y < bottom + 3 { glass.read(0, 2, places, y * pixels, within, d) } else { d.fill(within, 0) }

                if moved, y > brim, y < bottom + 2 {
                    // The drink is drawn from its own line down; the bare wall over it is drawn out to there.
                    let v = y < newEdge ? brim + (y - brim) * (oldEdge - brim) / (newEdge - brim) : y < level[0] ? painted - (level[0] - y) * squash : painted + (y - level[0]) * (bottom - painted) / (bottom - level[0])
                    let here = room(y), there = room(v), k = there.x / here.x
                    if y < painted {
                        d.scale(x, 1 / here.x, -here.y / here.x, spare)
                        vDSP_vabs(spare, 1, spare, 1, vDSP_Length(n))
                        d.step(spare, 0.93, 0.98, wall)
                        d.scale(wall, -1, 1, wall)
                    } else { d.step(within, 0.3, 0.7, wall) }
                    let moves = d[28]
                    d.ramp(moves, (there.y + (from - here.y) * k) * pixels, stride * k * pixels)
                    for q in 0..<3 { glass.read(q, 0, moves, v * pixels, spare, d); d.mix(c[q], spare, wall) }
                    glass.read(0, 1, moves, v * pixels, spare, d)
                    d.mix(t, spare, wall)
                    if y < newEdge { d.fill(within, 0) } else { glass.read(0, 2, moves, v * pixels, within, d); d.times(within, wall, within) }
                }
                d.scale(t, 2.5, 0, t)

                // Outside the glass: the wash, which lies to either side as the brush went, and the paper.
                d.scale(object, -40, 1.8, out)
                d.clip(out)
                if mirrored {
                    glass.read(0, 3, other, y * pixels, spare, d)
                    d.scale(spare, -40, 1.8, spare)
                    d.clip(spare)
                    d.times(spare, out, wall)
                    glass.read(0, 1, other, y * pixels, spare, d)
                    d.scale(spare, 2.5, 0, spare)
                    d.mix(t, spare, wall)
                }
                d.step(c[0], 0.90, 0.95, spare)
                d.times(spare, out, spare)
                d.scale(spare, 0.5, 0, spare)
                for k in 0..<3 { d.mix(c[k], 1, spare) }
                if bare { for k in 0..<3 { d.mix(c[k], 0.985, within) } }

                // Every row of the small sheet is written once.
                let small = j * 270 / n, heaped: UnsafeMutablePointer<UInt8>? = down < level[3] && (small * n + 269) / 270 == j ? paper.heap + small * 270 * 4 : nil
                func heap(_ lies: Row) {
                    guard let heaped else { return }
                    for i in 0..<270 where gate[i * n / 270] > 0 { let v = UInt8(min(1, max(0, lies[i * n / 270])) * 255); for q in 0..<4 { heaped[i * 4 + q] = max(heaped[i * 4 + q], v) } }
                }
                if let ice, down > -0.77, down < iceDepth {
                    let v = (down * 0.985 + 0.78) / (iceDepth + 0.78) * Float(ice.h)
                    ice.read(0, 2, icePlaces, v, lies, d)
                    d.times(lies, within, lies)
                    if down < level[3] {
                        ice.read(0, 3, icePlaces, v, spare, d)
                        if solid, down > 0 { d.times(spare, within, spare) }
                        d.most(lies, spare, lies)
                        heap(spare)
                    }
                    d.times(lies, gate, lies)
                    // Deep down the pieces are lost in the drink.
                    d.scale(lies, 1 - step(down, iceDepth - 0.5, iceDepth), 0, lies)
                    for k in 0..<3 {
                        ice.read(k, 0, icePlaces, v, spare, d)
                        // In a mug it covers the metal, in a glass its lines go over the lines of the glass.
                        if !solid { d.times(spare, c[k], spare) }
                        d.mix(c[k], spare, lies)
                    }
                    ice.read(0, 1, icePlaces, v, spare, d)
                    d.scale(spare, 2.5, 0, spare)
                    d.mix(t, spare, lies)
                }
                if cloudy > 0, inside {
                    d.scale(t, 1, -1, spare)
                    d.clip(spare, -0.6, 0.6)
                    d.scale(spare, 0.25, 0.93, spare)
                    d.scale(within, cloudy, 0, wall)
                    d.mix(t, spare, wall)
                    d.scale(wall, 0.5, 0, wall)
                    for k in 0..<3 { d.mix(c[k], 1, wall) }
                }

                // Which of the colours lies here, counted from the bottom.
                for k in 0..<3 { d.fill(paint[k], paints[0][k]) }
                if paints.count > 1, inside {
                    let last = paints.count - 1
                    d.scale(wave, -1, 1 - (y - level[0]) / (bottom - level[0]), up)
                    d.clip(up)
                    for q in 0..<last {
                        if layered { let border = Float(q + 1) / Float(last + 1); d.step(up, border - 0.05, border + 0.05, spare) } else { d.scale(up, Float(last), -Float(q), spare); d.clip(spare) }
                        for k in 0..<3 { d.add(paint[k], spare, paints[q + 1][k] - paints[q][k]) }
                    }
                }
                if let foam, down > -level[3] - 0.05, down < 0.45 {
                    // Its edge hangs with the front of the surface, so each place in the row is read at a height of its own.
                    for i in 0..<n {
                        lies[i] = 0
                        guard within[i] > 0, abs(along[i]) < 1.05 else { continue }
                        let bow = max(0, 1 - along[i] * along[i]).squareRoot(), under = down < 0 ? 0 : max(0, down - bow * level[3])
                        guard under < 0.17, !solid || down <= level[3] else { continue }
                        lies[i] = within[i] * (1 - step(under, 0.152, 0.17))
                        let py = down < 0 ? down * foamShape[1] / max(0.02, level[3]) : bow * foamShape[1] + down - bow * level[3]
                        let u = (along[i] * 0.985 + 1.06) / 2.12 * Float(foam.w), v = (py + 0.78) / (foamShape[0] + 0.78) * Float(foam.h), colour = foam.at(u, v, 0)
                        (more[0][i], more[1][i], more[2][i], spare[i]) = (colour.x, colour.y, colour.z, foam.at(u, v, 1).x * 2.5)
                    }
                    for k in 0..<3 { d.mix(c[k], more[k], lies); d.mix(paint[k], foamed[k], lies) }
                    d.mix(t, spare, lies)
                    heap(lies)
                }
                if dense > 0, y > level[0] - arch, y < bottom + 2 {
                    // The more colour a drink has, the more the light in it tells: thin along the wall and high up, a pool of it below.
                    let sunk = max(0, (y - level[0]) / (bottom - level[0])), here = room(moved ? painted + (y - level[0]) * (bottom - painted) / (bottom - level[0]) : y), more = 1 + dense * (ice == nil ? 0.7 : 0.2)
                    let deep = 1 + dense * (0.34 * step(sunk, 0.42, 0.96) - 0.20 * (1 - step(sunk, 0, 0.5)))
                    d.scale(x, 1 / here.x, -here.y / here.x, spare)
                    vDSP_vabs(spare, 1, spare, 1, vDSP_Length(n))
                    d.step(spare, 0.70, 0.99, up)
                    d.scale(up, -0.34 * dense * deep, deep, up)
                    d.scale(t, more, 1 - more, spare)
                    d.clip(spare, 0.1, 2.4)
                    d.times(spare, up, spare)
                    // Wet paint runs into blooms with an edge to them. One place in four is enough to see that.
                    let few = n / 4 + 2, blooms = d[29], across = Double(stride) * 4
                    for i in 0..<few {
                        let u = Double(from) + Double(i) * across + Double(spec.seed % 97), v = Double(y)
                        let broad = step(Float(PigmentEasel.grain(u / 11, v / 7)), 0.36, 0.64), fine = step(Float(PigmentEasel.grain(u / 4.2 + 30, v / 2.9)), 0.3, 0.7)
                        blooms[i] = 1 + dense * (0.30 * (broad - 0.5) + 0.16 * (fine - 0.5))
                    }
                    var quarter: Float = 0.25, first: Float = 0
                    vDSP_vramp(&first, &quarter, up, 1, vDSP_Length(n))
                    vDSP_vlint(blooms, up, 1, d[30], 1, vDSP_Length(n), vDSP_Length(few))
                    d.times(spare, d[30], spare)
                    d.mix(t, spare, within)
                }
                // Where there is no drink, foot and stem have only a breath of it.
                let held = inside ? step(y, level[0] - arch - 1.5, level[0] - arch) * (1 - step(y, bottom, bottom + 2.5)) : 0
                d.scale(object, 1.5, -0.2, spare)
                d.clip(spare)
                d.scale(spare, -held, 1, spare)
                for k in 0..<3 {
                    d.mix(paint[k], washed[k], spare)
                    d.dry(c[k], t, paint[k], line + k)
                }
                for i in 0..<n { line[i * 4 + 3] = 255 }
            }
        }
    }

    /// One cut-out over the picture. What stands in the drink passes behind the near side of the rim, and is seen through the drink.
    private static func put(_ piece: Piece, on page: CGContext, _ fruit: CGContext, _ stand: Stand, _ glass: Film, _ n: Int) {
        let b = piece.fruit.box, k = stand.scale, unit = 100 / Double(n)
        func across(_ x: Double) -> Double { ((x - 50) * k + 50 + stand.shift) / unit }
        func down(_ y: Double) -> Double { (stand.foot + (y - stand.foot) * k) / unit }
        let frame = CGRect(x: across(piece.x + (piece.flipped ? -b[0] - b[2] : b[0]) * piece.sx), y: down(piece.y + b[1] * piece.sy), width: b[2] * piece.sx * k / unit, height: b[3] * piece.sy * k / unit)
        let whole = frame.insetBy(dx: -1, dy: -1).integral
        guard let art = art(piece.name), let sheet = canvas(Int(whole.width), Int(whole.height)), let ink = sheet.data?.assumingMemoryBound(to: UInt8.self) else { return }
        let w = sheet.width, h = sheet.height
        sheet.saveGState()
        if piece.flipped { sheet.translateBy(x: CGFloat(w), y: 0); sheet.scaleBy(x: -1, y: 1) }
        let left = piece.flipped ? whole.maxX - frame.maxX : frame.minX - whole.minX
        sheet.draw(art, in: CGRect(x: left, y: whole.maxY - frame.maxY, width: frame.width, height: frame.height))
        sheet.restoreGState()

        let rim = stand.glass.rim, surface = stand.profile[0], steam = piece.name == "steam", stands = piece.behind && piece.fruit.sits != .dust, sunk = stands && !stand.solid && piece.name != "leaves" && !steam, pixels = Double(glass.w) / 100
        for j in 0..<h {
            let at = Double(j) + whole.minY, y = stand.foot + (at * unit - stand.foot) / k, row = ink + j * w * 4
            func fade(_ i: Int, _ part: Double) { for q in 0..<4 { row[i * 4 + q] = UInt8(Double(row[i * 4 + q]) * part) } }
            // The end of the steam is gone before the paper is.
            if steam, at < 0.07 * Double(n) { let part = Double(step(Float(at) / Float(n), 0.005, 0.07)); for i in 0..<w { fade(i, part) } }
            guard stands, y > rim[1] else { continue }
            let nears = !stand.solid && y < rim[1] + rim[3] + 1.2, sinks = sunk && y > surface[0]
            guard nears || sinks || stand.solid else { continue }
            for i in 0..<w where row[i * 4 + 3] > 0 {
                let x = ((Double(i) + whole.minX) * unit - 50 - stand.shift) / k + 50
                if stand.solid {
                    // Behind the wall of a mug nothing is seen.
                    let a = (x - rim[0]) / (rim[2] - 1.4), d = (y - rim[1]) / (rim[3] - 1.2)
                    if a * a + d * d >= 1 { fade(i, 0) }
                    continue
                }
                if sinks {
                    let a = (x - surface[2]) / surface[1], line = surface[0] + surface[1] * surface[3] * max(0, 1 - a * a).squareRoot()
                    if y > line { fade(i, 1 - 0.72 * min(1, (y - line) / 1.2)) }
                }
                if nears {
                    let a = (x - rim[0]) / rim[2], d = (y - rim[1]) / rim[3], near = abs((a * a + d * d).squareRoot() - 1) * rim[3]
                    if near < 1.1 { let line = glass.at(Float(x * pixels), Float(y * pixels), 0), part = Float(near / 1.1); for q in 0..<3 { row[i * 4 + q] = UInt8(Float(row[i * 4 + q]) * (line[q] * (1 - part) + part)) } }
                }
            }
        }
        guard let done = sheet.makeImage() else { return }
        page.draw(done, in: CGRect(x: whole.minX, y: Double(n) - whole.maxY, width: whole.width, height: whole.height))
        let small = Double(fruit.width) / Double(n)
        if !steam { fruit.draw(done, in: CGRect(x: whole.minX * small, y: (Double(n) - whole.maxY) * small, width: whole.width * small, height: whole.height * small)) }
    }

    private struct Bead {
        let x: Double, y: Double, r: Double
        func draw(on page: CGContext, _ stand: Stand, _ n: Int) {
            let k = Double(n) / 100, r = r * stand.scale * k, at = CGPoint(x: ((x - 50) * stand.scale + 50 + stand.shift) * k, y: Double(n) - (stand.foot + (y - stand.foot) * stand.scale) * k), ring = CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)
            page.setFillColor(gray: 1, alpha: 0.42)
            page.fillEllipse(in: ring)
            page.setStrokeColor(gray: 0.25, alpha: 0.32)
            page.setLineWidth(max(0.6, r * 0.24))
            page.strokeEllipse(in: ring)
            page.setFillColor(gray: 1, alpha: 0.85)
            page.fillEllipse(in: CGRect(x: at.x - r * 0.5, y: at.y + r * 0.05, width: r * 0.55, height: r * 0.5))
        }
    }

    /// Small bubbles on their way up, and a string of them where the drink meets the wall.
    private static func beads(_ stand: Stand, seed: UInt64) -> [Bead] {
        var state = seed | 1
        func random() -> Double { state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Double(state >> 40) / Double(1 << 24) }
        let surface = stand.profile[0], floor = stand.profile[stand.profile.count - 1][0], wide = surface[1]
        var beads: [Bead] = []
        for _ in 0..<Int(14 + wide * (floor - surface[0]) / 28) {
            let y = surface[0] + surface[1] * surface[3] + 1.5 + (floor - surface[0] - surface[1] * surface[3] - 3) * pow(random(), 1.3), row = stand.profile.last { $0[0] <= y } ?? surface
            beads.append(Bead(x: row[2] + (random() * 2 - 1) * row[1] * 0.86, y: y, r: 0.16 + 0.34 * random() * random()))
        }
        var turn = 0.12
        while turn < 3.02 {
            let r = 0.22 + 0.26 * random()
            beads.append(Bead(x: surface[2] + cos(turn) * wide * 0.97, y: surface[0] + sin(turn) * wide * surface[3] * 0.98 + 0.25, r: r))
            turn += (r * 2 + 0.15 + (random() > 0.8 ? 1.4 : 0)) / wide
        }
        return beads
    }

    private static func matte(_ glass: Glassware, _ fruit: CGContext, _ stand: Stand) -> CGImage? {
        let m = fruit.width, unit = Double(m) / 100, k = stand.scale
        guard let page = canvas(m), let wall = art(glass.rawValue + "-cut"), let out = page.data?.assumingMemoryBound(to: UInt8.self), let laid = fruit.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        page.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
        page.fill(CGRect(x: 0, y: 0, width: m, height: m))
        page.draw(wall, in: CGRect(x: ((0 - 50) * k + 50 + stand.shift) * unit, y: Double(m) - (stand.foot + (100 - stand.foot) * k) * unit, width: Double(m) * k, height: Double(m) * k))
        let surface = stand.profile[0], level = Int((stand.foot + (surface[0] - surface[1] * surface[3] - stand.foot) * k) * unit)
        for j in 0..<m {
            let empty = stand.lower > 0 && j < level
            for i in 0..<m {
                let p = (j * m + i) * 4, over = laid[p + 3]
                if over > out[p] { out[p] = over }
                if empty { out[p + 1] = 0 }
                out[p + 2] = over
            }
        }
        return page.makeImage()
    }
}

extension PaintCut {
    /// Where a print stands, whether it was painted for the catalog or put together for a drink of somebody's own.
    static func of(_ key: String) -> PaintCut? { all[key] ?? OwnPlate.cut(key) }
}

extension PaintRest {
    static func of(_ key: String) -> PaintRest? { all[key] ?? OwnPlate.rest(key) }

    init(rim: [Double], rows: String, lid: String, lumps: [[Double]], fruit: [[Double]], isOpaque: Bool, hasCrust: Bool) {
        (self.rim, self.rows, self.lid, self.lumps, self.fruit, self.isOpaque, self.hasCrust) = (rim, rows, lid, lumps, fruit, isOpaque, hasCrust)
        apart = nil
    }
}
