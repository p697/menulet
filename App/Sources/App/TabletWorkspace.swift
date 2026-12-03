import Catalog
import Ink
import SwiftUI

/// A tab sidebar hosts two independent navigation stacks. A NavigationSplitView detail column
/// would merge sibling stacks and route browser destinations into the recipe's stack.
struct TabletWorkspace: View {
    @Binding var searchQuery: String
    @Environment(Router.self) private var router
    @Environment(\.inkTheme) private var theme

    var body: some View {
        TabView(selection: Binding(get: { router.tab }, set: router.selectTab)) {
            ForEach(tabs, id: \.0) { tab, title, image in
                Tab(value: tab) { TabPane(tab: tab, searchQuery: $searchQuery) } label: {
                    Label {
                        Text(L10n.tr(title))
                    } icon: {
                        if tab == .search { Image(systemName: "magnifyingglass") }
                        else { Image(image).renderingMode(.template) }
                    }
                }
                .accessibilityIdentifier("tablet.tab." + tab.rawValue)
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .defaultAdaptableTabBarPlacement(.sidebar)
        .tabViewSidebarHeader {
            Text("Menulet").font(InkFont.headline(24)).foregroundStyle(theme.ink)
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
        [(.menu, "配方", "TabTonight"), (.cabinet, "酒柜", "TabCabinet"),
         (.drinkMenus, "酒单", "TabMenus"), (.journal, "记录", "TabJournal"),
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
            let alongside = geometry.size.width >= 820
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
        TabStack(tab: tab) {
            switch tab {
            case .menu: MenuContainer()
            case .cabinet: CabinetContainer()
            case .drinkMenus: DrinkMenusContainer()
            case .journal: JournalContainer()
            case .search: SearchContainer(query: $searchQuery)
            }
        }
    }
}
