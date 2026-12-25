import Catalog
import Engine
import Ink
import Screens
import SwiftUI

struct CabinetContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe
    @Environment(\.inkTheme) private var theme
    @State private var detail: IngredientRoute?
    @State private var pendingRecipe: String?
    /// Bottles picked on the shelves; nil outside selection mode.
    @State private var selection: Set<IngredientID>?
    @State private var menuError: String?
    @State private var raid: KitchenRaid?
    @State private var kitchenGain = KitchenGain()
    @AppStorage("hasTickedShoppingItem") private var hasTickedShoppingItem = false
    /// The cabinet 翻翻冰箱 was last opened or put away over: its note comes back only once the cabinet changes.
    @AppStorage("kitchenOfferedFor") private var kitchenOfferedFor = ""

    var body: some View {
        let cabinetKey = model.pantry.owned.map(\.rawValue).sorted().joined(separator: ",")
        // A few bottles that make few drinks, and few things beside the spirits: before any purchase, the kitchen.
        let showsKitchen = !model.cabinet.isEmpty && model.menu.ready.count < 3
            && model.cabinet.count(where: { $0.ingredient.kind != .spirit }) < 3
            && kitchenOfferedFor != cabinetKey && kitchenGain(model) > 0
        CabinetScreen(
            model: .init(entries: model.cabinet, shopping: model.shopping, suggestions: model.suggestions,
                         readyCount: model.menu.ready.count(where: { !$0.usesSubstitute }), swapCount: model.menu.ready.count(where: \.usesSubstitute),
                         catalog: model.catalog, showsShoppingHint: !hasTickedShoppingItem, showsKitchen: showsKitchen),
            actions: .init(
                add: { router.isAddingIngredients = true },
                open: { entry in detail = IngredientRoute(id: entry.ingredient.id, source: router.navigationSource, brand: entry.brand ?? "") },
                openSuggestions: { router.push(.nextBottle, in: .cabinet) },
                addToShoppingList: { ingredient, reason in
                    model.addToShoppingList(ingredient.id, reason: reason)
                    InkFeedback.added()
                },
                markBought: { ids in
                    model.markBought(ids)
                    hasTickedShoppingItem = true
                },
                removeFromList: { entry in model.removeFromShoppingList(entry.ingredient.id) },
                setRunningLow: { ids, isRunningLow in
                    model.setRunningLow(ids, isRunningLow)
                    selection = nil
                    InkFeedback.added()
                },
                remove: { ids in
                    model.remove(ids)
                    selection = nil
                    InkFeedback.removed()
                },
                drinksLost: model.drinksLost(removing:),
                openKitchen: {
                    kitchenOfferedFor = cabinetKey
                    raid = KitchenRaid(model)
                },
                dismissKitchen: { withAnimation(.easeOut(duration: 0.35)) { kitchenOfferedFor = cabinetKey } }
            ),
            selection: $selection
        )
        .tabRoot()
        .tabPageHeader(L10n.tr("酒柜"), english: "Cabinet", actionsOwnTitle: selection != nil)
        .inkToolbar {
            if let selection {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.tr("用这些原料制作酒单"), systemImage: "menucard") {
                        var menu = DrinkMenu(); menu.usesIngredients = true
                        menu.ingredients = selection.sorted().compactMap { model.catalog[$0] }
                        do {
                            try model.saveDrinkMenu(menu)
                            self.selection = nil; router.tab = .drinkMenus
                            router.push(.drinkMenu(menu.id, ingredients: false), in: .drinkMenus)
                        } catch { menuError = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }
                    }.disabled(selection.isEmpty)
                }
                ToolbarItem(placement: .principal) {
                    let count = selection.intersection(model.pantry.owned).count
                    Text(verbatim: count == 0 ? L10n.tr("选择材料") : L10n.tr("已选 {0} 样", count))
                        .font(InkFont.item(17))
                        .foregroundStyle(theme.ink)
                        .monospacedDigit()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    InkConfirmButton { withAnimation(.easeOut(duration: 0.25)) { self.selection = nil } }
                }
            }
        }
        .cabinetActions(active: selection == nil, canSelect: !model.cabinet.isEmpty,
                        select: { withAnimation(.easeOut(duration: 0.25)) { selection = [] } },
                        add: { router.isAddingIngredients = true })
        .menuSaveError($menuError)
        .onDisappear { selection = nil }
        .sheet(item: $detail, onDismiss: {
            if let pendingRecipe { openRecipe(pendingRecipe) }
            pendingRecipe = nil
        }) { route in
            IngredientDetailContainer(ingredientID: route.id, brand: route.brand) { recipe in
                pendingRecipe = recipe.id
                detail = nil
            }
            .inkZoomDestination(route.source)
        }
        .sheet(item: $raid) { KitchenContainer(raid: $0) }
    }
}

struct IngredientRoute: Identifiable, Hashable {
    let id: IngredientID
    var source: String? = nil
    var brand: String? = nil
}

struct IngredientDetailContainer: View {
    @State private var managing = false
    let ingredientID: IngredientID
    var brand: String? = nil
    let openRecipe: (Recipe) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme

