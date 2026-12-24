import Catalog
import Ink
import SwiftUI

/// The phone's four chapters: a paper bar under the page, or side tabs down the strip iPhone Duo keeps for controls.
struct ChapterTabs: View {
    var vertical = false
    @Environment(Router.self) private var router
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if vertical {
                VStack(spacing: 4) { chapters }
            } else {
                HStack(spacing: 0) { chapters }
                    .padding(.horizontal, 19).padding(.top, 5)
                    .background(PaperBackground().ignoresSafeArea(edges: .bottom))
                    .overlay(alignment: .top) { Divider().padding(.horizontal, 19) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("studio.tabs")
    }

    @ViewBuilder private var chapters: some View {
        chapter(.menu, "酒谱", "StudioHome")
        chapter(.counter, "调酒台", "StudioLab")
        chapter(.drinkMenus, "酒单", "StudioMenu")
        chapter(.journal, "收藏", "StudioFav")
    }

    private func chapter(_ tab: AppTab, _ title: String, _ icon: String) -> some View {
        let selected = router.phoneSelection == tab
        // The strip is too narrow for the largest type; a long press shows the name instead.
        let iconOnly = vertical && typeSize.isAccessibilitySize
        return Button { router.selectPhoneTab(tab) } label: {
            VStack(spacing: 3) {
                Image(icon).renderingMode(.template).resizable().scaledToFit().frame(width: 25, height: 25)
                if !iconOnly {
                    Text(L10n.tr(title)).font(InkFont.body(13)).lineLimit(2).minimumScaleFactor(0.8)
                        .multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(selected ? theme.accent : theme.inkSoft)
            .frame(maxWidth: .infinity, minHeight: vertical ? 58 : 53).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.tr(title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label { Text(L10n.tr(title)) } icon: { Image(icon) }
        }
        .accessibilityIdentifier("studio.tab." + tab.rawValue)
    }
}

/// Side tabs at the foot of the system's strip, below its toolbar. The strip lies in the horizontal safe area, on the
/// same physical side in every language, so its inset says where it is.
struct SideTabs: View {
    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let trailing = insets.trailing >= insets.leading
            let strip = max(insets.trailing, insets.leading)
            if strip >= 44 {
                ChapterTabs(vertical: true)
                    .frame(width: strip)
                    .padding(trailing ? .trailing : .leading, -strip)
                    .padding(.bottom, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: trailing ? .bottomTrailing : .bottomLeading)
            }
        }
    }
}
