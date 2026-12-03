import Catalog
import SwiftUI

/// Renders a share card to a bitmap exactly as it will be posted: flat (no scroll views), in `theme`,
/// at `scale` pixels per point, without an alpha channel, and set as designed whatever the sharer's text size. Give the view a fixed, fully opaque frame;
/// a 360 × 480 pt card at 3× becomes 1080 × 1440 px.
@MainActor
public func renderShareImage<V: View>(_ view: V, theme: InkTheme, scale: CGFloat = 3, maximumPixels: Double? = nil, minimumScale: CGFloat = 0) -> CGImage? {
    InkFonts.register()
    let renderer = ImageRenderer(content: view
        .environment(\.inkTheme, theme)
        .environment(\.locale, L10n.locale)
        .environment(\.layoutDirection, L10n.isRTL ? .rightToLeft : .leftToRight)
        .environment(\.isStaticRender, true)
        .environment(\.colorScheme, theme.isNight ? .dark : .light))
    renderer.scale = scale
    // Cards are full-bleed paper: no alpha keeps the PNG small and stops apps showing transparency as black.
    renderer.isOpaque = true
    return InkFont.$artwork.withValue(true) {
        if let maximumPixels {
            guard maximumPixels.isFinite, maximumPixels > 0, scale.isFinite, scale > 0 else { return nil }
            var measured = CGSize.zero
            renderer.render { size, _ in measured = size }
            guard measured.width > 0, measured.height > 0, measured.width.isFinite, measured.height.isFinite else { return nil }
            // Preserve the entire document while keeping decoded memory and either image dimension bounded.
            renderer.scale = min(scale, sqrt(maximumPixels / (measured.width * measured.height)), 16_000 / max(measured.width, measured.height))
        }
        guard renderer.scale >= minimumScale else { return nil }
        guard let image = renderer.cgImage else { return nil }
        guard let maximumPixels else { return image }
        // Font rasterisation can slightly change the measured height at a fractional render scale.
        // Bound the completed bitmap rather than fixing the view's height and clipping its last entries.
        let factor = min(1, sqrt(maximumPixels / (Double(image.width) * Double(image.height))),
                         16_000 / Double(max(image.width, image.height)))
        guard renderer.scale * factor >= minimumScale else { return nil }
        guard factor < 1 else { return image }
        let width = max(1, Int(floor(Double(image.width) * factor)))
        let height = max(1, Int(floor(Double(image.height) * factor)))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}
