import Catalog
import Ink
import SwiftUI

private extension View {
    @ViewBuilder func keepTabletTabsVisible() -> some View {
        if #available(iOS 26, *) { tabBarMinimizeBehavior(.never) }
        else { self }
    }
}

/// A tab sidebar hosts two independent navigation stacks. A NavigationSplitView detail column
/// would merge sibling stacks and route browser destinations into the recipe's stack.
struct TabletWorkspace: View {
    @Binding var searchQuery: String
    @Environment(Router.self) private var router
    @Environment(\.inkTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        GeometryReader { window in
            let compact = window.size.width < Self.splitThreshold || sizeClass == .compact
            workspace(compact: compact)
                // A floating sidebar covers the book on iPad mini in portrait.
                // Keep the same TabView and its stacks when moving between sizes.
                .environment(\.horizontalSizeClass, compact ? .compact : sizeClass)
                .onChange(of: compact && router.tab == .search, initial: true) { _, moveSearch in
                    guard moveSearch else { return }
                    // Keep any inline recipe and the typed search when shrinking a window.
                    if router.paths[.menu]?.last != .find { router.push(.find, in: .menu) }
                    router.tab = .menu
                }
        }
    }

    static let splitThreshold: CGFloat = 820

    private func workspace(compact: Bool) -> some View {
        // UIKit selects synchronously, before onChange can move a deep link or an
        // active search into the compact stack. Never hand it an unavailable tab.
        let selection = Binding(
            get: { router.tab == .cabinet || (compact && router.tab == .search) ? AppTab.menu : router.tab },
            set: router.selectTab
        )
        return TabView(selection: selection) {
            ForEach(tabs.filter { !compact || $0.0 != .search }, id: \.0) { tab, title, image in
                Tab(value: tab) { TabPane(tab: tab == .menu && router.tab == .cabinet ? .cabinet : tab, searchQuery: $searchQuery) } label: {
                    Label {
                        Text(L10n.tr(title))
                    } icon: {
                        if tab == .counter { Image(systemName: "wineglass.fill") }
                        else if tab == .search { Image(systemName: "magnifyingglass") }
                        else { Image(image).renderingMode(.template) }
                    }
                }
                .accessibilityIdentifier("tablet.tab." + tab.rawValue)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .defaultAdaptableTabBarPlacement(compact ? .tabBar : .sidebar)
        .keepTabletTabsVisible()
        .tabViewSidebarHeader {
            Text("Menulet").font(InkFont.headline(24)).foregroundStyle(theme.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .tabViewSidebarFooter {
            Button { router.showSettings() } label: {
                Label(L10n.tr("设置"), systemImage: "gearshape")
                    .font(.body)
                    .imageScale(.large)
                    .foregroundStyle(theme.ink)
            }
            .disabled(router.isPresentingChildFlow)
            .accessibilityIdentifier("tablet.settings")
        }
    }

    private var tabs: [(AppTab, String, String)] {
        [(.menu, "酒谱", "TabTonight"),
         (.counter, "调酒台", ""), (.drinkMenus, "酒单", "TabMenus"), (.journal, "收藏", "TabJournal"),
         (.search, "搜索", "TabSearch")]
    }
}

/// A tab's browser, with an inline detail beside it where there is room or in its place where there isn't.
/// The browser keeps its identity either way, so resizing the window never rebuilds it.
struct TabPane: View {
    let tab: AppTab
    @Binding var searchQuery: String
    @Environment(Router.self) private var router

    var body: some View {
        GeometryReader { geometry in
            let target = router.tab == tab ? router.detailTarget.flatMap { $0.inline ? $0 : nil } : nil
            let alongside = geometry.size.width >= TabletWorkspace.splitThreshold
            // Side by side, the panes meet at iPhone Duo's fold rather than reading across it.
            let fold = Fold.span(in: geometry, leaving: 320) ?? (geometry.size.width / 2)...(geometry.size.width / 2)
            let covered = target != nil && !alongside
            // Unclipped, so pages still scroll beneath the tab bar; a covered browser is only hidden.
            ZStack(alignment: .leading) {
                browser
                    .frame(width: target != nil && alongside ? fold.lowerBound : nil)
                    .opacity(covered ? 0 : 1)
                    .accessibilityHidden(covered)
                    .allowsHitTesting(!covered)
                if let target {
                    HStack(spacing: 0) {
                        if alongside {
                            Divider().frame(width: max(fold.upperBound - fold.lowerBound, 1))
                        }
                        DetailPresentation(target: target, close: { router.closeInlineDetail() })
                            .id(target.id)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding(.leading, alongside ? fold.lowerBound : 0)
                }
            }
            .background(PaperBackground())
        }
    }

    private var browser: some View {
        TabStack(tab: tab, searchQuery: $searchQuery) {
            switch tab {
            case .menu: MenuContainer()
            case .counter: Color.clear
            case .cabinet: CabinetContainer()
            case .drinkMenus: DrinkMenusContainer()
            case .journal: JournalContainer()
            case .search: SearchContainer(query: $searchQuery)
            }
        }
    }
}
