import Catalog
import Engine
import Ink
import Screens
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(PlusStore.self) private var plus
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.legibilityWeight) private var legibilityWeight
    @AppStorage(Preferences.onboarded) private var onboarded = false
    @AppStorage(ArtStyle.preferenceKey, store: L10n.defaults) private var artStyle = ArtStyle.riso
    @State private var searchQuery = ""
    @State private var visitedChapters: Set<AppTab> = []
    @Namespace private var zoomNamespace

    private var theme: InkTheme {
        var value = InkTheme.resolve(colorScheme, contrast: contrast); value.artStyle = artStyle; return value
    }

    private var zoom: InkZoom {
        InkZoom(namespace: zoomNamespace) { source, action in
            router.navigationSource = source
            defer { router.navigationSource = nil }
            action()
        }
    }

    /// Recipes open beside the browser where there is room for both, such as iPhone Duo's inner display.
    /// iPad always does, because its workspace already handles narrow windows.
    private var detailsInline: Bool {
        horizontalSizeClass == .regular || UIDevice.current.userInterfaceIdiom == .pad
    }

    var body: some View {
        @Bindable var router = router
        Group {
            // Keep one navigation stack per chapter, including when unfolding a phone.
            if UIDevice.current.userInterfaceIdiom == .pad {
                TabletWorkspace(searchQuery: $searchQuery)
            } else {
                phoneTabs
            }
        }
        .modifier(FlowPresentations(owner: .tabs, zoom: zoom))
        .tint(theme.ink)
        .environment(\.inkTheme, theme)
        .environment(\.inkZoom, zoom)
        .localizedInterface()
        .fullScreenCover(item: Binding(get: { router.detailTarget.flatMap { $0.inline ? nil : $0 } }, set: { router.detailTarget = $0 }), onDismiss: router.detailDismissed) { target in
            DetailPresentation(target: target)
                .inkZoomDestination(target.route.source)
                .environment(\.inkZoom, zoom)
                .environment(\.inkTheme, theme)
                .localizedInterface()
        }
        .sheet(isPresented: $router.isShowingSettings, onDismiss: router.coverDismissed) {
            SettingsPresentation()
                .environment(\.inkTheme, theme)
                .localizedInterface()
        }
        .environment(\.practicedCocktails, model.practiceBook.seen)
        .atelierFilms()
        .folioRecipeImage { recipe in
            let preview = CoastCup.remix(recipe, in: model.catalog)
            guard !preview.simplified, preview.cup.volume > 0 else { return nil }
            return await AtelierGlass.snapshot(CoastMotion.still(preview.cup, catalog: model.catalog, bloom: 2.65))
        }
        .onOpenURL(perform: handle)
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            if let url = activity.webpageURL { handle(url) }
        }
        #if DEBUG
        .task {
            // UI tests and screenshots start on a given screen without the system "open in app?" prompt.
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "-route"), index + 1 < arguments.count, let url = URL(string: arguments[index + 1]) {
                try? await Task.sleep(for: .milliseconds(400))
                handle(url)
            }
        }
        #endif
        .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { onboarded = !$0 })) {
            // The welcome is also the age check; then straight to 酒单, the cabinet can wait until it's wanted.
            WelcomeScreen(actions: .init(start: finishOnboarding))
                .environment(\.inkTheme, theme)
                .localizedInterface()
        }
        .onChange(of: detailsInline, initial: true) { _, inline in router.detailsInline = inline }
        .onAppear {
            ProductAnalytics.capture(.opened)
            skipOnboardingIfReturning()
        }
        .onChange(of: model.hasUserData) { skipOnboardingIfReturning() }
        .onChange(of: typeSize.isAccessibilitySize, initial: true) { _, large in InkFont.largeText = large }
        .onChange(of: legibilityWeight == .bold, initial: true) { _, bold in InkFont.boldText = bold }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.refreshIfNewDay()
                #if DEBUG
                guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
                #endif
                Task { await plus.refreshEntitlements() }
            }
        }
    }

    @ViewBuilder private var phoneTabs: some View {
        VStack(spacing: 0) {
            // A native TabView can restore its own bar during navigation. Keep only
            // the paper bar and lazily retain each visited stack for the return trip.
            ZStack {
                ForEach([AppTab.menu, .drinkMenus, .journal], id: \.self) { chapter in
                    let selected = router.tab == .cabinet ? AppTab.menu : router.tab
                    let visible = selected == chapter && !router.counterTabVisible
                    if selected == chapter || visitedChapters.contains(chapter) {
                        TabPane(tab: chapter == .menu && router.tab == .cabinet ? .cabinet : chapter,
                                searchQuery: $searchQuery)
                            .opacity(visible ? 1 : 0)
                            .allowsHitTesting(visible)
                            .accessibilityHidden(!visible)
                            .onAppear { visitedChapters.insert(chapter) }
                    }
                }
                if router.counterTabVisible {
                    CoastRoom(recipe: nil, closeTab: router.closeCounterTab)
                        .localizedInterface()
                }
            }
            if !router.counterTabVisible && router.paths[router.tab, default: []].isEmpty {
                HStack(spacing: 0) {
                    chapter(.menu, "酒谱", Image("StudioHome"))
                    chapter(.counter, "调酒台", Image("StudioLab"))
                    chapter(.drinkMenus, "酒单", Image("StudioMenu"))
                    chapter(.journal, "收藏", Image("StudioFav"))
                }
                .padding(.horizontal, 19).padding(.top, 5)
                .background(PaperBackground().ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { Divider().padding(.horizontal, 19) }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("studio.tabs")
            }
        }
    }

    private func chapter(_ tab: AppTab, _ title: String, _ icon: Image) -> some View {
        let selected = router.phoneSelection == tab
        return Button { router.selectPhoneTab(tab) } label: {
            VStack(spacing: 3) {
                icon.renderingMode(.template).resizable().scaledToFit().frame(width: 25, height: 25)
                Text(L10n.tr(title)).font(InkFont.body(13)).lineLimit(2).minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? theme.accent : theme.inkSoft)
            .frame(maxWidth: .infinity, minHeight: 53).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.tr(title))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("studio.tab." + tab.rawValue)
    }

    /// Someone who already set up 小酒单 on another device (or before a reinstall) skips the welcome.
    private func skipOnboardingIfReturning() {
        guard !onboarded else { return }
        if model.hasUserData || Preferences.onboardedInICloud { onboarded = true }
    }

    private func finishOnboarding() {
        onboarded = true
        Preferences.onboardedInICloud = true
        ProductAnalytics.capture(.onboarding)
    }

    private func handle(_ url: URL) {
        if let id = AppLink.recipeID(in: url) {
            guard model.catalog.recipe(id) != nil else { return }
            router.open(recipeID: id, in: router.tab == .search ? .search : .menu)
        } else if let id = AppLink.followID(in: url) {
            guard model.catalog.recipe(id) != nil else { return }
            #if DEBUG
            let step = ProcessInfo.processInfo.arguments.contains("-ui-testing") ? AppLink.followStep(in: url) : nil
            #else
            let step: Int? = nil
            #endif
            router.followFromLink(recipeID: id, initialStep: step)
        } else if let name = AppLink.tabName(in: url) {
            // 今晚能调 is a page of 酒单, linked by name like a tab.
            if name == "tonight" {
                router.show(.menu, at: .tonight)
            } else if name == "search" && UIDevice.current.userInterfaceIdiom != .pad {
                router.show(.menu, at: .find)
            } else if let tab = AppTab(rawValue: name) {
                router.show(tab)
            }
        }
    }
}

