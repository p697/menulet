import Catalog
import ImageIO
import SwiftUI

/// Stand a picture on its measured foot and centre its *painted* bounds in a print cell.
/// Snapshots without a matching original get a picture put together for them.
public struct MenuPlate: View {
    private let recipe: Recipe
    /// The colour of the paper a cut-out is stuck on.
    private let cutPaper: RGB?
    private let onTable: Bool
    /// The frame is the whole print, for a page that has already worked out where the glass stands.
    private let square: Bool

    public init(_ recipe: Recipe, cutPaper: RGB? = nil, onTable: Bool = false, square: Bool = false) {
        self.square = square
        self.recipe = recipe
        self.cutPaper = cutPaper
        self.onTable = onTable
    }

    public var body: some View {
        GeometryReader { box in
            if let key = FolioPlate.picture(recipe), let cut = PaintCut.of(key) {
                if let cutPaper {
                    // Print to the width of the coloured cell. A tall glass can run
                    // off its lower edge, but its garnish and rim always stay in view.
                    let image = Self.print(key, clipped: false), cup = image == nil ? ShapeCup(recipe) : nil
                    let ratio = image.map { CGFloat($0.width) / CGFloat($0.height) } ?? cup.map { $0.bounds.width / $0.bounds.height } ?? 1
                    let width = min(box.size.width, box.size.height * ratio * 2.25)
                    let height = width / ratio
                    Group {
                        if let image { Image(decorative: image, scale: 1).resizable().interpolation(.high) } else if let cup {
                            // Nobody cut this one: ruler and compasses do it.
                            Canvas { page, size in
                                page.withCGContext { cup.draw(on: $0, x: -cup.bounds.minX * size.width / cup.bounds.width, foot: size.height * -cup.bounds.minY / cup.bounds.height,
                                                              size: size.width / cup.bounds.width, ground: cutPaper) }
                            }
                        }
                    }
                    .frame(width: width, height: height)
                    .position(x: box.size.width / 2,
                              y: height / 2 + max(-height * 0.035, (box.size.height - height) * 0.48))
                } else if square, let image = Self.print(key, clipped: true) {
                    Image(decorative: image, scale: 1).resizable().interpolation(.high)
                } else {
                    let side = min(box.size.width / max(0.1, (cut.right - cut.left) / 100),
                                   box.size.height / max(0.1, (cut.foot - cut.top) / 100))
                    Group {
                        if onTable, let image = Self.print(key, clipped: true) {
                            Image(decorative: image, scale: 1).resizable().interpolation(.high)
                        } else {
                            FolioPlate(key)
                        }
                    }
                    .frame(width: side, height: side)
                    .position(x: box.size.width / 2 + side * (0.5 - (cut.left + cut.right) / 200),
                              y: box.size.height - side * (cut.foot / 100 - 0.5))
                }
            } else {
                DrinkIllustration(recipe)
            }
        }
        .accessibilityHidden(true)
    }

    nonisolated(unsafe) private static let plates: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        // One page of nine glasses.
        cache.totalCostLimit = 26 * 1_024 * 1_024
        return cache
    }()

    /// Paper cuts come from the vector print shop. For the group portrait, lift the
    /// painted glass with the pouring mask so that even the palest glass stays opaque.
    nonisolated static func print(_ key: String, clipped: Bool) -> CGImage? {
        let folder = clipped ? "pour" : "cuts"
        let cacheKey = (folder + "/" + key) as NSString
        if let cached = plates.object(forKey: cacheKey) { return cached }
        func cut() -> CGImage? {
            Bundle.drinkArt.url(forResource: key, withExtension: "webp", subdirectory: "Coast/cuts")
                .flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
        }
        guard let result = clipped ? CoastArt.matte(key).flatMap({ lift(key, $0) }) : cut() else { return nil }
        plates.setObject(result, forKey: cacheKey, cost: result.bytesPerRow * result.height)
        return result
    }

    /// Porcelain, metal and carved wood: nothing shows through them.
    nonisolated private static let solid: Set<String> = Set(Catalog.shared.recipes.compactMap { recipe in
        isSolid(recipe.glass) ? FolioPlate.original(for: recipe) : nil
    })

    nonisolated private static func isSolid(_ glass: Glassware) -> Bool { [.teacup, .julep, .copperMug, .tiki].contains(glass) }

    nonisolated private static func lift(_ key: String, _ matte: CGImage) -> CGImage? {
        guard let source = CoastArt.master(key), let cut = PaintCut.of(key) else { return nil }
        let n = min(source.width, 840), side = Double(n) / 100
        let left = max(0, Int((cut.left - 3) * side)), top = max(0, Int((cut.top - 3) * side))
        let w = min(n, Int((cut.right + 3) * side)) - left, h = min(n, Int((cut.foot + 3) * side)) - top
        func page(_ image: CGImage, _ w: Int, _ h: Int, _ frame: CGRect) -> CGContext? {
            let canvas = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 4 * w,
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            canvas?.interpolationQuality = .high
            canvas?.draw(image, in: frame)
            return canvas
        }
        // Only the part with the drink on it is worked on.
        let frame = CGRect(x: -left, y: h + top - n, width: n, height: n)
        guard w > 8, h > 8, let picture = page(source, w, h, frame), let mask = page(matte, w, h, frame),
              let ink = picture.data?.assumingMemoryBound(to: UInt8.self), let outline = mask.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        withExtendedLifetime(mask) {
            let film = PlateFilm(ink: ink, outline: outline, w: w, h: h, left: left, top: top, side: Double(n))
            film.trim()
            if !solid.contains(key), OwnPlate.spec(key).map({ !isSolid($0.glass) }) ?? true { film.clear(cut) }
        }
        return picture.makeImage().flatMap { page($0, n, n, CGRect(x: left, y: n - top - h, width: w, height: h)) }?.makeImage()
    }
}

