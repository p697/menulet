import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// Owns the single local draft, shopping writes and the rendered note. Screens only receive values and bindings.
struct PartyPrepContainer: View {
    static let draftKey = LocalUserData.partyDraftKey
    let follow: (Recipe, Int) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme
    @State private var draft: PartyDraft
    @State private var picker: PickerRoute?
    @State private var batch: BatchRoute?
    @State private var shareImage: ShareImage?
    @State private var added = false

    init(seed: Recipe? = nil, servings: Int = 1, follow: @escaping (Recipe, Int) -> Void) {
        self.follow = follow
        var saved = PartyDraft.read(UserDefaults.standard.data(forKey: Self.draftKey) ?? Data())
        if let seed {
            // An explicit bottle starts its own next gathering; the screen shows the chosen serving count before any
            // shopping writes. The draft is not written until the sheet appears.
            saved = PartyDraft(guests: min(max(servings, 1), 200), recipeIDs: seed.isNonAlcoholic ? [] : [seed.id],
                               alcoholFreeID: seed.isNonAlcoholic ? seed.id : nil,
                               alcoholFreeGuests: seed.isNonAlcoholic ? min(max(servings, 1), 200) : 0)
        }
        _draft = State(initialValue: saved)
    }

    private var plan: PartyPrep.Plan {
        PartyPrep.plan(recipes: (draft.recipeIDs + [draft.alcoholFreeID].compactMap { $0 }).compactMap(model.catalog.recipe),
                       guests: draft.guests, perGuest: draft.perGuest, pantry: model.pantry, catalog: model.catalog,
                       alcoholFreeGuests: draft.alcoholFreeGuests, runningLow: Set(model.cabinet.filter(\.isRunningLow).map(\.id)))
    }

    var body: some View {
        let plan = self.plan
        NavigationStack {
            PartyPrepScreen(catalog: model.catalog, plan: plan, draft: $draft, shoppingAdded: added,
                            choose: { picker = pickerRoute(alcoholFree: $0) },
                            batch: { batch = BatchRoute(recipe: $0, servings: $1) },
                            addShopping: { addShopping(plan) })
                .sheetCloseButton { dismiss() }
                .inkToolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(L10n.tr("分享"), systemImage: "square.and.arrow.up") { share(plan) }.disabled(plan.drinks.isEmpty)
                    }
                }
                .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
        .onAppear {
            var seen = Set<String>()
            draft.recipeIDs = Array(draft.recipeIDs.filter { id in
                guard let recipe = model.catalog.recipe(id), !recipe.isNonAlcoholic else { return false }
                return seen.insert(recipe.cocktailID).inserted
            }.prefix(3))
            if let id = draft.alcoholFreeID, model.catalog.recipe(id).map({
                $0.isNonAlcoholic && model.catalog.isAlcoholFree($0.items)
            }) != true { draft.alcoholFreeID = nil }
            draft.guests = min(max(draft.guests, 1), 200)
            draft.perGuest = min(max(draft.perGuest, 1), 3)
            draft.alcoholFreeGuests = draft.alcoholFreeID == nil ? 0 : min(max(draft.alcoholFreeGuests, 1), draft.guests)
            persist()
        }
        .onChange(of: draft) { old, new in
            var oldSettings = old, newSettings = new
            oldSettings.checked = []; newSettings.checked = []
            if oldSettings != newSettings {
                draft.checked = []
                draft.alcoholFreeGuests = min(draft.alcoholFreeGuests, draft.guests)
                added = false
            }
            persist()
        }
        .sheet(item: $picker) { route in
            PartyRecipePicker(page: route.page) { recipe in
                // One pick per opening: the page still answers taps while it slides away.
                guard picker != nil else { return }
                if recipe.isNonAlcoholic { draft.alcoholFreeID = recipe.id; draft.alcoholFreeGuests = max(1, draft.alcoholFreeGuests) }
                else if draft.recipeIDs.count < 3 { draft.recipeIDs.append(recipe.id) }
                picker = nil
            }
        }
        .sheet(item: $batch) { route in
            BatchContainer(recipe: route.recipe, container: .servings(route.servings), follow: follow, allowsParty: false)
        }
        .sheet(item: $shareImage) { item in ActivitySheet(items: [item.image]) { shareImage = nil } }
    }

    /// The choices are settled when the picker opens. Were they to follow the draft, the drink just picked would leave the
    /// list and the lines below would move up under the finger.
    private func pickerRoute(alcoholFree: Bool) -> PickerRoute {
        let excluded = Set(draft.recipeIDs.compactMap { model.catalog.recipe($0)?.cocktailID })
        let choices = (model.menu.all + model.menu.nonAlcoholic).filter {
            $0.recipe.isNonAlcoholic == alcoholFree && !excluded.contains($0.recipe.cocktailID)
                && (!alcoholFree || ($0.strength.isKnown && $0.strength.abv == 0))
        }
        return PickerRoute(page: .init(drinks: choices, catalog: model.catalog))
    }

    private func persist() { UserDefaults.standard.set(draft.data, forKey: Self.draftKey) }

    private func addShopping(_ plan: PartyPrep.Plan) {
        for (ingredient, lines) in Dictionary(grouping: plan.shopping, by: { $0.ingredient.id }) {
            let reason = ShoppingReason.party(lines.map(HostingText.quantity)).stored
            model.addToShoppingList(ingredient, reason: reason, allowOwned: true, updatingReason: true)
        }
        if plan.iceKG > 0 {
            let reason = ShoppingReason.party([.ice(kilograms: plan.iceKG, pounds: plan.icePounds)]).stored
            model.addToShoppingList("ice", reason: reason, allowOwned: true, updatingReason: true)
        }
        added = true
    }

    private func share(_ plan: PartyPrep.Plan) {
        let note = PartyPrepNote(plan: plan, date: draft.date, catalog: model.catalog, checked: draft.checked)
            .padding(24).frame(width: 440).fixedSize(horizontal: false, vertical: true).background(PaperBackground())
        if let image = renderShareImage(note, theme: theme, scale: 2) { shareImage = ShareImage(image: UIImage(cgImage: image)) }
    }

    private struct PickerRoute: Identifiable { let id = UUID(); let page: MenuScreen.Model }
    private struct ShareImage: Identifiable { let id = UUID(); let image: UIImage }
    private struct BatchRoute: Identifiable { var id: String { recipe.id }; let recipe: Recipe; let servings: Int }
}

