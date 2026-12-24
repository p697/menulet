import Catalog
import Ink
import SwiftUI

/// Keep chapter stacks alive while resizing the workspace.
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
                // Keep the same chapter stacks when moving between sizes.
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

    @State private var visited: Set<AppTab> = []

    private func workspace(compact: Bool) -> some View {
        let selected = router.tab == .cabinet ? AppTab.menu : router.tab
        return HStack(spacing: 0) {
            if !compact {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "Menulet").font(InkFont.english(38)).padding(.vertical, 18)
                    chapters(selected: selected, compact: false)
                    Spacer()
                    Button { router.showSettings() } label: {
                        Label(L10n.tr("设置"), systemImage: "gearshape").frame(minHeight: 48)
                    }
                    .disabled(router.isPresentingChildFlow)
                    .accessibilityIdentifier("tablet.settings")
                }
                .frame(width: 140).padding(.horizontal, 16)
                Divider()
            }
            VStack(spacing: 0) {
                ZStack {
                    ForEach(tabs.filter { $0.0 != .counter }, id: \.0) { tab, _, _ in
                        if tab == selected || visited.contains(tab) {
                            TabPane(tab: tab == .menu && router.tab == .cabinet ? .cabinet : tab, searchQuery: $searchQuery)
                                .opacity(selected == tab ? 1 : 0)
                                .allowsHitTesting(selected == tab)
                                .accessibilityHidden(selected != tab)
                                .onAppear { visited.insert(tab) }
                        }
                    }
                }
                if compact {
                    Divider()
                    HStack(spacing: 0) { chapters(selected: selected, compact: true) }
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.ink)
        .background(PaperBackground())
    }

    private func chapters(selected: AppTab, compact: Bool) -> some View {
        ForEach(tabs.filter { !compact || $0.0 != .search }, id: \.0) { tab, title, image in
            Button { router.selectTab(tab) } label: {
                let layout = compact ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Image(image).renderingMode(.template).resizable().scaledToFit().frame(width: 24, height: 24)
                    Text(L10n.tr(title)).font(InkFont.body(compact ? 13 : 17)).lineLimit(2).minimumScaleFactor(0.8)
                }
                .foregroundStyle(selected == tab ? theme.accent : theme.ink)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: compact ? .center : .leading)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(selected == tab ? .isSelected : [])
            .accessibilityIdentifier("tablet.tab." + tab.rawValue)
        }
    }

    private var tabs: [(AppTab, String, String)] {
        [(.menu, "酒谱", "StudioHome"),
         (.counter, "调酒台", "StudioLab"), (.drinkMenus, "酒单", "StudioMenu"), (.journal, "收藏", "StudioFav"),
         (.search, "搜索", "StudioFind")]
    }
}

/// A tab's browser, with an inline detail beside it where there is room or in its place where there isn't.
/// The browser keeps its identity either way, so resizing the window never rebuilds it.
struct TabPane: View {
    let tab: AppTab
    @Binding var searchQuery: String
    @Environment(Router.self) private var router
    @Environment(\.layoutDirection) private var direction
    @Environment(\.foldReading) private var foldReading

    var body: some View {
        GeometryReader { geometry in
            let _ = foldReading
            let target = router.tab == tab ? router.detailTarget.flatMap { $0.inline ? $0 : nil } : nil
            let alongside = geometry.size.width >= TabletWorkspace.splitThreshold
            // Side by side, the panes meet at iPhone Duo's fold rather than reading across it.
            let spine = Fold.span(in: geometry, leaving: 320, direction: direction)
            let fold = spine ?? (geometry.size.width / 2)...(geometry.size.width / 2)
            let covered = target != nil && !alongside
            // Unclipped, so pages still scroll beneath the tab bar; a covered browser is only hidden.
            ZStack(alignment: .leading) {
                browser
                    .environment(\.isOpenSpread, spine != nil)
                    .frame(width: target != nil && alongside ? fold.lowerBound : nil)
                    .opacity(covered ? 0 : 1)
                    .accessibilityHidden(covered)
                    .allowsHitTesting(!covered)
                if let target {
                    HStack(spacing: 0) {
                        if spine != nil {
                            PaperGutter(width: fold.upperBound - fold.lowerBound)
                        } else if alongside {
                            Divider().frame(width: max(fold.upperBound - fold.lowerBound, 1))
                        }
                        DetailPresentation(target: target, close: { router.closeInlineDetail() })
                            .id(target.id)
                            .environment(\.isFacingPane, alongside)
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
            case .cabinet: CabinetContainer().facingDailyDrink()
            case .drinkMenus: DrinkMenusContainer()
            case .journal: JournalContainer()
            case .search: SearchContainer(query: $searchQuery)
            }
        }
    }
}
