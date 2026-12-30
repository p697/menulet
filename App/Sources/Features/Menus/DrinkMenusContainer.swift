import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// 酒单: this month's picture, the menus kept, and the way to have friends over.
struct DrinkMenusContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var creating = false
    @State private var pendingCreation: MenuCreationSheet.Way?
    @State private var error: String?

    private var actions: MenuWall.Actions {
        var actions = MenuWall.Actions(
            month: { let today = Day(); router.push(.month(today.year, today.month), in: .drinkMenus) },
            year: { router.push(.year, in: .drinkMenus) },
            party: { router.push(.party, in: .drinkMenus) },
            open: { router.push($0.isDraft ? .drinkMenu($0.id) : .prints($0.id), in: .drinkMenus) },
            create: { creating = true })
        actions.archive = { router.push(.prints(nil), in: .drinkMenus) }
        return actions
    }

    var body: some View {
        MenuWall(month: model.thisMonth, menus: model.drinkMenus.map(DefaultDrinkMenus.forDisplay), catalog: model.catalog,
                 evening: model.party.night?.orders.count, actions: actions)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationTitle(L10n.tr("酒单"))
            .sheet(isPresented: $creating, onDismiss: {
                guard let way = pendingCreation else { return }
                pendingCreation = nil
                if way == .colours { router.pickDrinks() } else { create(ingredients: way == .ingredients) }
            }) {
                MenuCreationSheet { way in
                    pendingCreation = way
                    creating = false
                }
            }
            .menuSaveError($error)
    }

    private func create(ingredients: Bool) {
        var menu = DrinkMenu()
        menu.selectedPosterStyle = .dusk
        do {
            try model.saveDrinkMenu(menu)
            router.push(.drinkMenu(menu.id, ingredients: ingredients), in: .drinkMenus)
        } catch { self.error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }
    }
}

/// The actual prints, turned one by one, before opening a saved menu for editing or an evening. Without an `id`, the archive.
struct PrintsContainer: View {
    let id: UUID?
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var printPreview: DrinkMenu?
    @State private var showingExports = false
    @State private var rendering = false
    @State private var inviting: DrinkMenu?
    @State private var error: String?

    private var actions: DrinkMenuLibrary.Actions {
        var actions = DrinkMenuLibrary.Actions(
            open: { open($0.id) },
            duplicate: { menu in
                perform {
                    let copy = menu.duplicate()
                    try model.saveDrinkMenu(copy)
                    open(copy.id)
                }
            },
            pin: { menu in change(menu) { $0.isPinned.toggle() } },
            archive: { menu in
                change(menu) { $0.isArchived.toggle() }
                if id != nil, error == nil { dismiss() }
            },
            delete: { menu in
                perform {
                    try model.deleteDrinkMenu(menu.id)
                    if id != nil { dismiss() }
                }
            }
        )
        actions.pour = {
            router.selectTab(.menu)
            router.paths[.menu] = []
        }
        actions.follow = { snapshot in
            router.follow(recipeID: snapshot.recipe.id, servings: snapshot.servings, snapshot: snapshot)
        }
        actions.share = { menu in
            printPreview = menu
            showingExports = true
        }
        actions.apply = { menu, style, enter in
            perform {
                guard let stored = model.drinkMenus.first(where: { $0.id == menu.id }) else { return }
                var latest = DefaultDrinkMenus.forDisplay(stored)
                latest.selectedPosterStyle = style
                try model.saveDrinkMenu(latest)
                if enter { open(menu.id) }
            }
        }
        actions.order = { inviting = $0 }
        return actions
    }

    var body: some View {
        DrinkMenuLibrary(menus: model.drinkMenus.map(DefaultDrinkMenus.forDisplay), catalog: model.catalog, start: id,
                         showingExport: showingExports, actions: actions)
            .modifier(MenuPrintExport(menu: printPreview, exporting: $rendering, showingExports: $showingExports))
            .partyInvitation($inviting)
            .navigationBarTitleDisplayMode(.inline)
            .barName(id == nil ? L10n.tr("已归档") : "")
            .paperBack()
            .toolbar(.hidden, for: .tabBar)
            .toolbarBackground(.hidden, for: .navigationBar)
            .menuSaveError($error)
    }

