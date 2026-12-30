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
        actions.open = { [weak self] recipe in
            guard let entry = self?.drunkToday(recipe) else { return }
            router.log(recipeID: entry.recipeID, editing: entry.id)
        }
        let drunk = logs.prefix { Day($0.date) >= day }.filter { Day($0.date) == day }.compactMap { $0.recordedRecipe(in: catalog)?.id }
        return TodayPage(day: day, pick: pick.flatMap { catalog.recipe($0.recipe) }, reason: pick?.reason.text(in: catalog), marks: days, drunk: Set(drunk), actions: actions)
    }
}

/// Every drink by its colour, and the way to the rest of the app.
struct ColourContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe

    @State private var removing: CabinetEntry?
    @State private var draft: TonightContainer.MenuDraft?
    @State private var printError: String?

    var body: some View {
        let supply = ColourPantry(ready: model.menu.colourReady, favorites: model.favoriteRecipes,
                                  pantry: model.pantry, next: model.suggestions.first)
        ColourScreen(model: model.menuPage, had: model.hadCocktails, supply: supply, actions: actions)
            .paperNavigation(.colours)
            .confirmBottleRemoval($removing)
            .createFromShelf($draft)
            .menuSaveError($printError)
    }

    private var actions: ColourScreen.Actions {
        var actions = ColourScreen.Actions()
        actions.find = { router.push(.find, in: .menu) }
        actions.tonight = { router.push(.tonight, in: .menu) }
        actions.alcoholFree = { router.push(.collection(MenuCollection.alcoholFree.id), in: .menu) }
        actions.counter = { router.openBar() }
        actions.journal = { router.selectTab(.journal) }
        actions.compose = {
            guard !model.menu.colourReady.isEmpty else { return }
            draft = TonightContainer.MenuDraft(choices: model.menu.colourReady, catalog: model.catalog, pantry: model.pantry)
        }
        actions.full = { printError = L10n.tr("一份酒单最多收录 100 款酒。") }
        actions.printSelection = { recipes, fromShelf in
            var menu = fromShelf
                ? TonightContainer.MenuDraft(choices: [], catalog: model.catalog, pantry: model.pantry).menu
                : DrinkMenu(title: L10n.tr("新建酒单"))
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
        actions.toggle = { ingredient in model.togglePan(ingredient, confirm: { removing = $0 }) }
        actions.cabinet = { router.selectTab(.cabinet) }
        actions.settings = router.showSettings
        actions.open = { openRecipe($0.id) }
        if router.detailTarget?.inline == true { actions.replaceDetail = { router.selectDetail(.recipe($0.id)) } }
        // The colour has already run over the page; the first page is what it leaves.
        actions.picked = {
            var cut = Transaction()
            cut.disablesAnimations = true
            withTransaction(cut) { router.paths[.menu] = [] }
        }

        return actions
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
