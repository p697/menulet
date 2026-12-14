import Catalog
import Engine
import Ink
import SwiftUI

/// The plain list uses the same document options and unbounded text layout as the illustrated templates.
public struct DrinkMenuPoster: View {
    public static let width: CGFloat = 440
    let menu: DrinkMenu
    let catalog: Catalog
    let showsHeaderAndFooter: Bool
    @Environment(\.inkTheme) private var interfaceTheme
    @Environment(\.menuTypography) private var typography
    public init(menu: DrinkMenu, catalog: Catalog, showsHeaderAndFooter: Bool = true) {
        self.menu = menu; self.catalog = catalog; self.showsHeaderAndFooter = showsHeaderAndFooter
    }

    public var body: some View {
        ClassicDrinkMenuPoster(menu: menu, catalog: catalog, showsHeaderAndFooter: showsHeaderAndFooter)
            .environment(\.inkTheme, menu.artworkTheme(following: interfaceTheme))
            .environment(\.menuTypography, MenuTypography(scale: menu.designOptions.textScale, spacing: menu.designOptions.spacing,
                strength: menu.designOptions.showsStrength, measures: menu.showsMeasures, select: typography.select))
            .environment(\.colorScheme, menu.selectedPaper.theme.isNight ? .dark : .light)
            .dynamicTypeSize(.large)
            .environment(\.isStaticRender, true)
    }
}

private struct ClassicDrinkMenuPoster: View {
    let menu: DrinkMenu
    let catalog: Catalog
    let showsHeaderAndFooter: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.menuTypography) private var typography

    var body: some View {
        VStack(spacing: 0) {
            if showsHeaderAndFooter && menu.designOptions.showsTitle { VStack(spacing: 12) {
                Text(menu.displayTitle).font(InkFont.menuTitle(34)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if !menu.subtitle.isEmpty {
                    Text(menu.subtitle).font(InkFont.menuBody(14)).foregroundStyle(theme.inkSoft)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                if let date = menu.date {
                    Text(verbatim: L10n.date(date, template: "yMMMd")).font(InkFont.menuBody(12)).foregroundStyle(theme.inkSoft)
                }
            }.padding(.bottom, 24) }
            HandRule(seed: 71, color: theme.inkSoft)
            VStack(spacing: 0) {
                ForEach(Array(menu.drinks.enumerated()), id: \.element.id) { index, drink in
                    let entry = MenuEntry(drink, in: menu, catalog: catalog)
                    if index > 0 { HandRule(seed: UInt64(index + 10), color: theme.inkFaint) }
                    HStack(alignment: .center, spacing: 18) {
                        FolioDrink(recipe: entry.recipe, wash: false).frame(width: 60, height: 92)
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(verbatim: String(format: "%02d", index + 1)).font(InkFont.menuBody(11 * typography.scale)).foregroundStyle(theme.inkSoft)
                                Text(entry.name).font(InkFont.menuTitle(23 * typography.scale)).fixedSize(horizontal: false, vertical: true)
                            }
                            if entry.personal || typography.strength {
                                HStack(spacing: 8) {
                                    if entry.personal { Text(L10n.tr("特调")).foregroundStyle(theme.accent) }
                                    if typography.strength { Text(entry.strength).foregroundStyle(theme.inkSoft) }
                                }.font(InkFont.menuBody(12 * typography.scale))
                            }
                            Text(amounts: entry.composition, size: 13 * typography.scale, artwork: true)
                                .font(InkFont.menuBody(13 * typography.scale)).foregroundStyle(theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            if let note = entry.note {
                                Text(note).font(InkFont.menuBody(13 * typography.scale)).foregroundStyle(theme.inkSoft)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 23 * typography.spacing)
                    .contentShape(.rect)
                    .onTapGesture { typography.select?(entry.id) }
                }
            }
            if typography.strength {
                Text(L10n.tr("酒精度为估算值，实际随用料和融水变化。"))
                    .font(InkFont.menuBody(10)).foregroundStyle(theme.inkSoft).padding(.top, 15).padding(.bottom, 20)
            }
            if showsHeaderAndFooter && !menu.designOptions.showsTitle, let date = menu.date {
                Text(verbatim: L10n.date(date, template: "yMMMd"))
                    .font(InkFont.menuBody(12)).foregroundStyle(theme.inkSoft).padding(.bottom, 14)
            }
            if showsHeaderAndFooter { ShareSignature() }
        }
        .padding(.horizontal, 30).padding(.vertical, showsHeaderAndFooter ? 30 : 0)
        .frame(width: DrinkMenuPoster.width)
        .foregroundStyle(theme.ink).background(MenuPaper(paper: menu.selectedPaper))
        .overlay { if showsHeaderAndFooter { HandFrame(seed: 193, color: theme.inkFaint).padding(10) } }
        .fixedSize(horizontal: false, vertical: true)
        .dynamicTypeSize(.large)
        .environment(\.isStaticRender, true)
    }
}