struct BatchContainer: View {
    let recipe: Recipe
    let follow: (Recipe, Int) -> Void
    let allowsParty: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var container: Batch.Container
    @State private var partyServings: Int?

    init(recipe: Recipe, container: Batch.Container = .millilitres(750), follow: @escaping (Recipe, Int) -> Void, allowsParty: Bool = true) {
        self.recipe = recipe; self.follow = follow; self.allowsParty = allowsParty; _container = State(initialValue: container)
    }

    var body: some View {
        NavigationStack {
            BatchScreen(recipe: recipe, catalog: model.catalog, container: $container,
                        follow: { follow(recipe, $0) }, addToParty: allowsParty ? { partyServings = $0 } : nil,
                        replacesParty: {
                            let saved = PartyDraft.read(UserDefaults.standard.data(forKey: PartyPrepContainer.draftKey) ?? Data())
                            return !saved.recipeIDs.isEmpty || saved.alcoholFreeID != nil
                        })
                .sheetCloseButton { dismiss() }
                .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
        .sheet(isPresented: Binding(get: { partyServings != nil }, set: { if !$0 { partyServings = nil } })) {
            PartyPrepContainer(seed: recipe, servings: partyServings ?? 1, follow: follow)
        }
    }
}

private struct PartyRecipePicker: View {
    let page: MenuScreen.Model
    let choose: (Recipe) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            DrinkPickerScreen(model: page, query: $query, open: choose)
                .sheetCloseButton { dismiss() }
                .toolbarBackground(.hidden, for: .navigationBar)
        }.localizedInterface().presentationBackground { PaperBackground() }
    }
}

extension View {
    func partyPlanner() -> some View { modifier(PartyPlannerEntry()) }
}

private struct PartyPlannerEntry: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var presented = false
    @State private var pendingFollow: (Recipe, Int)?

    func body(content: Content) -> some View {
        content.inkToolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.tr("朋友要来"), systemImage: "person.2") { presented = true }
            }
        }
        .sheet(isPresented: $presented, onDismiss: {
            if let (recipe, servings) = pendingFollow {
                pendingFollow = nil
                router.follow(recipeID: recipe.id, servings: servings, snapshot: model.snapshot(of: recipe, servings: servings))
            }
        }) {
            PartyPrepContainer { recipe, servings in pendingFollow = (recipe, servings); presented = false }
        }
    }
}
