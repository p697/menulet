import Catalog
import Ink
import Screens
import SwiftUI

/// A creation flow, presented once from either entry point. Navigation begins after this sheet dismisses.
struct MenuCreationSheet: View {
    /// How the drinks of a new menu are chosen.
    enum Way: String { case colours, ingredients, drinks }
    let choose: (Way) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    option(L10n.tr("在色谱上挑"), note: L10n.tr("照着颜色点几杯，凑成一份。"), icon: "circle.grid.3x3", way: .colours)
                    HandRule(seed: 140, color: theme.inkFaint)
                    option(L10n.tr("从原料开始"), note: L10n.tr("选好这次的材料，再挑能调的酒。"), icon: "shippingbox", way: .ingredients)
                    HandRule(seed: 141, color: theme.inkFaint)
                    option(L10n.tr("直接选酒"), note: L10n.tr("加入喜欢的配方，也可以现场新建特调。"), icon: "menucard", way: .drinks)
                }
                .padding(.horizontal, 24).padding(.vertical, 12)
            }
            .background(PaperBackground())
            .barName(L10n.tr("新建酒单"))
            .toolbarBackground(.hidden, for: .navigationBar)
            .sheetCloseButton { dismiss() }
        }
        .localizedInterface()
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground { PaperBackground() }
    }

    private func option(_ title: String, note: String, icon: String, way: Way) -> some View {
        Button { choose(way) } label: {
            HStack(alignment: .center, spacing: 14) {
                if !typeSize.isAccessibilitySize {
                    if CoastArt.available {
                        FolioPlate(way == .ingredients ? "post0" : way == .drinks ? "post3" : "post1")
                            .frame(width: 70, height: 56)
                            .accessibilityHidden(true)
                    } else {
                        Image(systemName: icon).font(.system(size: 25, weight: .regular)).frame(width: 34)
                            .accessibilityHidden(true)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(InkFont.title(23))
                    Text(note).font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.inkSoft)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(theme.ink).padding(.vertical, 22).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title).accessibilityHint(note)
        .accessibilityIdentifier("menus.create-" + way.rawValue)
    }
}