    var body: some View {
        if let ingredient = model.catalog[ingredientID] {
            NavigationStack {
                IngredientDetailScreen(
                    model: .init(entry: entry,
                                 coveredBy: model.coveringIngredient(for: ingredientID), ingredient: ingredient,
                                 usedIn: usedIn(ingredient), isOnList: model.onShoppingList.contains(ingredientID), catalog: model.catalog),
                    actions: .init(
                        toggleRunningLow: {
                            if let bottle { model.setBottle(bottle, state: bottle.isRunningLow ? 0 : 1) }
                            else if brand == nil { model.toggleRunningLow(ingredientID) }
                        },
                        addToShoppingList: { ingredient, reason in
                            model.addToShoppingList(ingredient.id, reason: reason, allowOwned: true)
                            InkFeedback.added()
                        },
                        remove: {
                            if let bottle { model.setBottle(bottle, state: 2) }
                            else if brand == nil { model.remove([ingredientID]) }
                            dismiss()
                        },
                        add: {
                            model.add([ingredientID])
                            InkFeedback.saved()
                        },
                        openRecipe: openRecipe
                    )
                )
                .inkToolbar { ToolbarItem(placement: .topBarLeading) { Button(L10n.tr("管理品牌")) { managing = true } } }
                .sheet(isPresented: $managing) { BottleManager(ingredient: ingredient) }
                .sheetCloseButton { dismiss() }
                .toolbarBackground(.hidden, for: .navigationBar)
            }.localizedInterface()
            .presentationBackground { PaperBackground() }
        }
    }

    private var bottle: AppModel.Bottle? {
        guard let brand else { return nil }
        return model.bottles(for: ingredientID).first { $0.brand.localizedCaseInsensitiveCompare(brand) == .orderedSame }
    }

    private var entry: CabinetEntry? {
        guard let entry = model.cabinet.first(where: { $0.id == ingredientID }) else { return nil }
        guard let brand else { return entry }
        return entry.shelfEntries.first { ($0.brand ?? "").localizedCaseInsensitiveCompare(brand) == .orderedSame }
    }

    /// Drinks that call for this ingredient at any level of specificity, makeable ones first.
    private func usedIn(_ ingredient: Ingredient) -> [DrinkSummary] {
        let catalog = model.catalog
        let lineage = Set(catalog.lineage(of: ingredient.id))
        return model.menu.all
            .filter { drink in
                drink.recipe.items.contains { item in
                    lineage.contains(item.ingredient) || catalog.lineage(of: item.ingredient).contains(ingredient.id)
                }
            }
            .sorted { lhs, rhs in
                lhs.missing.count != rhs.missing.count ? lhs.missing.count < rhs.missing.count : lhs.recipe.name < rhs.recipe.name
            }
    }
}

struct NextBottleContainer: View {
    @State private var detail: IngredientRoute?
    @State private var pendingRecipe: String?
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openRecipe) private var openRecipe

    var body: some View {
        NextBottleScreen(
            model: .init(suggestions: model.suggestions, catalog: model.catalog, onList: model.onShoppingList),
            actions: .init(
                addToShoppingList: { ingredient, reason in
                    model.addToShoppingList(ingredient.id, reason: reason)
                    InkFeedback.added()
                },
                openIngredient: { detail = IngredientRoute(id: $0.id) },
                openRecipe: { recipe in openRecipe(recipe.id) },
                add: { router.isAddingIngredients = true }
            )
        )
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $detail, onDismiss: {
            if let pendingRecipe { openRecipe(pendingRecipe) }
            pendingRecipe = nil
        }) { route in
            IngredientDetailContainer(ingredientID: route.id) { recipe in
                pendingRecipe = recipe.id
                detail = nil
            }
        }
    }
}


/// 品牌与库存 for one ingredient: what the sheet changed is written when it is confirmed.
private struct BottleManager: View {
    let ingredient: Ingredient
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            BrandStockScreen(
                model: .init(ingredient: ingredient, brands: model.bottles(for: ingredient.id).map {
                    .init(name: $0.brand, stock: $0.isRunningLow ? .low : .have)
                }, products: model.catalog.products.filter { $0.artwork != nil && model.catalog.related($0.ingredient, ingredient.id) }),
                actions: .init(save: save, close: { dismiss() })
            )
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
    }

    /// Writes only what changed. A brand added here and marked 没有 before saving is never stored.
    private func save(_ brands: [BrandStockScreen.Brand]) {
        let stored = Dictionary(model.bottles(for: ingredient.id).map { ($0.brand.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        for brand in brands {
            if let bottle = stored[brand.id] {
                if brand.stock != (bottle.isRunningLow ? .low : .have) { model.setBottle(bottle, state: brand.stock.rawValue) }
            } else if brand.stock != .gone {
                model.addBottle(ingredient.id, brand: brand.name)
                if brand.stock == .low, let added = model.bottles(for: ingredient.id).first(where: { $0.brand.lowercased() == brand.id }) {
                    model.setBottle(added, state: brand.stock.rawValue)
                }
            }
        }
        dismiss()
    }
}

private extension View {
    func cabinetActions(active: Bool, canSelect: Bool,
                        select: @escaping () -> Void, add: @escaping () -> Void) -> some View {
        BarEdgeReader { edge in
            inkToolbar {
                if active {
                    if canSelect {
                        ToolbarItem(placement: .topBarTrailing) {
                            CabinetAction(L10n.tr("选择"), symbol: "checkmark.circle", inWords: edge == nil, action: select)
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        CabinetAction(L10n.tr("添加材料"), symbol: "plus", action: add)
                    }
                }
            }
        }
    }
}

private struct CabinetAction: View {
    let title: String
    let symbol: String
    /// iPhone Duo's vertical bar takes symbols only.
    let inWords: Bool
    let action: () -> Void
    @Environment(\.inkTheme) private var theme

    init(_ title: String, symbol: String, inWords: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.inWords = inWords
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                if inWords {
                    Text(verbatim: title).font(InkFont.item(17)).fixedSize()
                } else {
                    Image(systemName: symbol).font(.system(size: 19, weight: .light))
                }
            }
            .foregroundStyle(theme.ink)
            .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