    private func open(_ id: UUID) { router.push(.drinkMenu(id), in: .drinkMenus) }
    private func change(_ menu: DrinkMenu, _ update: (inout DrinkMenu) -> Void) { perform { var changed = menu; update(&changed); try model.saveDrinkMenu(changed) } }
    private func perform(_ action: () throws -> Void) { do { try action() } catch { self.error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") } }
}

struct DrinkMenuContainer: View {
    let id: UUID
    var startsWithIngredients: Bool?
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(Router.self) private var router
    @State private var sheet: MenuSheet?
    @State private var designing = false
    @State private var exporting = false
    @State private var unsavedMenu: DrinkMenu?
    @State private var pending: MenuSheet?
    @State private var started = false
    @State private var awaitingPlus = false
    @State private var error: String?
    @State private var deleting = false
    @State private var managing = false

    private var menu: DrinkMenu? {
        unsavedMenu ?? model.drinkMenus.first(where: { $0.id == id }).map(DefaultDrinkMenus.forDisplay)
    }

    var body: some View {
        Group {
            if let menu {
                DrinkMenuWorkspace(menu: Binding(get: { self.menu ?? menu }, set: { save($0) }),
                                   designing: $designing, exporting: $exporting, isSaved: unsavedMenu == nil,
                                   actions: .init(ingredients: { sheet = .ingredients }, add: { sheet = .drinks },
                                                  open: { sheet = .drink($0) }, rename: { sheet = .metadata(focusName: true) }))
                .paperMenu(isPresented: $managing) {
                    Button(L10n.tr("编辑酒单"), systemImage: "pencil") { sheet = .metadata(focusName: false) }
                    Button(L10n.tr("复制酒单"), systemImage: "doc.on.doc") {
                        do { try model.saveDrinkMenu(menu.duplicate()); backToWall() } catch { saveError() }
                    }
                    Button(menu.isPinned ? L10n.tr("取消置顶") : L10n.tr("置顶"), systemImage: "pin") { update { $0.isPinned.toggle() } }
                    Button(menu.isArchived ? L10n.tr("移出归档") : L10n.tr("归档"), systemImage: "archivebox") {
                        if update({ $0.isArchived.toggle() }) { backToWall() }
                    }
                    Button(L10n.tr("删除"), systemImage: "trash", role: .destructive) { deleting = true }
                }
                .paperBack(enabled: !designing && !exporting && unsavedMenu == nil)
                .toolbar(.hidden, for: .tabBar)
                .toolbarBackground(.hidden, for: .navigationBar)
                .inkToolbar {
                    if !designing {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button { managing = true } label: { Label(L10n.tr("管理酒单"), systemImage: "ellipsis") }
                            .accessibilityIdentifier("menu.manage")
                            .confirmationDialog(L10n.tr("删除这份酒单？"), isPresented: $deleting, titleVisibility: .visible) {
                                Button(L10n.tr("删除"), role: .destructive) {
                                    do { try model.deleteDrinkMenu(id); backToWall() } catch { saveError() }
                                }
                            } message: { Text(L10n.tr("酒单中的原配方会保留。")) }
                            .disabled(exporting || unsavedMenu != nil)
                        }
                    }
                }
            } else {
                ContentUnavailableView(L10n.tr("酒单已删除"), systemImage: "menucard")
            }
        }
        .task {
            guard !started else { return }; started = true
            if let startsWithIngredients { sheet = startsWithIngredients ? .ingredients : .drinks }
        }
        .sheet(item: $sheet, onDismiss: {
            let next = pending; pending = nil
            if awaitingPlus {
                awaitingPlus = false
                if plus.hasPlus { sheet = .compose(nil) }
            } else { sheet = next }
        }) { route in
            if let menu { presentation(route, menu: menu) }
        }
        .alert(L10n.tr("没能保存"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            if unsavedMenu != nil {
                Button(L10n.tr("重试")) { if let unsavedMenu { save(unsavedMenu) } }
            }
            Button(L10n.tr("好"), role: .cancel) {}
        } message: { Text(error ?? "") }
        .inkToolbar {
            if unsavedMenu != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.tr("重试")) { if let unsavedMenu { save(unsavedMenu) } }
                        .accessibilityIdentifier("menu.retry-save")
                }
            }
        }
    }

    @ViewBuilder private func presentation(_ route: MenuSheet, menu: DrinkMenu) -> some View {
        switch route {
        case .ingredients:
            MenuIngredientsPicker(menu: menu) { ingredients in
                guard update(reportError: false, { $0.usesIngredients = true; $0.ingredients = ingredients }) else { return false }
                if menu.drinks.isEmpty { pending = .drinks }
                return true
            }
        case .drinks:
            MenuRecipePicker(menu: menu, create: {
                pending = model.canSavePersonalRecipe(UUID().uuidString, hasPlus: plus.hasPlus) ? .compose(nil) : .plus
                sheet = nil
            }, choose: { recipes in
                update(reportError: false) { document in for recipe in recipes { document.add(recipe, catalog: model.catalog) } }
            })
        case .compose(let original):
            RecipeEditorContainer(original: original, editing: original?.isPersonal == true, preferSavedRecipe: false, saved: { recipe in
                guard var document = self.menu else { throw CocoaError(.fileNoSuchFile) }
                if let original, let index = document.drinks.firstIndex(where: { $0.snapshot.recipe.id == original.id }) {
                    var replacement = DrinkMenu(); replacement.add(recipe, catalog: model.catalog)
                    if let snapshot = replacement.drinks.first?.snapshot { document.drinks[index].snapshot = snapshot }
                } else { document.add(recipe, catalog: model.catalog) }
                try model.saveDrinkMenu(document)
                unsavedMenu = nil
            })
        case .plus:
            PlusPaywallSheet(reason: .recipes).onAppear { awaitingPlus = true }
        case .metadata(let focusName):
            MenuMetadataSheet(menu: menu, focusName: focusName) { draft in
                update(reportError: false) { $0.title = draft.title; $0.subtitle = draft.subtitle; $0.date = draft.date }
            }
        case .drink(let drink):
            MenuRecipeSheet(drink: drink, catalog: model.catalog) {
                pending = .compose(drink.snapshot.recipe); sheet = nil
            }
        }
    }

    /// The print it was opened from may be gone, or another one.
    private func backToWall() { router.paths[.drinkMenus] = [] }

    @discardableResult private func update(reportError: Bool = true, _ change: (inout DrinkMenu) -> Void) -> Bool {
        guard var document = menu else { return false }
        change(&document)
        return save(document, reportError: reportError)
    }
    @discardableResult private func save(_ document: DrinkMenu, reportError: Bool = true) -> Bool {
        do {
            try model.saveDrinkMenu(document)
            unsavedMenu = nil
            return true
        } catch {
            // Retain the complete edited document for retry; never export an unsaved revision.
            unsavedMenu = document
            if reportError { saveError() }
            return false
        }
    }
    private func saveError() { error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }

    private enum MenuSheet: Identifiable {
        case ingredients, drinks, compose(Recipe?), metadata(focusName: Bool), drink(DrinkMenu.Drink), plus
        var id: String {
            switch self {
            case .ingredients: "ingredients"
            case .drinks: "drinks"
            case .compose: "compose"
            case .metadata: "metadata"
            case .drink(let drink): "drink-\(drink.id)"
            case .plus: "plus"
            }
        }
    }
}

extension View {
    func menuSaveError(_ error: Binding<String?>) -> some View {
        alert(L10n.tr("没能保存"), isPresented: Binding(get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } })) {
            Button(L10n.tr("好"), role: .cancel) { error.wrappedValue = nil }
        } message: { Text(error.wrappedValue ?? "") }
    }
}
