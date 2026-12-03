import Catalog
import Ink
import SwiftUI

enum Brand {
    static var name: String { L10n.tr("小酒单") }
    static let wordmark = "Menulet"
    static let english = "Home bar menu"
}

/// One horizontal wordmark across languages; Chinese keeps its local name alongside it.
struct BrandWordmark: View {
    var size: CGFloat = 30
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 10) { words }
            VStack(alignment: .leading, spacing: 4) { words }
        }
        .foregroundStyle(theme.ink)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Brand.name)
    }

    @ViewBuilder private var words: some View {
        Text(verbatim: Brand.wordmark)
            .font(.custom(InkFont.serif, size: size, relativeTo: .title2))
            .fixedSize()
        if L10n.isChinese {
            Text(verbatim: Brand.name).font(InkFont.caption(size * 0.46)).fixedSize()
        }
    }
}

/// The welcome and about pages share the same mark, with a vertical fallback for large text.
struct BrandSignature: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                BrandMark().frame(width: 44, height: 44)
                BrandWordmark()
            }
            VStack(alignment: .leading, spacing: 8) {
                BrandMark().frame(width: 44, height: 44)
                BrandWordmark()
            }
        }
    }
}
