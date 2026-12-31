import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// The first page. Open on iPhone Duo the glass has the right page (`FacingDailyDrink`), so the left one holds the card.
struct MenuContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(PlusStore.self) private var plus
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Group {
            if isOpenSpread {
                ColourContainer()
            } else {
                MenuScreen(model: model.menuPage, today: model.todayPage(router), isAway: router.detailTarget?.inline == false, counter: { router.openBar() },
                           hand: router.detailsInline ? nil : { recipe in
                    // The glass is already where the recipe page has it, so the page is simply there.
                    var cut = Transaction()
                    cut.disablesAnimations = true
                    withTransaction(cut) { openRecipe(recipe.id) }
                    router.tookTheGlass = true
                }) { openRecipe($0.id) }
                .accessibilityElement(children: .contain)
                .accessibilityHidden(router.tab != .menu)
                .paperNavigation(.mix)
                .task { await RecipeRehearsal.run(model: model, plus: plus, router: router, theme: theme) }
            }
        }
        .facingDailyDrink()
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

extension AppModel {
    /// The first page's day. Reading it follows the picks, the pours and the journal.
    func todayPage(_ router: Router) -> TodayPage {
        let day = picks.first?.day ?? Day(), pick = picks.first
        var actions = TodayPage.Actions()
        actions.pour = { [weak self] in self?.pour($0) }
        actions.drink = { [weak self] recipe in
            guard self?.drink(recipe) == true else { return }
            InkFeedback.added()
        }
        actions.takeBack = { [weak self] recipe in
            self?.takeBack(recipe)
            InkFeedback.removed()
        }
        actions.open = { [weak self] recipe in
            guard let entry = self?.drunkToday(recipe) else { return }
            router.log(recipeID: entry.recipeID, editing: entry.id)
        }
        // Over this page, so that the way back leads to it.
        actions.month = { router.push(.month($0.year, $0.month), in: .menu) }
        let drunk = logs.prefix { Day($0.date) >= day }.filter { Day($0.date) == day && !served.contains($0.id) }.compactMap { $0.recordedRecipe(in: catalog) }.flatMap { [$0.id, $0.cocktailID] }
        return TodayPage(day: day, pick: pick.flatMap { catalog.recipe($0.recipe) }, reason: pick?.reason.text(in: catalog), marks: days, months: months, drunk: Set(drunk),
                         isFresh: { [weak self] in self?.canTakeBack($0) == true }, actions: actions)
    }
}

/// Every drink by its colour, with the shelf under it.
struct ColourContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scan: ShelfScan?
    @State private var door: ShelfFlow.Door?
    @State private var removing: CabinetEntry?
    @State private var printError: String?
    @State private var writing = false
    @State private var written: String?

    var body: some View {
        @Bindable var router = router
        ColourScreen(model: model.menuPage, had: model.hadCocktails, supply: model.colourPantry, photo: scan?.shown,
                     shelving: $router.isShelfOpen, picking: $router.isPickingDrinks, actions: actions)
            .paperNavigation(.colours)
            .modifier(ShelfFlow(scan: $scan, door: $door, removing: $removing))
            .menuSaveError($printError)
            .fullScreenCover(isPresented: $writing, onDismiss: {
                if let written { openRecipe(written) }
                written = nil
            }) {
                RecipeEditorContainer(original: nil, saved: { written = $0.id })
            }
    }

    private var actions: ColourScreen.Actions {
        var actions = ColourScreen.Actions()
        actions.find = { router.push(.find, in: .menu) }
        actions.counter = { router.openBar() }
        actions.journal = { router.selectTab(.journal) }
        actions.write = { writing = true }
        actions.full = { printError = L10n.tr("一份酒单最多收录 100 款酒。") }
        actions.printSelection = { recipes, fromShelf in
            var menu = DrinkMenu(title: fromShelf ? L10n.tr("今晚的酒单") : L10n.tr("新建酒单"))
            if fromShelf {
                menu.usesIngredients = true
                let available = model.pantry.owned.union(model.pantry.includesStaples ? Pantry.staples : [])
                menu.ingredients = available.sorted().compactMap { model.catalog[$0] }
            }
            menu.selectedPosterStyle = .dusk
            for recipe in recipes { menu.add(recipe, catalog: model.catalog) }
            do {
                try model.saveDrinkMenu(menu)
                router.show(.drinkMenus, at: .drinkMenu(menu.id))
                return true
            } catch {
                printError = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。")
                return false
            }
        }
        actions.shelf = ShelfActions(model, scan: $scan, door: $door, removing: $removing)
        actions.settings = router.showSettings
        actions.open = { openRecipe($0.id) }
        if router.detailTarget?.inline == true { actions.replaceDetail = { router.selectDetail(.recipe($0.id)) } }
        // The colour has already run over the page; the first page is what it leaves. Both are that colour, so it is the glass that
        // comes up out of it.
        actions.picked = { PageTurn.fade(over: reduceMotion ? 0 : 0.12) { router.paths[.menu] = [] } }

        return actions
    }
}

