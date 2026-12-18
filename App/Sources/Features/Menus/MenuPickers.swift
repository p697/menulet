import Catalog
import Engine
import Ink
import Screens
import SwiftUI

struct MenuIngredientsPicker: View {
    let menu: DrinkMenu
    let save: ([Ingredient]) -> Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<IngredientID>
    @State private var creation: Creation?
    @State private var error: String?
    private struct Creation: Identifiable { let id = UUID(); let name: String }

    init(menu: DrinkMenu, save: @escaping ([Ingredient]) -> Bool) {
        self.menu = menu; self.save = save; _selection = State(initialValue: menu.ingredientIDs)
    }
    private var catalog: Catalog { menu.catalog(merging: model.catalog) }
    var body: some View {
        let confirm = menu.drinks.isEmpty ? L10n.tr("下一步") : L10n.tr("保存修改")
        NavigationStack {
            IngredientPickerScreen(model: .init(title: L10n.tr("本次原料"), groups: groups, catalog: catalog,
                                                confirmTitle: confirm, emptyConfirmTitle: confirm),
                selection: $selection,
                preview: { ids in
                    let matcher = Matcher(catalog: catalog), index = matcher.index(for: Pantry(owned: ids, includesStaples: false))
                    return Set(catalog.recipes.filter { matcher.match($0, index: index).canMake }.map(\.cocktailID)).count
                }, actions: .init(done: {
                    if save(selection.sorted().compactMap { catalog[$0] }) { dismiss() }
                    else { error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }
                }, custom: { creation = Creation(name: $0) }, cancel: { dismiss() }))
                .menuSaveError($error)
                .inkToolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(L10n.tr("加入酒柜原料"), systemImage: "cabinet") { selection.formUnion(model.pantry.owned) }
                            .disabled(model.pantry.owned.isEmpty)
                    }
                }
                .sheet(item: $creation) { request in
                    NewRecipeIngredient(draft: CustomIngredientDraft(suggesting: request.name, catalog: catalog)) {
                        selection.insert($0.id); creation = nil
                    }
                }
        }.localizedInterface().presentationDetents([.large]).presentationBackground { PaperBackground() }
    }
    private var groups: [PickerGroup] {
        var groups = PickerGroup.defaultGroups(catalog: catalog)
        if !model.cabinet.isEmpty { groups.insert(.init(title: L10n.tr("我的酒柜"), items: model.cabinet.map(\.ingredient)), at: 0) }
        groups.append(.init(title: L10n.tr("基础材料"), items: Catalog.staples))
        return groups
    }
}

struct MenuRecipePicker: View {
    let menu: DrinkMenu
    /// Nil for normal additions; a captured list when creating from 今晚能调.
    let candidates: [DrinkSummary]?
    let create: (() -> Void)?
    let choose: ([Recipe]) -> Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selected: Set<String> = []
    @State private var choices: [DrinkSummary] = []
    @State private var page: MenuScreen.Model?
    @State private var error: String?

    init(menu: DrinkMenu, candidates: [DrinkSummary]? = nil, create: (() -> Void)? = nil, choose: @escaping ([Recipe]) -> Bool) {
        self.menu = menu; self.candidates = candidates; self.create = create; self.choose = choose
    }

    private var selection: SearchScreen.Selection {
        let scopes: [RecipePickerScope] = candidates != nil ? [] : menu.usesIngredients ? [.ready, .all, .personal] : [.all, .personal]
        return .init(selected: selected, existing: Set(menu.drinks.map { $0.snapshot.recipe.id }), scopes: scopes,
                     showsAvailability: menu.usesIngredients, toggleVisible: candidates == nil ? nil : { toggleShown($0) })
    }

