import Catalog
import Ink
import SwiftUI
import WidgetKit

/// The body of the 今晚这一杯 widget, kept here so the design gallery can render it.
public struct TonightWidgetContent: View {
    public enum Size: Sendable { case small, medium }

    let size: Size
    let pick: Recipe?
    /// Drinks ready with no swap, and those ready only with one, as 今晚能调 counts them.
    let readyCount: Int
    let swapCount: Int
    let cabinetCount: Int
    @Environment(\.inkTheme) private var theme

    public init(size: Size, pick: Recipe?, readyCount: Int, swapCount: Int = 0, cabinetCount: Int) {
        self.size = size
        self.pick = pick
        self.readyCount = readyCount
        self.swapCount = swapCount
        self.cabinetCount = cabinetCount
    }

    public var body: some View {
        switch size {
        case .small: small
        case .medium: medium
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let pick {
                Text(L10n.tr("今晚这一杯")).font(InkFont.caption(11)).foregroundStyle(theme.accent)
                DrinkIllustration(pick)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scaleEffect(1.18, anchor: .bottom)
                Text(pick.name)
                    .widgetAccentable()
                    .font(InkFont.item(16))
                    .foregroundStyle(theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                empty
            }
        }
    }

    private var medium: some View {
        HStack(spacing: 14) {
            if let pick {
                DrinkIllustration(pick).frame(width: 86)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("今晚这一杯")).font(InkFont.caption(11.5)).foregroundStyle(theme.accent)
                    Text(pick.name)
                        .widgetAccentable()
                        .font(InkFont.title(22))
                        .foregroundStyle(theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    OriginalName(pick.name, original: pick.nameEn).font(InkFont.english(14)).foregroundStyle(theme.inkSoft).lineLimit(1)
                    Text(pick.tagline)
                        .font(InkFont.caption(12.5))
                        .foregroundStyle(theme.ink.opacity(0.82))
                        .lineLimit(2)
                        .padding(.top, 4)
                    Spacer(minLength: 0)
                    TonightCount(ready: readyCount, swaps: swapCount, numberColor: theme.accent)
                        .widgetAccentable()
                        .font(InkFont.caption(12))
                        .foregroundStyle(theme.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            } else {
                bottles(scale: 1.5)
                VStack(alignment: .leading, spacing: 6) {
                    // The title is said in full; the line under it is set smaller when the two don't fit.
                    Text(emptyTitle).font(InkFont.item(17)).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: L10n.tr("打开小酒单，把家里的酒圈出来，这里每天会出现一杯你能调的酒。"))
                        .font(InkFont.caption(12.5))
                        .foregroundStyle(theme.inkSoft)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var emptyTitle: String { cabinetCount == 0 ? L10n.tr("你家有哪些酒？") : L10n.tr("再添一两样，今晚就有得调") }

    private func bottles(scale: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 6 * scale) {
            BottleIllustration(vessel: .tallBottle, color: "#DCE8E4", seed: 1).frame(width: 24 * scale, height: 40 * scale)
            BottleIllustration(vessel: .squareBottle, color: "#C7843A", seed: 2).frame(width: 28 * scale, height: 46 * scale)
            BottleIllustration(vessel: .fruit, color: "#C5D86D", seed: 3).frame(width: 20 * scale, height: 33 * scale)
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            bottles(scale: 1)
            Spacer(minLength: 0)
            Text(emptyTitle)
                .font(InkFont.item(14))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "今晚能调 7 杯": drinks ready with no swap, as 今晚能调 counts them; when every one needs a swap, "换一样材料能调 3 杯".
public struct TonightCount: View {
    let ready: Int
    let swaps: Int
    let numberColor: Color?

    public init(ready: Int, swaps: Int, numberColor: Color? = nil) {
        self.ready = ready
        self.swaps = swaps
        self.numberColor = numberColor
    }

    public var body: some View {
        if ready == 0, swaps > 0 {
            CountText("换一样材料能调 {0} 杯", count: swaps, numberColor: numberColor)
        } else {
            CountText("今晚能调 {0} 杯", count: ready, numberColor: numberColor)
        }
    }
}
