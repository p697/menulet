import SwiftUI

/// A coupe with a lime wheel: the app icon's silhouette, reduced to one ink for small signatures.
public struct BrandMark: View {
    @Environment(\.inkTheme) private var theme

    public init() {}

    public var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 28
            let transform = CGAffineTransform(translationX: 2, y: 3)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            let pen = Pen(width: 1.2 * scale, wobble: 0.1 * scale, wavelength: 18 * scale,
                          taper: 1.2 * scale, overshoot: 0.15 * scale, pressure: 0.12)
            for (index, path) in InkGlyph.tonight.paths().enumerated() {
                context.ink(path.applying(transform), pen: pen, color: theme.ink, seed: UInt64(810 + index))
            }
            let lime = Path(ellipseIn: CGRect(x: 16.8, y: 1, width: 5.4, height: 5.4)).applying(transform)
            // The wheel sits in front of the rim, with the paper showing through its centre.
            context.fill(lime, with: .color(theme.paper))
            context.ink(lime, pen: pen, color: theme.ink, seed: 815)
            var segment = Path()
            segment.move(to: CGPoint(x: 18, y: 2.2))
            segment.addLine(to: CGPoint(x: 21, y: 5.2))
            context.ink(segment.applying(transform), pen: pen, color: theme.ink, seed: 816)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