extension AppModel {
    var colourPantry: ColourPantry {
        ColourPantry(ready: menu.colourReady, favorites: favoriteRecipes, pantry: pantry, next: suggestions.first, everyday: everydayGain)
    }
}

/// Opened on iPhone Duo, whatever is browsed in 酒谱 keeps to the left page, with the drink of the day beside it.
private struct FacingDailyDrink: ViewModifier {
    @Environment(Router.self) private var router
    @Environment(AppModel.self) private var model
    @Environment(\.openRecipe) private var openRecipe

    func body(content: Content) -> some View {
        PaperSpread {
            content
        } facing: {
            DailyPlate(model: model.menuPage, today: model.todayPage(router), counter: { router.openBar() }) { openRecipe($0.id) }
        }
    }
}

extension View {
    func facingDailyDrink() -> some View { modifier(FacingDailyDrink()) }
}

/// Search opens from the colour card.
struct SearchContainer: View {
    @AppStorage(LocalUserData.recentSearchesKey, store: L10n.defaults) private var recentSearches = "[]"
    @Environment(AppModel.self) private var model
    @Environment(\.openRecipe) private var openRecipe
    @Environment(Router.self) private var router
    @Binding var query: String
    @FocusState private var searchFocused: Bool
    @State private var letter: Feedback.Letter?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                InkSearchField(L10n.tr("酒名、材料或口味"), text: $query, focus: $searchFocused)
                InkCloseButton {
                    query = ""
                    dismiss()
                }.frame(minHeight: 44).accessibilityIdentifier("search.close")
            }.padding(.horizontal, 18).padding(.vertical, 8).font(InkFont.body(16))
            SearchScreen(model: model.menuPage, query: $query, recentSearches: $recentSearches,
                         isEditing: searchFocused, reportMissing: { letter = Feedback.missing($0) },
                         endEditing: { searchFocused = false }) { recipe in openRecipe(recipe.id) }
        }
        .background(PaperBackground()).foregroundStyle(theme.ink)
        .toolbarVisibility(.hidden, for: .navigationBar)
            .onDisappear { searchFocused = false }
            .feedback($letter)
    }
}

struct MenuCollectionContainer: View {
    let collectionID: MenuCollection.ID
    @Environment(AppModel.self) private var model
    @Environment(\.openRecipe) private var openRecipe

    var body: some View {
        if let page = MenuCollectionScreen.Model(id: collectionID, menu: model.menuPage, favorites: model.favorites) {
            MenuCollectionScreen(model: page, actions: .init(open: { recipe in openRecipe(model.preferredRecipe(for: recipe.id)?.id ?? recipe.id) }))
                .toolbarBackground(.hidden, for: .navigationBar)
                .navigationBarTitleDisplayMode(.inline)
        } else {
            ContentUnavailableView(L10n.tr("这组酒暂时空了"), systemImage: "wineglass")
        }
    }
}
