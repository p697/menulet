import Catalog
import Ink
import SwiftUI

/// Three destinations, printed on the page. An open book keeps the labels on the browsing side.
struct PaperNavigation: View {
    enum Page: Int { case mix, colours, menus }
    let page: Page
    @Environment(Router.self) private var router
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var fold: ClosedRange<CGFloat>?

    var body: some View {
        Group {
            if router.tab == (page == .menus ? .drinkMenus : .menu) {
                labels
            } else {
                Color.clear.frame(height: 54)
            }
        }
    }

    private var labels: some View {
        HStack(spacing: 0) {
            word(.mix, L10n.tr("调酒"), id: page == .colours ? "colours.close" : "paper.mix", edge: .leading)
            word(.colours, L10n.tr("色谱"), id: page == .menus ? "chapter.back" : page == .mix ? "home.colours" : "paper.colours", edge: .center)
            word(.menus, L10n.tr("酒单"), id: page == .menus ? "paper.menus" : "colours.drinkMenus", edge: .trailing)
        }
        // Three words share one line, so they stop growing where the longest would be cut.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 21)
        .padding(.vertical, 5)
        .frame(maxWidth: 900)
        .frame(width: fold?.lowerBound)
        .frame(maxWidth: .infinity, alignment: fold == nil ? .center : .leading)
        .background { if typeSize.isAccessibilitySize { PaperBackground() } }
        .readsFold($fold, leaving: 320)
    }

    private func word(_ target: Page, _ title: String, id: String, edge: Alignment) -> some View {
        let selected = page == target
        return Button {
            guard !selected else { return }
            switch target {
            case .mix:
                router.selectTab(.menu)
                router.paths[.menu] = []
            case .colours:
                if router.tab == .menu {
                    // On a wide iPad the recipe beside this browser belongs to the same chapter.
                    router.push(.colours, in: .menu)
                } else { router.backToColours() }
            case .menus: router.selectTab(.drinkMenus)
            }
        } label: {
            Text(verbatim: title)
                .font(selected ? InkFont.item(19) : InkFont.body(18))
                .foregroundStyle(selected ? theme.ink : page == .mix ? theme.lamplit : theme.inkSoft)
                .lineLimit(1).minimumScaleFactor(0.5)
                .overlay(alignment: .bottom) {
                    if selected {
                        PaintStroke(RGB(hex: theme.isNight ? "#E7986C" : "#AE4028"), seed: target.rawValue + 81)
                            .frame(height: 6).offset(y: 7).accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: edge).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension View {
    func paperNavigation(_ page: PaperNavigation.Page) -> some View {
        // The painted sheet runs to the foot of the screen, and the three words are printed on it.
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) { PaperNavigation(page: page) }
    }
}
