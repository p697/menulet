import Catalog
import SwiftUI

/// The source paper differs from the surrounding page. By day a luminance matte keeps ink transparent even inside a
/// button, scroll view or animated compositing group; by night `NightPrint` lifts the drink off its paper.
public struct FolioPlate: View {
    let key: String
    @Environment(\.inkTheme) private var theme

    public init(_ key: String) { self.key = key }

    /// Match a particular edition, not just the family of drinks. A saved snapshot
    /// may keep its catalog ID after editing the ingredients or the presentation. Its colours are not compared: they are
    /// measured from the print and corrected with it, and an old journal page keeps its picture.
    public nonisolated static func original(for recipe: Recipe) -> String? {
        guard !recipe.isPersonal, CoastArt.hasPortrait(recipe.id),
              let original = Catalog.shared.recipe(recipe.id),
              recipe.glass == original.glass, recipe.ice == original.ice,
              recipe.garnish == original.garnish,
              recipe.items == original.items else { return nil }
        return recipe.id
    }

    /// The picture of any drink: the finished plate, or one put together from the same hand's glass, ice and fruit.
    public nonisolated static func picture(_ recipe: Recipe) -> String? {
        original(for: recipe) ?? (CoastArt.available ? OwnPlate.key(DrinkSpec(recipe)) : nil)
    }

    /// Puts the pictures of these drinks together ahead of a page that is drawn in one go.
    public static func prepare(_ recipes: [Recipe]) async {
        for key in Set(recipes.compactMap(picture)) where key.hasPrefix("own-") { _ = await CoastArt.developOwn(key, small: false) }
    }

    public init(_ recipe: Recipe) { key = Self.picture(recipe) ?? recipe.id }

    public var body: some View {
        let isOwn = key.hasPrefix("own-")
        let source = Group { if isOwn { OwnSheet(key: key) } else { CoastArt(key) } }.scaledToFit()
        if key.hasPrefix("tool-") {
            // The cutout tools already carry alpha, including white icing and paper highlights.
            source
        } else if theme.isNight {
            NightPlate(key: key).id(isOwn ? "own" : key)
        } else {
            // Keep the pale washes and thin glass strokes. A multiply blend alone
            // leaves an opaque rectangle when SwiftUI draws the image in isolation.
            source.mask {
                source.colorInvert().brightness(0.386).contrast(7).blur(radius: 0.15).luminanceToAlpha()
            }
        }
    }
}

private struct Wanted: Hashable { let key: String, small: Bool? }

/// The picture on its paper. One that has to be put together first is made away from the page and laid on when it is there;
/// until then the drink as it was stays, so that a preview does not blink with every tap.
private struct OwnSheet: View {
    let key: String
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.displayScale) private var scale
    @State private var small: Bool?
    @State private var made: CGImage?

    var body: some View {
        let image = CoastArt.own(key, small: small ?? false, now: isStatic) ?? made
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image { Image(decorative: image, scale: 1).resizable().interpolation(.high).transition(.opacity) }
            }
            .onGeometryChange(for: Bool.self) { max($0.size.width, $0.size.height) * scale <= CGFloat(NightPrint.smallSide) } action: { small = $0 }
            .accessibilityHidden(true)
            .task(id: Wanted(key: key, small: small)) {
                guard let small, let print = await CoastArt.developOwn(key, small: small), !Task.isCancelled else { return }
                withAnimation(image == nil ? .easeOut(duration: 0.2) : nil) { made = print }
            }
    }
}

/// Comes up out of the dark once it is made; a page drawn to be saved waits for it.
private struct NightPlate: View {
    let key: String
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.displayScale) private var scale
    /// A row of a list keeps a small print: the full one is sixteen times the row's own pixels.
    @State private var small: Bool?
    @State private var made: CGImage?

    var body: some View {
        // Until the plate is measured, whatever is at hand; a changed drink waits for its picture behind the one before.
        let image = CoastArt.night(key, small: small ?? false, now: isStatic) ?? made
        Color.clear
            .aspectRatio(CoastArt.proportion(key), contentMode: .fit)
            .overlay {
                if let image { Image(decorative: image, scale: 1).resizable().interpolation(.high).transition(.opacity) }
            }
            .onGeometryChange(for: Bool.self) { max($0.size.width, $0.size.height) * scale <= CGFloat(NightPrint.smallSide) } action: { small = $0 }
            .accessibilityHidden(true)
            .task(id: Wanted(key: key, small: small)) {
                guard let small, let print = await CoastArt.developNight(key, small: small), !Task.isCancelled else { return }
                withAnimation(image == nil ? .easeOut(duration: 0.25) : nil) { made = print }
            }
    }
}
