import Catalog
import Ink
import SwiftUI

/// Shared artwork for signature menus and the settings comparison, including each medium's own backdrop.
/// Selection, labels and menu-editor gestures belong to the caller.
struct SignatureDrinkArtwork: View {
    let recipe: Recipe
    let width: CGFloat
    var wash = true
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ZStack {
            if wash && theme.artStyle == .riso {
                ColorWash(hex: ColorWash.signature(of: recipe.look.colors), seed: InkRandom.hash(recipe.id), flecked: true)
                    .frame(width: width * 0.9, height: width * 0.9)
                    .offset(x: -width * 0.1, y: width * 0.2)
            }
            DrinkIllustration(recipe).environment(\.inkTheme, {
                var value = theme; value.watercolorBloom = wash; return value
            }())
        }
        .frame(width: width, height: width * 1.4)
    }
}
