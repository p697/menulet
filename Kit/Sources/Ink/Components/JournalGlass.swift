import Catalog
import SwiftUI

/// A glass in ink only, nothing poured: stands in for a drink that has no name yet.
public struct JournalEmptyGlass: View {
    let glass: Glassware
    @Environment(\.inkTheme) private var theme

    public init(_ glass: Glassware = .rocks) { self.glass = glass }

    public var body: some View {
        Canvas { context, size in
            // Same 100 × 140 design space as `DrinkRenderer`, so it lines up with a filled drink.
            let scale = min(size.width / 100, size.height / 140)
            let toView = CGAffineTransform(translationX: (size.width - 100 * scale) / 2, y: (size.height - 140 * scale) / 2)
                .scaledBy(x: scale, y: scale)
            let geometry = GlassGeometry.make(glass)
            var random = InkRandom(seed: 7)
            for detail in geometry.details {
                context.ink(detail.applying(toView), pen: Pen.fine.scaled(scale, minimumWidth: 0.6), color: theme.ink.opacity(0.6), seed: random.next())
            }
            for stroke in geometry.strokes {
                context.ink(stroke.applying(toView), pen: Pen.regular.scaled(scale), color: theme.ink, seed: random.next())
            }
        }
        .aspectRatio(100 / 140, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
