import Catalog
import Ink
import SwiftUI

/// A creation flow, presented once from either entry point. Navigation begins after this sheet dismisses.
struct MenuCreationSheet: View {
    let choose: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    option(L10n.tr("从原料开始"), note: L10n.tr("选好这次的材料，再挑能调的酒。"), icon: "shippingbox", ingredients: true)
                    HandRule(seed: 141, color: theme.inkFaint)
                    option(L10n.tr("直接选酒"), note: L10n.tr("加入喜欢的配方，也可以现场新建特调。"), icon: "menucard", ingredients: false)
                }
                .padding(.horizontal, 24).padding(.vertical, 12)
            }
            .background(PaperBackground())
            .navigationTitle(L10n.tr("新建酒单")).navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .sheetCloseButton { dismiss() }
        }
        .localizedInterface()
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground { PaperBackground() }
    }

    private func option(_ title: String, note: String, icon: String, ingredients: Bool) -> some View {
        Button { choose(ingredients) } label: {
            HStack(alignment: .center, spacing: 14) {
                if !typeSize.isAccessibilitySize {
                    if CoastArt.available {
                        FolioPlate(ingredients ? "post0" : "post3")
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
        .accessibilityIdentifier(ingredients ? "menus.create-ingredients" : "menus.create-drinks")
    }
}
