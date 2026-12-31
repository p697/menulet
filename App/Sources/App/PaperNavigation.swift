import Catalog
import Ink
import SwiftUI
import UIKit

/// Three destinations, printed on the page. An open book keeps the labels on the browsing side.
struct PaperNavigation: View {
    enum Page: Int { case mix, colours, menus }
    let page: Page
    @Environment(Router.self) private var router
    @Environment(AppModel.self) private var model
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            word(.mix, L10n.tr("今天"), id: page == .colours ? "colours.close" : "paper.mix", edge: .leading)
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
        // Words that run on under it fade out instead of being cut in the middle of a line.
        .background { if typeSize.isAccessibilitySize { PaperFade(edge: .bottom, length: 26).padding(.top, -26) } }
        .readsFold($fold, leaving: 320)
    }

    /// Open, the first page is there already, across the fold: it goes back to the day's own drink, or that one gives a nod. An empty
    /// glass is left as it is, for only a hand on it may pour.
    private func standToday() {
        router.selectTab(.menu)
        guard let recipe = model.picks.first.flatMap({ model.catalog.recipe($0.recipe) }), let drink = PaintDrink.of(recipe, catalog: model.catalog) else { return }
        let stage = PaintStage.shared
        if stage.drink?.id != drink.id { stage.turn(to: drink, direction: -1) } else if stage.poured > 0.05, !stage.isBusy { stage.nudge() }
    }

    private func word(_ target: Page, _ title: String, id: String, edge: Alignment) -> some View {
        let selected = page == target
        return Button {
            guard !selected else { return }
            if target == .mix, page == .colours, isOpenSpread { standToday(); return }
            PageTurn.fade(over: reduceMotion ? 0 : 0.24) {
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

/// The pages printed on the same paper take each other's place where they are. Whether one lies in a stack or beside it is
/// nothing to be seen, so the change is a cut and the window fades across it.
@MainActor enum PageTurn {
    static func fade(over duration: Double, _ change: () -> Void) {
        if duration > 0 {
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes where scene.activationState == .foregroundActive {
                let fade = CATransition()
                fade.type = .fade
                fade.duration = duration
                fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
                scene.keyWindow?.layer.add(fade, forKey: "page")
            }
        }
        var cut = Transaction()
        cut.disablesAnimations = true
        withTransaction(cut, change)
    }
}

extension View {
    func paperNavigation(_ page: PaperNavigation.Page) -> some View {
        // The painted sheet runs to the foot of the screen, and the three words are printed on it.
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) { PaperNavigation(page: page) }
            // They stay there while something is typed: the keyboard comes over them, it does not lift them into the page.
            .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}
