import CoreGraphics
import SwiftUI
import Testing

/// Pictures for tests that look at pixels, drawn by the processor.
///
/// `ImageRenderer.cgImage` has the graphics device draw and waits two seconds for it. On a busy cloud Mac that is not
/// always enough, and it then returns a picture that is still empty.
@MainActor enum Proof {
    static func image(_ view: some View, scale: CGFloat = 1) throws -> CGImage {
        var image: CGImage?
        ImageRenderer(content: view).render(rasterizationScale: scale) { size, draw in
            guard let context = CGContext(data: nil, width: Int((size.width * scale).rounded(.up)), height: Int((size.height * scale).rounded(.up)),
                                          bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.scaleBy(x: scale, y: scale)
            draw(context)
            image = context.makeImage()
        }
        return try #require(image)
    }
}
