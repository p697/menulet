import Catalog
import Engine
import Ink
import SwiftUI

/// A menu's first page, whole, at any width. `MenuCover` cuts every cover to one shape for the shelf; a month and an evening
/// are pictures, and are never cut.
struct MenuPicture: View {
    let menu: DrinkMenu
    let catalog: Catalog
    /// Small on a wall of others, or the one being looked at.
    var small = false
    @State private var height: CGFloat = 634
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let page = DrinkMenuArtPage.size.width
        GeometryReader { geometry in
            DrinkMenuArtPage(menu: menu, catalog: catalog, page: 0)
                .environment(\.layoutDirection, direction)
                .environment(\.menuPress, small ? .cover : .page)
                .allowsHitTesting(false)
                .frame(width: page)
                // Its height is rounded to the screen where it stands, and where it stands follows from its height: a
                // change under a point is that rounding, and answering it would never end.
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if abs($0 - height) >= 1 { height = max(1, $0) } }
                .scaleEffect(geometry.size.width / page, anchor: .topLeading)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .environment(\.layoutDirection, .leftToRight)
        .aspectRatio(page / height, contentMode: .fit)
        .clipped()
        .compositingGroup()
        .shadow(color: .black.opacity(theme.isNight ? 0.3 : 0.16), radius: small ? 3 : 8, x: 1, y: small ? 2 : 5)
        .contentShape(.rect)
        .accessibilityHidden(true)
    }
}

/// A month's window. Until something is poured it is a sheet nobody has painted on.
struct MonthPicture: View {
    let page: MonthPage
    let catalog: Catalog
    var small = false
    @Environment(\.inkTheme) private var theme

    var body: some View {
        if page.painted.isEmpty {
            Rectangle().fill(theme.ink.opacity(0.025))
                .overlay { HandFrame(seed: UInt64(page.id), color: theme.inkFaint.opacity(small ? 0.6 : 1)) }
                .aspectRatio(440.0 / 634, contentMode: .fit)
                .accessibilityHidden(true)
        } else {
            MenuPicture(menu: page.painting(in: catalog), catalog: catalog, small: small)
        }
    }
}
