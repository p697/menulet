import Catalog
import Engine
import Ink
import SwiftUI

/// The top of a menu's first printed page, drawn live from the same page the preview and export use, so the
/// shelf never shows a picture the poster doesn't have. A first page longer than six drinks is cut to its first six:
/// the cover costs the same for a hundred-drink sheet as for a short one.
struct MenuCover: View {
    /// Width to height of the visible part of the page.
    static let aspect: CGFloat = 1 / 1.3
    static let drinks = 6

    let menu: DrinkMenu
    let catalog: Catalog
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let (cover, cut) = Self.cover(of: menu, in: catalog)
        let page = DrinkMenuArtPage.size.width
        // Scale the printed page from its top left corner; Arabic still lays out right to left inside the page.
        GeometryReader { geometry in
            DrinkMenuArtPage(menu: cover, catalog: catalog, page: 0, hidesStickers: cut)
                .environment(\.layoutDirection, direction)
                .environment(\.menuPress, .cover)
                // The page's drinks answer taps in the studio; here the whole cover is one button.
                .allowsHitTesting(false)
                .frame(width: page, height: page / Self.aspect, alignment: .top)
                // A short page (a draft) runs on into the same sheet below its footer.
                .background { MenuPaper(paper: menu.selectedPaper).environment(\.inkTheme, menu.selectedPaper.theme) }
                .clipped()
                .blankUntilDrawn()
                .scaleEffect(geometry.size.width / page, anchor: .topLeading)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .environment(\.layoutDirection, .leftToRight)
        .aspectRatio(Self.aspect, contentMode: .fit)
        .clipped()
        .overlay(Rectangle().strokeBorder(theme.ink.opacity(theme.isNight ? 0.3 : 0.18), lineWidth: 0.5))
        .compositingGroup()
        .shadow(color: .black.opacity(theme.isNight ? 0.3 : 0.13), radius: 5, x: 1.5, y: 3.5)
        .contentShape(.rect)
        .accessibilityHidden(true)
    }

    /// The first page as printed, or its first drinks on a single page when that page is long.
    static func cover(of menu: DrinkMenu, in catalog: Catalog) -> (DrinkMenu, cut: Bool) {
        let first = menu.artworkPages(in: catalog).first ?? []
        guard first.count > drinks else { return (menu, false) }
        var copy = menu
        copy.drinks = Array(first.prefix(drinks))
        copy.designOptions.longImage = false
        copy.designOptions.pageCount = 1
        return (copy, true)
    }
}
