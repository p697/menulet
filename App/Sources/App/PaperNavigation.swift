import Catalog
import Ink
import SwiftUI

/// Three destinations, printed on the page. An open book keeps the labels on the browsing side.
struct PaperNavigation: View {
    enum Page: Int { case mix, colours, menus }
    let page: Page
    @Environment(Router.self) private var router
    @Environment(\.inkTheme) private var theme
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
        .padding(.horizontal, 21)
        .padding(.vertical, 5)
        .frame(maxWidth: 900)
        .frame(width: fold?.lowerBound)
        .frame(maxWidth: .infinity, alignment: fold == nil ? .center : .leading)
        .background(PaperBackground())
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
                .foregroundStyle(selected ? theme.ink : theme.inkSoft)
                .lineLimit(1).minimumScaleFactor(0.7)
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
        VStack(spacing: 0) {
            self.frame(maxWidth: .infinity, maxHeight: .infinity)
            PaperNavigation(page: page)
        }
    }
}
