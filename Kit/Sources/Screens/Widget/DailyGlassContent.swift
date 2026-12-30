import Catalog
import Ink
import SwiftUI
import WidgetKit

/// The day's glass on the Home Screen: empty until it is poured in the app. Kept here so the design gallery can render it.
public struct DailyGlassContent: View {
    public enum Size: Sendable { case small, medium }

    let size: Size
    let drink: Recipe?
    let isPoured: Bool
    @Environment(\.inkTheme) private var theme

    public init(size: Size, drink: Recipe?, isPoured: Bool) {
        (self.size, self.drink, self.isPoured) = (size, drink, isPoured)
    }

    public var body: some View {
        switch size {
        case .small:
            VStack(spacing: 4) {
                glass.frame(maxWidth: .infinity, maxHeight: .infinity)
                name(16)
            }
        case .medium:
            HStack(spacing: 18) {
                glass.frame(width: 92)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.tr("今天")).font(InkFont.caption(12)).foregroundStyle(theme.accent)
                    name(23)
                    if let drink {
                        OriginalName(drink.name, original: drink.nameEn).font(InkFont.english(14)).foregroundStyle(theme.inkSoft).lineLimit(1)
                        Text(drink.tagline).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).lineLimit(2).padding(.top, 5)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private var glass: some View {
        if let drink, isPoured {
            DrinkIllustration(drink)
        } else {
            JournalEmptyGlass(drink?.glass ?? .coupe).saturation(0).opacity(theme.isNight ? 0.8 : 0.72).accessibilityHidden(true)
        }
    }

    private func name(_ size: CGFloat) -> some View {
        Text(verbatim: drink?.name ?? L10n.tr("今晚喝点什么？"))
            .widgetAccentable()
            .font(InkFont.item(size)).foregroundStyle(theme.ink)
            .lineLimit(drink == nil ? 2 : 1).minimumScaleFactor(0.65)
            .accessibilityValue(drink == nil || isPoured ? "" : L10n.tr("今天还没倒"))
    }
}
