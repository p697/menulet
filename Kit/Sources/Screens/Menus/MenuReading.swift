import Catalog
import Engine
import Ink
import SwiftUI

/// Keep both leaves on one paper. A real crease takes precedence. An uncreased
/// canvas only opens a second leaf if one full-height print and its notes both fit.
@MainActor struct MenuFacing {
    let size: CGSize
    let fold: PaperFold
    /// Drops spread onto the paper beside their page, so they get a wider column.
    var style: DrinkMenu.PosterStyle = .dusk
    static let room = 1.33

    private var natural: CGFloat {
        max(320, size.height * DrinkMenuArtPage.size.width / DrinkMenuArtPage.size.height)
    }
    private var open: Bool { fold.span == nil && fold.bend == nil && size.width >= natural + 398 }
    var divided: Bool { open || fold.span != nil || fold.bend != nil }
    var artWidth: CGFloat? { fold.span?.lowerBound ?? (open ? column : nil) }
    private var column: CGFloat { style == .swatch ? max(natural, min(natural * Self.room, size.width - 434)) : natural }
    var spreadWidth: CGFloat { open ? column + 540 : .infinity }
    var layout: AnyLayout {
        if open || fold.span != nil { return AnyLayout(HStackLayout(spacing: open ? 36 : 0)) }
        return AnyLayout(VStackLayout(spacing: 0))
    }
}

struct MenuReading: View {
    let menu: DrinkMenu
    let catalog: Catalog
    let drinks: [DrinkMenu.Drink]
    var chosen: UUID?
    let position: Int
    let count: Int
    let isStart: Bool
    let isEnd: Bool
    let write: (() -> Void)?
    let select: (DrinkMenu.Drink) -> Void
    let turn: (Bool) -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            navigation
            InkScroll {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(drinks) { drink in
                        listing(drink)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 17)
            }
            .id(drinks.first?.id)
        }
        .buttonStyle(.plain)
    }

    private var navigation: some View {
        let first = position == 0 && isStart
        let last = position + 1 == count && isEnd
        return HStack(alignment: .center, spacing: 3) {
            VStack(alignment: .leading, spacing: 5) {
                Button { write?() } label: {
                    Text(verbatim: menu.displayTitle)
                        .font(InkFont.title(30))
                        .lineLimit(2).minimumScaleFactor(0.78).multilineTextAlignment(.leading)
                        .contentShape(.rect)
                }
                .disabled(write == nil)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("menus.read-title")
                Text(verbatim: L10n.count("{0} 杯", menu.drinks.count))
                    .font(InkFont.caption(15)).foregroundStyle(theme.inkSoft)
            }
            Spacer(minLength: 7)
            Button { turn(false) } label: {
                Image(systemName: "arrow.backward").frame(width: 44, height: 44).contentShape(.rect)
            }
            .disabled(first)
            .opacity(first ? 0.3 : 1)
            .accessibilityLabel(L10n.tr("上一张"))
            .accessibilityIdentifier("menus.previous")
            Button { turn(true) } label: {
                Image(systemName: "arrow.forward")
                    .frame(width: 44, height: 44).contentShape(.rect)
            }
            .disabled(last)
            .opacity(last ? 0.3 : 1)
            .accessibilityLabel(L10n.tr("下一张"))
            .accessibilityIdentifier("menus.next")
        }
        .font(.system(size: 17, weight: .light))
        .padding(.leading, 24).padding(.trailing, 10)
        .padding(.top, 32).padding(.bottom, 10)
    }

    private func listing(_ drink: DrinkMenu.Drink) -> some View {
        let entry = MenuEntry(drink, in: menu, catalog: catalog)
        return Button { select(drink) } label: {
            HStack(alignment: .top, spacing: 14) {
                entry.watercolour.mask { CoastArt("menu-bloom-0") }
                    .frame(width: 22, height: 22).padding(.top, 3)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: entry.name).font(InkFont.item(21)).foregroundStyle(chosen == drink.id ? theme.accent : theme.ink)
                    Text(verbatim: entry.composition)
                        .font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                    let friends = menu.friends(for: drink.id)
                    if !friends.isEmpty { Text(verbatim: friends.joined(separator: L10n.listSeparator)).font(InkFont.body(15)).foregroundStyle(theme.accent) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .accessibilityAddTraits(chosen == drink.id ? .isSelected : [])
        .accessibilityIdentifier("menus.read.\(drink.id)")
    }
}
