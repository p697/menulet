import Catalog
import ImageIO
import SwiftUI

/// Stand a picture on its measured foot and centre its *painted* bounds in a print cell.
/// Snapshots without a matching original always retain the common personal still.
public struct MenuPlate: View {
    private let recipe: Recipe
    private let cutPaper: Bool
    private let onTable: Bool

    public init(_ recipe: Recipe, cutPaper: Bool = false, onTable: Bool = false) {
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

    private static let plates: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 14 * 1_024 * 1_024
        return cache
    }()

    /// Paper cuts come from the vector print shop. For the group portrait, lift the
    /// painted glass with the pouring mask so that even the palest glass stays opaque.
    private static func print(_ key: String, clipped: Bool) -> CGImage? {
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

    private static func lift(_ key: String, _ matte: CGImage) -> CGImage? {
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
            for i in stride(from: 0, to: n*n*4, by: 4) {
                let alpha = max(outline[i], outline[i+2])
                guard alpha < 255 else { continue }
                ink[i+3] = alpha
                for k in 0...2 { ink[i+k] = UInt8(UInt16(ink[i+k]) * UInt16(alpha) / 255) }
            }
        }
        return picture.makeImage()
    }
}
