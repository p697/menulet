import Catalog
import Ink
import SwiftUI

/// The first page and the chapters kept behind the colour card. No bar holds them together: the card opens a chapter, and
/// one line at its foot leads back.
struct Chapters: View {
    @Binding var searchQuery: String
    @Environment(Router.self) private var router
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visited: Set<AppTab> = []

    var body: some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            GeometryReader { window in
                // Keep the same stacks when a window changes size.
                pages.environment(\.horizontalSizeClass, window.size.width < TabPane.splitThreshold ? .compact : sizeClass)
            }
        } else {
            pages
        }
    }

    private var pages: some View {
        // Each stack mounts on its first visit and keeps its place after that.
        ZStack {
            ForEach([AppTab.menu, .cabinet, .drinkMenus, .journal], id: \.self) { chapter in
                let selected = router.tab == chapter
                if selected || visited.contains(chapter) {
                    TabPane(tab: chapter, searchQuery: $searchQuery)
                        .opacity(selected ? 1 : 0)
                        .allowsHitTesting(selected)
                        .accessibilityHidden(!selected)
                        .onAppear { visited.insert(chapter) }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.26), value: router.tab)
    }
}

private extension View {
    /// The way back stands under the chapter's own page, and leaves the page beside it alone.
    func chapterReturn(from chapter: AppTab) -> some View {
        VStack(spacing: 0) {
            self.frame(maxWidth: .infinity, maxHeight: .infinity)
            ChapterReturn(chapter: chapter)
        }
    }
}

/// Back to the colour card, where every chapter is opened from.
private struct ChapterReturn: View {
    let chapter: AppTab
    @Environment(Router.self) private var router
    @State private var fold: ClosedRange<CGFloat>?
    @Environment(\.inkTheme) private var theme
    private static let fade: CGFloat = 28

    var body: some View {
        // A page left behind stays mounted; its way back does not, or it could still be found there.
        ZStack {
            Color.clear.frame(height: 50)
            if router.tab == chapter { button }
        }
        .padding(.horizontal, 19)
        // The page above fades into the bar instead of ending at a line.
        .background {
            PaperFade(edge: .bottom, length: Self.fade)
                .overlay(alignment: .leading) {
                    // Under a chapter that reads across both pages, the gutter runs on to the foot, coming in as the page's own goes.
                    if let fold {
                        PaperGutter(width: fold.upperBound - fold.lowerBound).padding(.leading, fold.lowerBound)
                            .mask {
                                VStack(spacing: 0) {
                                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Self.fade)
                                    Color.black
                                }
                                .ignoresSafeArea()
                            }
                            .allowsHitTesting(false)
                    }
                }
                .padding(.top, -Self.fade)
                .accessibilityHidden(true)
        }
        .readsFold($fold, leaving: 320)
    }

    private var button: some View {
        Button { router.backToColours() } label: {
            HStack(spacing: 8) {
                Image("StudioBack").renderingMode(.template).resizable().frame(width: 20, height: 20)
                    .flipsForRightToLeftLayoutDirection(true)
                Text(L10n.tr("色谱")).font(InkFont.body(17))
            }
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
        .accessibilityLabel(L10n.tr("返回") + L10n.listSeparator + L10n.tr("色谱"))
        .accessibilityIdentifier("chapter.back")
    }
}

/// A tab's browser, with an inline detail beside it where there is room or in its place where there isn't.
/// The browser keeps its identity either way, so resizing the window never rebuilds it.
struct TabPane: View {
    let tab: AppTab
    @Binding var searchQuery: String
    static let splitThreshold: CGFloat = 820
    @Environment(Router.self) private var router
    @Environment(\.foldReading) private var foldReading

    var body: some View {
        GeometryReader { geometry in
            let _ = foldReading
            let target = router.tab == tab ? router.detailTarget.flatMap { $0.inline ? $0 : nil } : nil
            let alongside = geometry.size.width >= Self.splitThreshold
            // Side by side, the panes meet at iPhone Duo's fold rather than reading across it.
            let spine = Fold.span(in: geometry, leaving: 320)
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
            case .cabinet: CabinetContainer().chapterReturn(from: .cabinet).facingDailyDrink()
            case .drinkMenus: DrinkMenusContainer().chapterReturn(from: .drinkMenus)
            case .journal: JournalContainer().chapterReturn(from: .journal)
            }
        }
    }
}
