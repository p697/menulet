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
    var page = 0
    /// Told the height of the whole page, of 440 across.
    var measured: ((CGFloat) -> Void)?
    @State private var heights: [DrinkMenu.PosterStyle: CGFloat] = [:]
    /// The painting before this one stays up until this one is dry.
    @State private var standing: DrinkMenu.PosterStyle?
    @State private var isDry = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        let width = DrinkMenuArtPage.size.width, style = menu.selectedPosterStyle, height = heights[standing ?? style] ?? 634
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                if small {
                    print(style, in: geometry.size).blankUntilDrawn()
                } else {
                    print(style, in: geometry.size)
                        .environment(\.paintsUnseen, standing != nil)
                        .backgroundPreferenceValue(MenuDrying.self) { wet in
                            Color.clear.onChange(of: wet == 0, initial: true) { _, done in isDry = done }
                        }
                }
                if let standing {
                    print(standing, in: geometry.size)
                        .transformPreference(MenuNameFrames.self) { $0 = [:] }
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .aspectRatio(width / height, contentMode: .fit)
        .clipped()
        .compositingGroup()
        .shadow(color: .black.opacity(theme.isNight ? 0.3 : 0.16), radius: small ? 3 : 8, x: 1, y: small ? 2 : 5)
        .contentShape(.rect)
        .accessibilityHidden(true)
        .onChange(of: style) { old, _ in if !small, standing == nil { standing = old } }
        .onChange(of: height, initial: true) { measured?(height) }
        .task(id: Covered(style: style, by: standing, dry: isDry)) {
            guard standing != nil else { return }
            // Paint that never comes must not hold the page for ever.
            if !isDry, (try? await Task.sleep(for: .seconds(8))) == nil { return }
            withAnimation(.easeInOut(duration: 0.35)) { standing = nil }
        }
    }

    private struct Covered: Equatable { let style: DrinkMenu.PosterStyle, by: DrinkMenu.PosterStyle?, dry: Bool }

    private func print(_ style: DrinkMenu.PosterStyle, in size: CGSize) -> some View {
        var menu = menu
        menu.selectedPosterStyle = style
        let width = DrinkMenuArtPage.size.width
        return DrinkMenuArtPage(menu: menu, catalog: catalog, page: page)
            .environment(\.layoutDirection, direction)
            .environment(\.menuPress, isStatic ? MenuPress() : small ? .cover : .page)
            .allowsHitTesting(false)
            .frame(width: width)
            // Its height is rounded to the screen where it stands, and where it stands follows from its height: a
            // change under a point is that rounding, and answering it would never end.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { new in
                if abs(new - (heights[style] ?? 634)) >= 1 { heights[style] = max(1, new) }
            }
            .scaleEffect(size.width / width, anchor: .topLeading)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .id(style)
    }
}

extension View {
    /// Among others a picture is a blank sheet until its glasses stand on it. A bare ground alone would look like a hole.
    func blankUntilDrawn() -> some View { modifier(BlankUntilDrawn()) }
}

private struct BlankUntilDrawn: ViewModifier {
    @State private var isDrawn: Bool?
    @Environment(\.isStaticRender) private var isStatic

    func body(content: Content) -> some View {
        content
            // What comes while the sheet is blank comes with it. The paint after the glasses dries in over them.
            .environment(\.paintsUnseen, isDrawn != true)
            .opacity(isDrawn == true || isStatic ? 1 : 0)
            .background { InkTheme.day.paperShade }
            .backgroundPreferenceValue(MenuBare.self) { bare in
                Color.clear.onChange(of: bare == 0, initial: true) { _, done in
                    // One that was there to begin with is simply there.
                    withAnimation(isDrawn == nil ? nil : .easeOut(duration: 0.3)) { isDrawn = done }
                }
            }
    }
}

/// A month's window. Until something is poured it is a sheet nobody has painted on.
struct MonthPicture: View {
    let page: MonthPage
    let catalog: Catalog
    var small = false
    /// How many glasses it had when it was last seen in another arrangement.
    var before: Int?
    @Environment(\.inkTheme) private var theme

    var body: some View {
        if page.painted.isEmpty {
            Rectangle().fill(theme.ink.opacity(0.025))
                .overlay { HandFrame(seed: UInt64(page.id), color: theme.inkFaint) }
                .aspectRatio(440.0 / 634, contentMode: .fit)
                .accessibilityHidden(true)
        } else {
            MenuPicture(menu: page.painting(in: catalog), catalog: catalog, small: small).environment(\.monthBefore, before)
        }
    }
}