/// A picture on its white paper and the matte it is cut out with: red the glass, blue what lies on or in it, both soft at the edge.
private struct PlateFilm {
    let ink: UnsafeMutablePointer<UInt8>, outline: UnsafeMutablePointer<UInt8>
    let w: Int, h: Int
    /// Where this part lies in the whole square picture, and how large that is.
    let left: Int, top: Int, side: Double

    private func color(_ at: Int) -> SIMD3<Float> { SIMD3(Float(ink[at * 4]), Float(ink[at * 4 + 1]), Float(ink[at * 4 + 2])) }
    private func cover(_ at: Int) -> UInt8 { max(outline[at * 4], outline[at * 4 + 2]) }
    private func garnish(_ at: Int) -> Bool { outline[at * 4] < 128 || outline[at * 4 + 2] > 128 }
    /// The four pixels beside this one, or -1 past the edge.
    private func beside(_ at: Int) -> SIMD4<Int> {
        let x = at % w
        return SIMD4(x > 0 ? at - 1 : -1, x < w - 1 ? at + 1 : -1, at - w, at + w < w * h ? at + w : -1)
    }
    /// How much of a pixel is not the wash that lies beside it. Foam is lighter than its wash, everything else darker.
    private func paint(_ at: Int, _ wash: SIMD3<Float>) -> Float {
        let c = color(at), less = ((wash - c) / wash).max(), more = outline[at * 4 + 2] > 128 ? (c - wash).max() : 0
        return more > 11 ? max(less, min(1, (more - 4) / max(12, 246 - wash.min()))) : less
    }

    /// The matte is a third of the picture's size, and a wash of colour lies round every glass. So the cut is made again, pixel by
    /// pixel: from outside across that wash, up to the first thing that is not wash; and the wash is taken out of the edge itself.
    func trim() {
        let all = w * h, deep = max(3, Int(side / 62)), wide = max(3, Int(side / 170))
        // 0 the drink, 1 paper, 2 the outermost pixels of the drink.
        var kind = [UInt8](repeating: 0, count: all), past = kind, ground = [SIMD3<Float>](repeating: .zero, count: all)
        var front: [Int] = [], lost: [Int] = []
        for at in 0..<all where cover(at) < 24 { kind[at] = 1 }
        for y in 2..<(h - 2) {
            for at in (y * w + 2)..<(y * w + w - 2) where kind[at] == 1 && (kind[at - 1] == 0 || kind[at + 1] == 0 || kind[at - w] == 0 || kind[at + w] == 0) {
                var sum = SIMD3<Float>.zero, count: Float = 0
                for near in [at, at - 1, at + 1, at - 2, at + 2, at - w, at + w, at - 2 * w, at + 2 * w] where kind[near] == 1 { sum += color(near); count += 1 }
                ground[at] = (sum / count).clamped(lowerBound: SIMD3(repeating: 1), upperBound: SIMD3(repeating: 255))
                front.append(at)
            }
        }
        while !front.isEmpty {
            var next: [Int] = []
            for at in front {
                let wash = ground[at], sides = beside(at)
                for k in 0..<4 where sides[k] >= 0 && kind[sides[k]] == 0 {
                    let near = sides[k], loose = garnish(near)
                    guard paint(near, wash) < 0.11 else { ground[near] = wash; kind[near] = 2; continue }
                    past[near] = past[at] + (cover(near) > 160 ? 1 : 0)
                    // White on white with no line between: there the matte knows better.
                    if past[near] > (loose ? deep : wide) { if !loose { lost.append(near) }; continue }
                    ground[near] = wash * 0.8 + color(near) * 0.2
                    kind[near] = 1
                    next.append(near)
                }
            }
            front = next
        }
        for at in lost {
            let reach = wide + 2, x = at % w, y = at / w
            for v in max(0, y - reach)...min(h - 1, y + reach) { for near in (v * w + max(0, x - reach))...(v * w + min(w - 1, x + reach)) where kind[near] == 1 && cover(near) > 210 {
                let clean = (color(near) / ground[near] * 255).clamped(lowerBound: .zero, upperBound: SIMD3(repeating: 255))
                kind[near] = 0
                for k in 0...2 { ink[near * 4 + k] = UInt8(clean[k]) }
            } }
        }
        // Scissors do not follow every hair of the paper: what sticks out by a pixel or two is cut off.
        let line = PigmentEasel.soft(kind.map { $0 == 1 ? 0 : 1 }, w, h, 2)
        for at in 0..<all where kind[at] != 0 || line[at] < 0.98 {
            let own: Float = kind[at] == 1 ? 0 : kind[at] == 2 ? min(1, max(0, paint(at, ground[at])) * 1.3) : 1
            let alpha = min(own, max(0, (line[at] - 0.30) / 0.28)), mine = kind[at] == 2 ? (color(at) - ground[at] * (1 - own)) / max(0.01, own) : color(at)
            for k in 0...2 { ink[at * 4 + k] = UInt8(min(255, max(0, mine[k])) * alpha) }
            ink[at * 4 + 3] = UInt8(alpha * 255)
        }
    }

