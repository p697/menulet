import Catalog
import Engine
import Ink
import Screens
import SwiftUI

struct DrinkMenusContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var archived = false
    @State private var managing = false
    @State private var selected: UUID?
    @State private var orders: [UUID: HouseOrder] = [:]
    @Environment(\.inkTheme) private var theme
    @State private var creating = false
    @State private var pendingCreation: Bool?
    @State private var error: String?

    private var libraryActions: DrinkMenuLibrary.Actions {
        var actions = DrinkMenuLibrary.Actions(
            open: { open($0.id) },
            create: { creating = true },
            duplicate: { menu in
                perform {
                    let copy = menu.duplicate()
                    try model.saveDrinkMenu(copy)
                    open(copy.id)
                }
            },
            pin: { menu in change(menu) { $0.isPinned.toggle() } },
            archive: { menu in change(menu) { $0.isArchived.toggle() } },
            delete: { menu in perform { try model.deleteDrinkMenu(menu.id) } }
        )
        actions.order = { menu in
            router.push(.drinkMenu(menu.id, guests: true), in: .drinkMenus)
        }
        return actions
    }

    var body: some View {
        let books = model.homeMenus
        let current = books.first { $0.id == selected } ?? books.first
        Group {
            if !managing, let menu = current {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        StudioHeader("Menus") { router.push(.find, in: .drinkMenus) }
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 16) { choices(books, menu) }
                            InkScroll(.horizontal) { HStack(spacing: 24) { choices(books, menu) } }
                        }.fixedSize(horizontal: false, vertical: true)
                        Divider()
                    }.padding(.horizontal, 19).frame(maxWidth: 680)
                    GuestMenuScreen(menu: menu, catalog: model.catalog, order: Binding(
                        get: { orders[menu.id] ?? HouseOrder() },
                        set: { orders[menu.id] = $0 }
                    ), manage: { managing = true }) { snapshot in
                        router.follow(recipeID: snapshot.recipe.id, servings: snapshot.servings, snapshot: snapshot)
                    }.id(menu.id)
                }.background(PaperBackground())
            } else {
                DrinkMenuLibrary(menus: model.drinkMenus, archived: archived, actions: libraryActions)
            }
        }
        .onChange(of: books) {
            var valid: [UUID: HouseOrder] = [:]
            for book in books {
                if var order = orders[book.id] {
                    order.reconcile(with: book)
                    valid[book.id] = order
                }
            }
            orders = valid
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarVisibility(managing || current == nil ? .visible : .hidden, for: .navigationBar)
        .tabPageHeader(archived ? L10n.tr("已归档") : L10n.tr("酒单"))
        .toolbar {
            if managing || current == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(archived ? L10n.tr("酒单") : L10n.tr("已归档"), systemImage: archived ? "menucard" : "archivebox") { archived.toggle() }
                        .accessibilityIdentifier("menus.archive")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("新建酒单"), systemImage: "plus") { creating = true }.accessibilityIdentifier("menus.create")
                }
            }
        }
        .inkToolbar(.hidden) {
            if managing && current != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("完成"), systemImage: "checkmark") {
                        archived = false
                        managing.toggle()
                    }.accessibilityIdentifier("menus.manage")
                }
            }
        }
        .sheet(isPresented: $creating, onDismiss: {
            guard let ingredients = pendingCreation else { return }
            pendingCreation = nil
            create(ingredients: ingredients)
        }) {
            MenuCreationSheet { ingredients in
                pendingCreation = ingredients
                creating = false
            }
        }
        .menuSaveError($error)
    }

    private func label(_ menu: DrinkMenu) -> String {
        guard DefaultDrinkMenus.isUnedited(menu) else { return menu.displayTitle }
        switch menu.title {
        case DefaultDrinkMenus.afternoon.title: return L10n.tr("午后")
        case DefaultDrinkMenus.afterDinner.title: return L10n.tr("餐后")
        default: return menu.displayTitle
        }
    }

    @ViewBuilder private func choices(_ books: [DrinkMenu], _ current: DrinkMenu) -> some View {
        ForEach(books) { book in
            if book.id != books.first?.id { Spacer(minLength: 0) }
            Button { selected = book.id } label: {
                Text(verbatim: label(book)).font(InkFont.body(15)).fixedSize()
                    .frame(minHeight: 44).foregroundStyle(current.id == book.id ? theme.accent : theme.ink)
                    .overlay(alignment: .bottom) { if current.id == book.id { theme.accent.frame(height: 2) } }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(book.id == current.id ? .isSelected : [])
        }
    }

    private func open(_ id: UUID, ingredients: Bool? = nil) { router.push(.drinkMenu(id, ingredients: ingredients), in: .drinkMenus) }
    private func create(ingredients: Bool) {
        perform { let menu = DrinkMenu(); try model.saveDrinkMenu(menu); archived = false; open(menu.id, ingredients: ingredients) }
    }
    private func change(_ menu: DrinkMenu, _ update: (inout DrinkMenu) -> Void) { perform { var changed = menu; update(&changed); try model.saveDrinkMenu(changed) } }
    private func perform(_ action: () throws -> Void) { do { try action() } catch { self.error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") } }
}

struct DrinkMenuContainer: View {
    let id: UUID
    var startsWithIngredients: Bool?
    var startsWithGuests = false
    @State private var ordering = false
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: MenuSheet?
    @State private var designing = false
    @State private var exporting = false
    @State private var unsavedMenu: DrinkMenu?
    @State private var pending: MenuSheet?
    @State private var started = false
    @State private var awaitingPlus = false
    @State private var error: String?
    @State private var deleting = false

    private var menu: DrinkMenu? { unsavedMenu ?? model.drinkMenus.first { $0.id == id } }

    var body: some View {
        Group {
            if let menu {
                DrinkMenuWorkspace(menu: Binding(get: { self.menu ?? menu }, set: { save($0) }),
                                   designing: $designing, exporting: $exporting, ordering: $ordering, isSaved: unsavedMenu == nil,
                                   actions: .init(ingredients: { sheet = .ingredients }, add: { sheet = .drinks },
                                                  open: { sheet = .drink($0) }, rename: { sheet = .metadata(focusName: true) }))
                .navigationBarBackButtonHidden(designing || exporting || unsavedMenu != nil)
                .toolbar(.hidden, for: .tabBar)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar {
                    if !designing {
                        ToolbarItem(placement: .topBarTrailing) {
                            Menu {
                                Button(L10n.tr("编辑酒单"), systemImage: "pencil") { sheet = .metadata(focusName: false) }
                                Button(L10n.tr("复制酒单"), systemImage: "doc.on.doc") {
                                    do { try model.saveDrinkMenu(menu.duplicate()); dismiss() } catch { saveError() }
                                }
                                Button(menu.isPinned ? L10n.tr("取消置顶") : L10n.tr("置顶"), systemImage: "pin") { update { $0.isPinned.toggle() } }
                                Button(menu.isArchived ? L10n.tr("移出归档") : L10n.tr("归档"), systemImage: "archivebox") {
                                    if update({ $0.isArchived.toggle() }) { dismiss() }
                                }
                                Button(L10n.tr("删除"), systemImage: "trash", role: .destructive) { deleting = true }
                            } label: { Label(L10n.tr("管理酒单"), systemImage: "ellipsis") }
                            .accessibilityIdentifier("menu.manage")
                            .confirmationDialog(L10n.tr("删除这份酒单？"), isPresented: $deleting, titleVisibility: .visible) {
                                Button(L10n.tr("删除"), role: .destructive) {
                                    do { try model.deleteDrinkMenu(id); dismiss() } catch { saveError() }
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
            else if startsWithGuests, menu?.drinks.isEmpty == false { ordering = true }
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
        .toolbar {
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
