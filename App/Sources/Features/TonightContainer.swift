import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// 今晚能调, pushed from its cover on 配方.
struct TonightContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe
    @Environment(\.inkTheme) private var theme
    @State private var mood: Mood?
    @State private var spirit: DrinkFamily?
    @State private var raid: KitchenRaid?
    @State private var kitchenGain = KitchenGain()
    @State private var draft: MenuDraft?

    /// Capture the current filter, recipe versions and materials once, before the picker opens.
    struct MenuDraft: Identifiable {
        let id = UUID()
        let choices: [DrinkSummary]
        let catalog: Catalog
        var menu: DrinkMenu

        init(choices: [DrinkSummary], catalog: Catalog, pantry: Pantry) {
            self.choices = choices; self.catalog = catalog
            var menu = DrinkMenu(title: L10n.tr("今晚的酒单"))
            menu.usesIngredients = true
            menu.selectedPosterStyle = .dusk
            let available = pantry.owned.union(pantry.includesStaples ? Pantry.staples : [])
            menu.ingredients = available.sorted().compactMap { catalog[$0] }
            self.menu = menu
        }
    }

    var body: some View { BarEdgeReader { page(beside: $0 != nil) } }

    /// `beside` when iPhone Duo keeps the bar at the side, where only symbols fit.
    private func page(beside: Bool) -> some View {
        // Nothing ready: before buying the one thing missing, the kitchen.
        let kitchenHelps = model.menu.ready.isEmpty && !model.cabinet.isEmpty && kitchenGain(model) > 0
        return TonightScreen(
            model: .init(ready: model.menu.ready, almost: model.menu.almost, onShoppingList: model.onShoppingList, catalog: model.catalog,
                         cabinetIsEmpty: model.cabinet.isEmpty),
            mood: $mood,
            spirit: $spirit,
            actions: .init(
                open: { recipe in openRecipe(recipe.id) },
                addToShoppingList: { ingredient in
                    model.addToShoppingList(ingredient.id)
                    InkFeedback.added()
                },
                openKitchen: kitchenHelps ? { raid = KitchenRaid(model) } : nil,
                openCabinet: {
                    let first = model.cabinet.isEmpty
                    router.selectTab(.cabinet)
                    if first { router.isAddingIngredients = true }
                }
            )
        )
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .inkToolbar {
            let choices = TonightScreen.shown(model.menu.ready, mood: mood, spirit: spirit, in: model.catalog)
            if !choices.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        draft = MenuDraft(choices: choices, catalog: model.catalog, pantry: model.pantry)
                    } label: {
                        if beside { Image(systemName: "menucard") } else { Text(L10n.tr("制作酒单")).font(InkFont.item(17)) }
                    }
                    .foregroundStyle(theme.ink)
                    .accessibilityLabel(L10n.tr("制作酒单"))
                    .accessibilityIdentifier("tonight.create-menu")
                }
            }
        }
        .createFromShelf($draft)
        .partyPlanner()
        .sheet(item: $raid) { KitchenContainer(raid: $0) }
    }
}


extension View {
    func createFromShelf(_ draft: Binding<TonightContainer.MenuDraft?>) -> some View {
        modifier(CreateFromShelf(draft: draft))
    }
}

private struct CreateFromShelf: ViewModifier {
    @Binding var draft: TonightContainer.MenuDraft?
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var createdMenu: UUID?

    func body(content: Content) -> some View {
        content
        .sheet(item: $draft, onDismiss: {
            guard let createdMenu else { return }
            self.createdMenu = nil
            router.show(.drinkMenus, at: .drinkMenu(createdMenu))
        }) { draft in
            MenuRecipePicker(menu: draft.menu, candidates: draft.choices) { recipes in
                var menu = draft.menu
                for recipe in recipes { menu.add(recipe, catalog: draft.catalog) }
                do {
                    try model.saveDrinkMenu(menu)
                    createdMenu = menu.id
                    return true
                } catch { return false }
            }
        }
    }
}