    /// How much colour lies round about each pixel in the drink itself, for the first rows; nothing where most of what is near is garnish, or is close to it.
    private func tinted(_ reach: Int, rows: Int) -> [Float] {
        let all = w * rows
        var tint = [Float](repeating: 0, count: all), here = tint
        let trim = PigmentEasel.soft((0..<all).map { garnish($0) && cover($0) > 24 ? 1 : 0 }, w, rows, max(2, reach / 4))
        for at in 0..<all where ink[at * 4 + 3] == 255 && trim[at] < 0.02 {
            let c = color(at)
            (tint[at], here[at]) = (min(60, c.max() - c.min()), 1)
        }
        tint = PigmentEasel.soft(tint, w, rows, reach)
        here = PigmentEasel.soft(here, w, rows, reach)
        for at in 0..<all { tint[at] *= min(1, max(0, (here[at] - 0.3) / 0.2)) / max(0.2, here[at]) }
        return tint
    }

    /// Glass with nothing in it lets the wall through: over the drink, and under it down to the foot. Its lines and its lights stay.
    func clear(_ cut: PaintCut) {
        guard let surface = cut.profile.first, let floor = cut.profile.last, surface.count > 3 else { return }
        var low = [Float](repeating: 210, count: w * h)
        for at in 0..<w * h where ink[at * 4 + 3] == 255 { low[at] = Float(min(ink[at * 4], ink[at * 4 + 1], ink[at * 4 + 2])) }
        let near = PigmentEasel.soft(low, w, h, max(2, Int(side / 90))), unit = 100 / side, reach = max(3, Int(side / 60))
        let tint = tinted(reach, rows: min(h, max(2, Int(surface[0] / unit) - top + 2 * reach)))
        for y in 0..<h {
            let row = Double(y + top) * unit, over = min(1, max(0, (surface[0] - row - 1.2) / 3)), under = min(1, max(0, (row - floor[0]) / 3))
            guard over + under > 0 else { continue }
            // The far half of the surface lies higher than the drink begins.
            let up = (row - surface[0]) / max(0.4, surface[1] * surface[3])
            for at in y * w..<(y + 1) * w where ink[at * 4 + 3] == 255 && !garnish(at) {
                let i = at * 4, dim = low[at], high = Float(max(ink[i], ink[i + 1], ink[i + 2])), across = (Double(at - y * w + left) * unit - surface[2]) / surface[1]
                let open = max(0.5 * over * min(1, max(0, (across * across + up * up - 0.8) / 0.25)), 0.66 * under)
                let light = under > 0 ? min(1, max(0, (dim - near[at] - 4) / 26)) : 0
                // Peel and pith are painted, however pale. So is a light on heaped cream: it has colour all round it, a bare wall has none.
                let cream = at >= tint.count ? 0 : min(1, max(0, (tint[at] - 24) / 10)) * min(1, max(0, (high - dim - 3) / 4))
                let gone = UInt8(dim * Float(open) * min(1, max(0, (38 - high + dim) / 16)) * (1 - 0.62 * light) * (under > 0 ? 1 : 1 - cream))
                for k in 0...2 { ink[i + k] -= gone }
                ink[i + 3] = 255 - gone
            }
        }
    }
}
