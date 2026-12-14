import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// 配方, the home tab.
struct MenuContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var creating = false
    /// A recipe just written: its page opens once the composer has gone.
    @State private var created: String?

    var body: some View {
        let lastLiked = model.lastLikedRecipe
        MenuScreen(
            model: model.menuPage,
            tonight: .init(date: .now, ready: model.menu.ready, almost: model.menu.almost, cabinetIsEmpty: model.pantry.owned.isEmpty,
                           nextBottle: model.suggestions.first { !model.onShoppingList.contains($0.ingredient) }, pantry: model.pantry),
            actions: .init(
                open: { recipe in openRecipe(recipe.id) },
                openCollection: { id in router.push(.collection(id), in: .menu) },
                openTonight: { router.push(.tonight, in: .menu) },
                setUpCabinet: { router.isAddingIngredients = true },
                replay: {
                    if let lastLiked { router.follow(recipeID: lastLiked.recipe.id, servings: lastLiked.servings, snapshot: lastLiked) }
                },
                openNextBottle: { router.push(.nextBottle, in: .menu) },
                toggleFavorite: { model.toggleFavorite($0.id) },
                openMenus: { router.selectTab(.drinkMenus) },
                openMenu: { menu in router.show(.drinkMenus, at: .drinkMenu(menu.id)) },
                follow: { recipe in router.follow(recipeID: recipe.id, servings: 1, snapshot: model.snapshot(of: recipe)) },
                makeHouseAlbum: {
                    HouseAlbum(catalog: model.catalog, creations: model.creations, entries: model.logs,
                               practiced: model.practiceBook.marks.map(\.recipe), replies: Set(model.practiceBook.replies.keys))
                },
                visitHouse: visit, invitation: model.practiceBook.nextLetter
            ),
            favorites: model.favorites,
            lastLiked: lastLiked.map { MenuBuilder(catalog: model.catalog).summary(for: $0.recipe, pantry: model.pantry) },
            lockedCollections: plus.hasPlus ? [] : [MenuCollection.alcoholFree.id],
            menus: model.homeMenus
        )
        .tabRoot()
        .tabPageHeader(L10n.tr("配方"))
        .toolbar {
            if UIDevice.current.userInterfaceIdiom != .pad || sizeClass == .compact {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("搜索"), systemImage: "magnifyingglass") { router.push(.find, in: .menu) }
                        .accessibilityIdentifier("menu.search")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.tr("写配方"), systemImage: "plus") { creating = true }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.tr("设置"), systemImage: "gearshape") { router.showSettings() }
                    .accessibilityIdentifier("menu.settings")
            }
        }
        .sheet(isPresented: $creating, onDismiss: {
            if let created { openRecipe(created) }
            created = nil
        }) {
            RecipeEditorContainer(original: nil, saved: { created = $0.id })
        }
    }

    private func visit(_ route: HouseAlbum.Route) -> MenuScreen.Visit {
        switch route {
        case .recipe(let recipe): return .leave { openRecipe(recipe.id) }
        case .log(let id): return .leave { router.openDetail(.logEntry(id)) }
        case .newLog: return .leave { router.log(recipeID: nil) }
        case .trial(let recipe): return .leave { router.openBar(recipe) }
        case .invite(let letter): return .leave { router.openBar(entry: .letter(letter)) }
        case .freestyle: return .leave { router.openBar(entry: .freestyle) }
        case .reply(let letter):
            guard let cup = model.practiceBook.replies[letter.id] else {
                return .leave { router.openBar(entry: .letter(letter)) }
            }
            return .read(AnyView(CoastPage(page: .reply) {
                CoastPostcard(letter: letter, cup: cup, catalog: model.catalog)
            }.localizedInterface()))
        }
    }
}

/// Search opens from the phone masthead and has a dedicated place in the tablet sidebar.
struct SearchContainer: View {
    @AppStorage(LocalUserData.recentSearchesKey, store: L10n.defaults) private var recentSearches = "[]"
    @Environment(AppModel.self) private var model
    @Environment(\.openRecipe) private var openRecipe
    @Binding var query: String
    @FocusState private var searchFocused: Bool
    @State private var letter: Feedback.Letter?

    var body: some View {
        SearchScreen(model: model.menuPage, query: $query, recentSearches: $recentSearches, isEditing: searchFocused, reportMissing: { letter = Feedback.missing($0) },
                     endEditing: { searchFocused = false }) { recipe in openRecipe(recipe.id) }
            .tabRoot()
            .tabPageHeader(L10n.tr("找一杯"))
            // A search destination keeps the full native tab bar stable while the field stays visible.
            .inkSearchBar(L10n.tr("酒名、材料或口味"), text: $query, focus: $searchFocused, edge: .top)
            .onDisappear { searchFocused = false }
            .feedback($letter)
    }
}

struct MenuCollectionContainer: View {
    let collectionID: MenuCollection.ID
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(\.openRecipe) private var openRecipe

    var body: some View {
        if collectionID == MenuCollection.alcoholFree.id, !PlusAccess.allows(.alcoholFreeCollection, purchased: plus.hasPlus) {
            if plus.checkedEntitlements { PlusPaywall(reason: .alcoholFree) }
            else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(PaperBackground()) }
        } else if collectionID == MenuCollection.party.id { collection.partyPlanner() }
        else { collection }
    }

    @ViewBuilder private var collection: some View {
        if let page = MenuCollectionScreen.Model(id: collectionID, menu: model.menuPage, favorites: model.favorites) {
            MenuCollectionScreen(model: page, actions: .init(open: { recipe in openRecipe(model.preferredRecipe(for: recipe.id)?.id ?? recipe.id) }))
                .toolbarBackground(.hidden, for: .navigationBar)
                .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView(L10n.tr("这组酒暂时空了"), systemImage: "wineglass")
        }
    }
}
