import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// 酒单: this month's picture, the menus kept, and the way to have friends over.
struct DrinkMenusContainer: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var error: String?

    private var actions: MenuWall.Actions {
        var actions = MenuWall.Actions(
            month: { let page = model.leadingMonth; router.push(.month(page.year, page.month), in: .drinkMenus) },
            year: { router.push(.year, in: .drinkMenus) },
            party: {
                if !model.party.isUnderWay() { model.party.layAside() }
                router.push(.party, in: .drinkMenus)
            },
            open: { router.push(.prints($0.id), in: .drinkMenus) },
            create: { router.pickDrinks() })
        actions.archive = { router.push(.prints(nil), in: .drinkMenus) }
        actions.resume = { id in
            model.party.take(up: id)
            router.push(.party, in: .drinkMenus)
        }
        actions.finish = { id in
            model.party.take(up: id)
            guard let night = model.party.night else { return }
            if night.orders.isEmpty {
                // Nobody ordered on this phone, so there is nothing to count. The menu joins the others.
                do { try model.keep(night, empty: [], on: night.date); model.party.night = nil }
                catch { self.error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }
            } else {
                model.party.night?.stage = .closing
                router.push(.party, in: .drinkMenus)
            }
        }
        return actions
    }

    var body: some View {
        MenuWall(month: model.leadingMonth, menus: model.drinkMenus.map(DefaultDrinkMenus.forDisplay), catalog: model.catalog,
                 evening: model.party.isUnderWay(), open: model.party.open(), actions: actions)
            .menuSaveError($error)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationTitle(L10n.tr("酒单"))
    }
}

/// The actual prints, turned one by one. A menu is read, changed, shared and handed round here. Without an `id`, the archive.
struct PrintsContainer: View {
    let id: UUID?
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var printPreview: DrinkMenu?
    @State private var showingExports = false
    @State private var rendering = false
    @State private var inviting: DrinkMenu?
    @State private var sheet: Sheet?
    /// What opens when the sheet on screen has gone.
    @State private var next: Sheet?
    @State private var error: String?

    private enum Sheet: Identifiable, Hashable {
        case ingredients(UUID)
        case drinks(UUID, place: UUID?), special(UUID, place: UUID?)
        var id: Self { self }
        var menu: UUID { switch self { case .ingredients(let id), .drinks(let id, _), .special(let id, _): id } }
    }

    private var actions: DrinkMenuLibrary.Actions {
        var actions = DrinkMenuLibrary.Actions(
            open: { open($0.id) },
            duplicate: { menu in
                perform {
                    let copy = menu.duplicate()
                    try model.saveDrinkMenu(copy)
                    // The copy takes the page's place, so that the way back is still the wall.
                    if id == nil { open(copy.id) } else { router.paths[.drinkMenus] = [.prints(copy.id)] }
                }
            },
            pin: { menu in change(menu) { $0.isPinned.toggle() } },
            archive: { menu in if change(menu, { $0.isArchived.toggle() }), id != nil { dismiss() } },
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
        actions.change = { menu, edit in change(menu, edit) }
        actions.offered = { model.offered(for: $0) }
        actions.browse = { sheet = .drinks($0.id, place: $1) }
        actions.ingredients = { sheet = .ingredients($0.id) }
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
            .sheet(item: $sheet, onDismiss: { (sheet, next) = (next, nil) }) { sheet in
                if let menu = shown(sheet.menu) { presentation(sheet, menu: menu) }
            }
            .menuSaveError($error)
    }

    @ViewBuilder private func presentation(_ route: Sheet, menu: DrinkMenu) -> some View {
        switch route {
        case .ingredients:
            MenuIngredientsPicker(menu: menu) { ingredients in
                save(menu) { $0.usesIngredients = true; $0.ingredients = ingredients }
            }
        case .drinks(_, let place):
            MenuRecipePicker(menu: menu, create: {
                next = .special(menu.id, place: place)
                sheet = nil
            }, choose: { recipes in save(menu) { $0.put(recipes, for: place, catalog: model.catalog) } })
        case .special(_, let place):
            RecipeEditorContainer(original: nil, editing: false, preferSavedRecipe: false, saved: { recipe in
                guard save(menu, { $0.put([recipe], for: place, catalog: model.catalog) }) else { throw CocoaError(.fileWriteUnknown) }
            })
        }
    }

    private func shown(_ id: UUID) -> DrinkMenu? { model.drinkMenus.first { $0.id == id }.map(DefaultDrinkMenus.forDisplay) }
    private func open(_ id: UUID) { router.push(.prints(id), in: .drinkMenus) }

    /// The change is made to the menu as it was saved: how a page names its evening is never written into it.
    private func save(_ menu: DrinkMenu, _ update: (inout DrinkMenu) -> Void) -> Bool {
        guard var latest = shown(menu.id) else { return false }
        update(&latest)
        do { try model.saveDrinkMenu(latest); return true } catch { return false }
    }

    @discardableResult private func change(_ menu: DrinkMenu, _ update: (inout DrinkMenu) -> Void) -> Bool {
        let saved = save(menu, update)
        if !saved { error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }
        return saved
    }

    private func perform(_ action: () throws -> Void) { do { try action() } catch { self.error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") } }
}

extension View {
    func menuSaveError(_ error: Binding<String?>) -> some View {
        alert(L10n.tr("没能保存"), isPresented: Binding(get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } })) {
            Button(L10n.tr("好"), role: .cancel) { error.wrappedValue = nil }
        } message: { Text(error.wrappedValue ?? "") }
    }
}
