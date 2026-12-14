import Catalog
import SwiftUI

/// The source paper differs from the surrounding page. Use a luminance matte so ink
/// stays transparent even inside a button, scroll view or animated compositing group.
public struct FolioPlate: View {
    let key: String
    @Environment(\.inkTheme) private var theme

    public init(_ key: String) { self.key = key }

    /// Match a particular edition, not just the family of drinks. A saved snapshot
    /// may keep its catalog ID after editing the ingredients or the presentation.
    public nonisolated static func original(for recipe: Recipe) -> String? {
        guard !recipe.isPersonal, CoastArt.hasPortrait(recipe.id),
              let original = Catalog.shared.recipe(recipe.id),
              recipe.glass == original.glass, recipe.ice == original.ice,
              recipe.garnish == original.garnish, recipe.look == original.look,
              recipe.items == original.items else { return nil }
        return recipe.id
    }

    public var body: some View {
        let source = CoastArt(key).scaledToFit()
        if key.hasPrefix("tool-") {
            // The cutout tools already carry alpha, including white icing and paper highlights.
            source
        } else if theme.isNight {
            let portrait = CoastArt.hasPortrait(key)
            // Use the actual brush marks to lift the image off the beige paper. A low
            // center wash keeps transparent glass highlights visible on dark stock.
            source.mask {
                ZStack {
                    // Neutralize the portrait paper's yellow cast in the matte only.
                    // Otherwise the inverted blue channel shows a pale square at night.
                    source.colorInvert().saturation(portrait ? 0.22 : 1)
                        .brightness(0.397).contrast(portrait ? 6.5 : 5.7)
                        .blur(radius: 0.28).luminanceToAlpha()
                    EllipticalGradient(
                        stops: [.init(color: .white.opacity(0.24), location: 0.2), .init(color: .clear, location: 0.92)],
                        center: .center, startRadiusFraction: 0, endRadiusFraction: 0.49
                    )
                    // The white Ramos crown is almost the colour of the source
                    // paper. Preserve its interior without revealing a paper edge.
                    if key == "ramos_gin_fizz" {
                        GeometryReader { proxy in
                            let side = min(proxy.size.width, proxy.size.height)
                            UnevenRoundedRectangle(topLeadingRadius: side * 0.065, bottomLeadingRadius: side * 0.026,
                                                   bottomTrailingRadius: side * 0.026, topTrailingRadius: side * 0.065)
                                .fill(.white.opacity(0.84))
                                .frame(width: side * 0.215, height: side * 0.198)
                                .blur(radius: side * 0.007)
                                .position(x: proxy.size.width / 2, y: proxy.size.height / 2 - side * 0.214)
                        }
                    }
                }
            }
        } else {
            // Keep the pale washes and thin glass strokes. A multiply blend alone
            // leaves an opaque rectangle when SwiftUI draws the image in isolation.
            source.mask {
                source.colorInvert().brightness(0.386).contrast(7).blur(radius: 0.15).luminanceToAlpha()
            }
        }
    }
}
