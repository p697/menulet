import Catalog
import Ink
import SwiftUI

/// Shared artwork for signature menus.
struct SignatureDrinkArtwork: View {
    let recipe: Recipe
    let width: CGFloat
    var wash = true
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let printed = FolioDrink.hasPlate(for: recipe, theme: theme)
        FolioDrink(recipe: recipe, wash: wash)
            .frame(width: printed ? width * 1.2 : width, height: width * 1.4, alignment: .bottom)
            .frame(width: width)
    }
}