    @ViewBuilder private var content: some View {
        if let page {
            DrinkPickerScreen(model: page, query: $query,
                title: candidates == nil ? L10n.tr("添加酒款") : L10n.tr("制作酒单"), selection: selection,
                initialScope: candidates == nil && menu.usesIngredients ? .ready : .all,
                confirmTitle: candidates == nil ? L10n.tr("加入酒单（{0}）", selected.count) : L10n.tr("制作酒单（{0}）", selected.count),
                confirmEnabled: !selected.isEmpty, confirm: confirm, open: { toggle($0.id) })
        } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(PaperBackground()) }
    }

    @ToolbarContentBuilder private var creationToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if candidates == nil, let create {
                Button(L10n.tr("新建特调"), systemImage: "plus", action: create)
                    .accessibilityIdentifier("menu.new-special")
            }
        }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .sheetCloseButton { dismiss() }
                .inkToolbar { creationToolbar }
                .task {
                    choices = candidates ?? menu.candidates(in: model.catalog)
                    page = MenuScreen.Model(drinks: choices, catalog: menu.catalog(merging: model.catalog))
                }
                .menuSaveError($error)
        }.localizedInterface().presentationDetents([.large]).presentationBackground { PaperBackground() }
    }

    private func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) }
        else if menu.drinks.count + selected.count < 100 { selected.insert(id) }
        else { error = L10n.tr("一份酒单最多收录 100 款酒。") }
    }

    private func toggleShown(_ ids: Set<String>) {
        if selected.isSuperset(of: ids) { selected.subtract(ids) }
        else {
            let selection = selected.union(ids)
            guard selection.count + menu.drinks.count <= 100 else {
                error = L10n.tr("一份酒单最多收录 100 款酒。"); return
            }
            selected = selection
        }
    }

    private func confirm() {
        if choose(choices.filter { selected.contains($0.id) }.map(\.recipe)) { dismiss() }
        else { error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }
    }
}

struct MenuRecipeSheet: View {
    let drink: DrinkMenu.Drink
    let catalog: Catalog
    let edit: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            InkScroll {
                VStack(alignment: .leading, spacing: 22) {
                    DrinkIllustration(drink.snapshot.recipe).frame(height: 160).frame(maxWidth: .infinity)
                    Text(drink.snapshot.recipe.name).font(InkFont.display(30))
                    Text(drink.composition(in: catalog, measures: true)).font(InkFont.body(17))
                    ForEach(Array(drink.snapshot.recipe.steps.enumerated()), id: \.offset) { index, step in
                        Text(verbatim: "\(index + 1). " + step).font(InkFont.body(16))
                    }
                    Button(L10n.tr("修改配方"), action: edit).buttonStyle(.inkSecondary)
                }.padding(24)
            }.background(PaperBackground()).sheetCloseButton { dismiss() }
        }.localizedInterface().presentationDetents([.large]).presentationBackground { PaperBackground() }
    }
}

/// The recipe page adds to a saved menu without changing the recipe or the cabinet.
struct MenuDestinationPicker: View {
    let recipe: Recipe
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    var body: some View {
        NavigationStack {
            List {
                Button(L10n.tr("新建酒单"), systemImage: "plus") { add(to: DrinkMenu()) }
                ForEach(DrinkMenu.sorted(model.drinkMenus)) { menu in
                    Button { add(to: menu) } label: {
                        HStack {
                            Text(menu.displayTitle)
                            Spacer()
                            if menu.drinks.contains(where: { $0.snapshot.recipe.id == recipe.id }) { Image(systemName: "checkmark") }
                        }
                    }.disabled(menu.drinks.contains { $0.snapshot.recipe.id == recipe.id })
                }
            }.scrollContentBackground(.hidden).background(PaperBackground())
                .navigationTitle(L10n.tr("加入酒单")).navigationBarTitleDisplayMode(.inline)
                .sheetCloseButton { dismiss() }.menuSaveError($error)
        }.localizedInterface().presentationDetents([.large]).presentationBackground { PaperBackground() }
    }
    private func add(to menu: DrinkMenu) {
        var menu = menu
        menu.add(recipe, catalog: model.catalog)
        do { try model.saveDrinkMenu(menu); InkFeedback.saved(); dismiss() }
        catch { self.error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。") }
    }
}
