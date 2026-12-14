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
            // iPad has a sidebar; iPhone, iPhone Duo included, keeps the system tab bar.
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
        TabView(selection: Binding(get: { router.phoneSelection }, set: router.selectPhoneTab)) {
            Tab(L10n.tr("配方"), image: "TabTonight", value: AppTab.menu) {
                TabPane(tab: .menu, searchQuery: $searchQuery)
            }
            Tab(L10n.tr("酒柜"), image: "TabCabinet", value: AppTab.cabinet) {
                TabPane(tab: .cabinet, searchQuery: $searchQuery)
            }
            Tab(L10n.tr("调酒台"), systemImage: "wineglass.fill", value: AppTab.counter) {
                if router.counterTabVisible {
                    CoastRoom(recipe: nil, closeTab: router.closeCounterTab)
                        .toolbarVisibility(.hidden, for: .tabBar)
                        .localizedInterface()
                }
            }
            Tab(L10n.tr("酒单"), image: "TabMenus", value: AppTab.drinkMenus) {
                TabPane(tab: .drinkMenus, searchQuery: $searchQuery)
            }
            Tab(L10n.tr("记录"), image: "TabJournal", value: AppTab.journal) {
                TabPane(tab: .journal, searchQuery: $searchQuery)
            }
        }
        .tabBarMinimizeBehavior(.never)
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
            content.navigationDestination(for: Route.self) { route in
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