/// A tab's navigation stack. Its path lives in the router so links can set it.
struct TabStack<Content: View>: View {
    let tab: AppTab
    @Binding var searchQuery: String
    @ViewBuilder let content: Content
    @Environment(Router.self) private var router

    var body: some View {
        NavigationStack(path: Binding(get: { router.paths[tab] ?? [] }, set: { router.paths[tab] = $0 })) {
            // NavigationStack hosts its root in a separate accessibility tree.
            // Hide inactive controls here too, including when a sheet covers another chapter.
            content.accessibilityHidden(router.phoneSelection != tab)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .collection(let id, let source): MenuCollectionContainer(collectionID: id).inkZoomDestination(source)
                    case .tonight: TonightContainer()
                    case .find: SearchContainer(query: $searchQuery)
                    case .nextBottle: NextBottleContainer()
                    case .drinkMenu(let id, let ingredients, let guests):
                        DrinkMenuContainer(id: id, startsWithIngredients: ingredients, startsWithGuests: guests)
                    }
                }
        }
        .localizedInterface()
        .environment(\.openRecipe, OpenRecipeAction { id in
            if router.detailsInline { router.selectDetail(.recipe(id)) }
            else { router.openDetail(.recipe(id)) }
        })
    }
}

extension View {
    /// A tab's first page: a clear navigation bar that is always there, so the page title starts at the same height
    /// on every tab, whether or not it has buttons up there.
    func tabRoot() -> some View {
        toolbarBackground(.hidden, for: .navigationBar)
            .toolbarVisibility(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// Opens a full-screen recipe, or pushes another recipe inside the current detail.
struct OpenRecipeAction {
    let handler: @MainActor @Sendable (String) -> Void
    @MainActor func callAsFunction(_ id: String) { handler(id) }
}

extension EnvironmentValues {
    @Entry var openRecipe = OpenRecipeAction { _ in }
}
