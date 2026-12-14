import Catalog
import Ink
import SwiftUI

extension DrinkMenu {
    /// A scene for the host's menu, derived from its drinks. No document migration or
    /// new persisted selection is needed. Keep the starter editions visually distinct.
    var frontispiece: String {
        switch id {
        case DefaultDrinkMenus.easy.id: return "post1"
        case DefaultDrinkMenus.cola.id: return "post0"
        case DefaultDrinkMenus.classics.id: return "post2"
        default:
            guard let first = drinks.first?.snapshot.recipe else { return "post3" }
            if first.flavors.contains(.citrus) || first.flavors.contains(.fruity) { return "post0" }
            if first.flavors.contains(.fizzy) || first.flavors.contains(.refreshing) { return "post1" }
            return first.method == .shake ? "post3" : "post2"
        }
    }
}

/// A reader can get to any of their most recent menus without navigating the library.
struct HomeMenuRack: View {
    let menus: [DrinkMenu]
    let open: (DrinkMenu) -> Void
    let seeAll: () -> Void
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L10n.tr("今晚的酒单"))
                    .font(InkFont.headline(21))
                    .accessibilityAddTraits(.isHeader)
                    .layoutPriority(1)
                if L10n.showsEnglishEcho("House menus"), typeSize <= .large {
                    Text(verbatim: "House menus")
                        .font(InkFont.english(17))
                        .foregroundStyle(theme.inkSoft)
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                Button(action: seeAll) {
                    HStack(spacing: 5) {
                        Text(L10n.tr("全部")).font(InkFont.item(15))
                        Image(systemName: "arrow.forward").font(.system(size: 12))
                    }
                    .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                }
                .foregroundStyle(theme.accent)
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("全部酒单"))
                .accessibilityIdentifier("home.menus")
            }
            InkScroll(.horizontal) {
                HStack(alignment: .top, spacing: 13) {
                    ForEach(menus) { menu in
                        Button { open(menu) } label: { HouseCover(menu: menu) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.count("{1}，{0} 杯", menu.drinks.count, menu.displayTitle))
                            .accessibilityIdentifier("home.menu.\(menu.id)")
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, isStatic ? 22 : 0)
                .padding(.vertical, 2)
            }
            .contentMargins(.horizontal, 22, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .padding(.horizontal, -22)
        }
        .foregroundStyle(theme.ink)
    }
}

private struct HouseCover: View {
    let menu: DrinkMenu
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 216
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 4) {
            if CoastArt.available {
                FolioPlate(menu.frontispiece)
                    .frame(height: 104)
            } else if let recipe = menu.drinks.first?.snapshot.recipe {
                DrinkIllustration(recipe).frame(height: 104)
            }
            Text(verbatim: menu.displayTitle)
                .font(InkFont.title(19))
                .multilineTextAlignment(.center)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                if menu.isPinned { Image(systemName: "pin.fill").font(.system(size: 10)) }
                if menu.isDraft { Text(L10n.tr("草稿")) }
                else { CountText("{0} 杯", count: menu.drinks.count) }
            }
            .font(InkFont.caption(13))
            .foregroundStyle(theme.inkSoft)
        }
        .padding(.horizontal, 12).padding(.vertical, 14)
        .frame(width: min(width, 280))
        // A translated or personal title may need another line. Keep its count
        // inside the print border even if the first cover is shorter.
        .fixedSize(horizontal: false, vertical: true)
        .overlay(Rectangle().strokeBorder(theme.ink.opacity(0.36), lineWidth: 0.6))
        .overlay(Rectangle().strokeBorder(theme.ink.opacity(0.24), lineWidth: 0.6).padding(4))
        .contentShape(.rect)
    }
}
