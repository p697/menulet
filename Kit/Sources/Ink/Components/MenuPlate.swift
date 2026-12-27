import Catalog
import ImageIO
import SwiftUI

/// Stand a picture on its measured foot and centre its *painted* bounds in a print cell.
/// Snapshots without a matching original always retain the common personal still.
public struct MenuPlate: View {
    private let recipe: Recipe
    private let cutPaper: Bool
    private let onTable: Bool
    /// The frame is the whole print, for a page that has already worked out where the glass stands.
    private let square: Bool

    public init(_ recipe: Recipe, cutPaper: Bool = false, onTable: Bool = false, square: Bool = false) {
        self.square = square
        self.recipe = recipe
        self.cutPaper = cutPaper
        self.onTable = onTable
    }

    public var body: some View {
        GeometryReader { box in
            if let key = FolioPlate.original(for: recipe), let cut = PaintCut.all[key] {
                if cutPaper, let image = Self.print(key, clipped: false) {
                    // Print to the width of the coloured cell. A tall glass can run
                    // off its lower edge, but its garnish and rim always stay in view.
                    let ratio = CGFloat(image.width) / CGFloat(image.height)
                    let width = min(box.size.width, box.size.height * ratio * 2.25)
                    let height = width / ratio
                    Image(decorative: image, scale: 1).resizable().interpolation(.high)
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
        cache.totalCostLimit = 14 * 1_024 * 1_024
        return cache
    }()

    /// Paper cuts come from the vector print shop. For the group portrait, lift the
    /// painted glass with the pouring mask so that even the palest glass stays opaque.
    nonisolated static func print(_ key: String, clipped: Bool) -> CGImage? {
        let folder = clipped ? "pour" : "cuts"
        let cacheKey = (folder + "/" + key) as NSString
        if let cached = plates.object(forKey: cacheKey) { return cached }
        guard let url = Bundle.drinkArt.url(forResource: key, withExtension: "webp", subdirectory: "Coast/" + folder),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let result = clipped ? lift(key, image) : image else { return nil }
        plates.setObject(result, forKey: cacheKey, cost: result.bytesPerRow * result.height)
        return result
    }

    nonisolated private static func lift(_ key: String, _ matte: CGImage) -> CGImage? {
        guard let source = CoastArt.master(key) else { return nil }
        let n = min(source.width, 632)
        func page(_ image: CGImage) -> CGContext? {
            let canvas = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 4*n,
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            canvas?.interpolationQuality = .high
            canvas?.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
            return canvas
        }
        guard let picture = page(source), let maskPage = page(matte),
              let ink = picture.data?.assumingMemoryBound(to: UInt8.self),
              let outline = maskPage.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        withExtendedLifetime(maskPage) {
            // The matte is cut a little wide. Walk in from outside across the print's own white paper until the first
            // stroke of paint, so no pale line follows the glass onto a dark wall.
            var margin = [UInt8](repeating: 0, count: n * n), front: [Int] = []
            func white(_ at: Int) -> Bool { min(ink[at * 4], ink[at * 4 + 1], ink[at * 4 + 2]) > 176 }
            for at in 0..<n * n where max(outline[at * 4], outline[at * 4 + 2]) < 250 {
                margin[at] = 1
                front.append(at)
            }
            for step in 0..<max(3, n / 62) {
                var next: [Int] = []
                for at in front {
                    let x = at % n
                    for near in [x > 0 ? at - 1 : -1, x < n - 1 ? at + 1 : -1, at - n, at + n]
                    where near >= 0 && near < n * n && margin[near] == 0 && (step < 2 || outline[near * 4] < 128) {
                        margin[near] = 1
                        if white(near) { next.append(near) }
                    }
                }
                front = next
            }
            for at in 0..<n * n where margin[at] == 1 {
                let i = at * 4, edge = Int(max(outline[i], outline[i + 2]))
                let paint = min(255, max(0, 250 - Int(min(ink[i], ink[i + 1], ink[i + 2]))) * 255 / 250)
                let alpha = min(edge, paint)
                for k in 0...2 { ink[i + k] = UInt8(max(0, Int(ink[i + k]) - (255 - paint)) * alpha / max(1, paint)) }
                ink[i + 3] = UInt8(alpha)
            }
            // Glass with nothing in it lets half the wall through.
            let surface = (PaintCut.all[key]?.profile.first?.first ?? 0) / 100 * Double(n)
            for y in 0..<min(n, Int(surface)) {
                let clear = 0.5 * min(1, (surface - Double(y)) / (0.03 * Double(n)))
                for at in y * n..<(y + 1) * n where margin[at] == 0 && outline[at * 4] > 128 && outline[at * 4 + 2] < 128 {
                    let i = at * 4, low = Double(min(ink[i], ink[i + 1], ink[i + 2])), high = Double(max(ink[i], ink[i + 1], ink[i + 2]))
                    // Peel and pith are painted, however pale.
                    let open = Int(low * clear * min(1, max(0, (38 - high + low) / 16)))
                    for k in 0...2 { ink[i + k] -= UInt8(open) }
                    ink[i + 3] = UInt8(255 - open)
                }
            }
        }
        return picture.makeImage()
    }
}
