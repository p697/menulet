import Catalog
import ImageIO
import SwiftUI

/// Bundled, offline bottle portraits; the procedural illustration remains the fallback for every other ingredient.
public struct ProductBottleIllustration: View {
    private let ingredient: Ingredient
    private let artwork: BottleArtwork?

    public init(_ ingredient: Ingredient, product: Product?) {
        self.ingredient = ingredient
        artwork = product?.artwork
    }

    public var body: some View {
        if let artwork, let image = BottleImageCache.image(artwork) {
            GeometryReader { geometry in
                image.resizable().interpolation(.high).scaledToFit()
                    .frame(height: geometry.size.height * artwork.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .aspectRatio(0.6, contentMode: .fit)
            .accessibilityHidden(true)
        } else {
            BottleIllustration(ingredient)
        }
    }
}

@MainActor private enum BottleImageCache {
    static var images: [BottleArtwork: Image] = [:]

    static func image(_ artwork: BottleArtwork) -> Image? {
        if let cached = images[artwork] { return cached }
        guard let url = Bundle.drinkArt.url(forResource: artwork.rawValue, withExtension: "webp", subdirectory: "Bottles") else { return nil }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 256,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return nil }
        let image = Image(decorative: thumbnail, scale: 1)
        images[artwork] = image
        return image
    }
}
