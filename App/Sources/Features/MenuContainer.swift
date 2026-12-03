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

    @State private var creating = false
    /// A recipe just written: its page opens once the composer has gone.
    @State private var created: String?
    /// How the drink last logged with four stars or more was made.
    private var lastLiked: RecipeSnapshot? { model.logs.first { $0.rating >= 4 && $0.snapshot != nil }?.snapshot }

    var body: some View {
        let lastLiked = self.lastLiked
        MenuScreen(
            model: model.menuPage,
            tonight: .init(date: .now, ready: model.menu.ready, almost: model.menu.almost, cabinetIsEmpty: model.pantry.owned.isEmpty,
                           nextBottle: model.suggestions.first { !model.onShoppingList.contains($0.ingredient) }),
            actions: .init(
                open: { recipe in openRecipe(recipe.id) },
                openCollection: { id in router.push(.collection(id), in: .menu) },
                openTonight: { router.push(.tonight, in: .menu) },
                setUpCabinet: { router.isAddingIngredients = true },
                replay: {
                    if let lastLiked { router.follow(recipeID: lastLiked.recipe.id, servings: lastLiked.servings, snapshot: lastLiked) }
                },
                openNextBottle: { router.push(.nextBottle, in: .menu) }
            ),
            favorites: model.favorites,
            lastLiked: lastLiked.map { MenuBuilder(catalog: model.catalog).summary(for: $0.recipe, pantry: model.pantry) },
            lockedCollections: plus.hasPlus ? [] : [MenuCollection.alcoholFree.id]
        )
        .tabRoot()
        .tabPageHeader(L10n.tr("配方"))
        .toolbar {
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
}

/// The search tab: words to browse by, then results.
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
