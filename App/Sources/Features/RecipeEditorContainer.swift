import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// "写一款配方" and "我的版本": the composer, the ingredient picker and saving. Saving never mutates a bundled recipe or
/// a historical snapshot.
struct RecipeEditorContainer: View {
    let original: Recipe?
    var editing = false
    var preferSavedRecipe = true
    var saved: (Recipe) throws -> Void = { _ in }
    var deleted: () -> Void = {}
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(\.dismiss) private var dismiss
    /// Filled in once, before the composer is drawn, so it remembers what it opened with.
    @State private var draft: RecipeDraft?
    @State private var counter: CoastSession?
    @State private var discarding = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @State private var error: String?
    @State private var choosingIngredient = false
    @State private var choosingPasted: RecipeText.Line?
    @State private var pasted: RecipeText.Reading?
    @State private var replacingDraft = false
    @State private var showingPlus = false

    var body: some View {
        Group {
            if let page = draft {
                // `Binding($draft)` unwraps by force, so the page still on its way out crashes once 放弃编辑 clears the draft.
                NavigationStack { composer(Binding(get: { draft ?? page }, set: { if draft != nil { draft = $0 } })) }
            } else if let counter {
                CoastCounter(game: counter, close: {
                    if counter.canUndo { discarding = true } else { dismiss() }
                }, record: { record(counter) })
                .interactiveDismissDisabled(counter.canUndo)
                .confirmationDialog(L10n.tr("放弃这次编辑？"), isPresented: $discarding, titleVisibility: .visible) {
                    Button(L10n.tr("放弃编辑"), role: .destructive) { dismiss() }
                }
                .onChange(of: reduced, initial: true) { counter.reduced = reduced }
                .onChange(of: phase) { if phase != .active { counter.settle() } }
                .onDisappear { counter.leave() }
            } else { PaperBackground() }
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
        .sheet(isPresented: $showingPlus, onDismiss: { if plus.hasPlus { save() } }) {
            PlusPaywallSheet(reason: .recipes)
        }
        .presentationSizing(.page)
        .sheet(isPresented: $choosingIngredient) {
            RecipeIngredientPicker { draft?.items.append(EditableMeasure(ingredient: $0.id)); choosingIngredient = false }
        }
        .sheet(item: $choosingPasted) { line in
            RecipeIngredientPicker(initialQuery: line.ingredientText) { ingredient in
                draft?.resolvePastedLine(line.id, ingredient: ingredient.id)
                choosingPasted = nil
            }
        }
        .onAppear {
            guard draft == nil, counter == nil else { return }
            if let original { draft = RecipeDraft(original, editing: editing, catalog: model.catalog) }
            else { counter = CoastSession(catalog: model.catalog, owned: model.pantry.owned, writing: true) }
        }
    }

    private func record(_ counter: CoastSession) {
        counter.settle()
        draft = counter.recipeDraft(in: model.catalog)
        error = nil
        pasted = nil
        replacingDraft = false
    }

    private func composer(_ draft: Binding<RecipeDraft>) -> some View {
        let deletable = editing && original?.isPersonal == true
        let deleteAction: (() -> Void)? = deletable ? { delete() } : nil
        let pasteAction: ((String) -> Void)? = original == nil ? { text in paste(text) } : nil
        let actions = RecipeRecord.Actions(
            save: { save() },
            cancel: { if counter != nil { self.draft = nil } else { dismiss() } },
            addIngredient: { choosingIngredient = true },
            delete: deleteAction,
            paste: pasteAction,
            replacePaste: { applyPaste(); replacingDraft = false },
            cancelPaste: { replacingDraft = false },
            choosePastedIngredient: { choosingPasted = $0 }
        )
        return RecipeRecord(model: .init(catalog: model.catalog, error: error, confirmingPaste: replacingDraft), draft: draft, actions: actions)
            .navigationTitle(original == nil ? L10n.tr("写一款配方") : L10n.tr("我的版本"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func paste(_ text: String) {
        let reading = RecipeText.parse(text, catalog: model.catalog)
        guard !reading.tooLong, !reading.lines.isEmpty else {
            error = L10n.tr("没读出配方材料，请粘贴中英文配方，并把每种材料写在单独一行。")
            return
        }
        pasted = reading
        let empty = CoastCup()
        if draft?.hasUserInput(initialGlass: empty.glass, initialIce: empty.ice) == true {
            replacingDraft = true
        } else { applyPaste() }
    }

    private func applyPaste() {
        guard let pasted else { return }
        draft = RecipeDraft(pasting: pasted)
        self.pasted = nil
        error = nil
    }

    private func save() {
        guard let recipe = draft?.recipe(catalog: model.catalog) else { return }
        do {
            try model.savePersonalRecipe(recipe, prefer: preferSavedRecipe, hasPlus: plus.hasPlus)
            InkFeedback.saved()
            try saved(recipe)
            dismiss()
        } catch is AppModel.PersonalRecipeLimit {
            showingPlus = true
        } catch {
            self.error = L10n.tr("这次没能保存，请重试。刚才填写的内容还在。")
        }
    }

    private func delete() {
        if let original { model.deletePersonalRecipe(original) }
        deleted()
        dismiss()
    }
}

struct RecipeIngredientPicker: View {
    private struct Creation: Identifiable {
        let id = UUID()
        let name: String
    }

    let choose: (Ingredient) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query: String
    @State private var creation: Creation?
    @State private var letter: Feedback.Letter?
    @AppStorage(LocalUserData.recentRecipeIngredientsKey, store: L10n.defaults) private var recentIngredients = "[]"

    /// - Parameter initialQuery: what to search for first, such as a bottle's name as read.
    init(initialQuery: String = "", choose: @escaping (Ingredient) -> Void) {
        self.choose = choose
        _query = State(initialValue: initialQuery)
    }
    var body: some View {
        NavigationStack {
            RecipeIngredientPickerScreen(
                model: RecipeIngredientDiscovery(catalog: model.catalog, owned: model.pantry.owned, recentJSON: recentIngredients),
                query: $query,
                choose: pick,
                create: beginCreating,
                reportMissing: { letter = Feedback.missing($0) }
            )
            .sheetCloseButton { dismiss() }
            .inkToolbar { ToolbarItem(placement: .topBarTrailing) { Button(L10n.tr("新建材料"), action: beginCreating) } }
            .sheet(item: $creation) { request in
                NewRecipeIngredient(draft: CustomIngredientDraft(suggesting: request.name, catalog: model.catalog)) { pick($0); creation = nil }
            }
            .feedback($letter)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
    }

    private func pick(_ ingredient: Ingredient) {
        recentIngredients = RecipeIngredientDiscovery.recording(ingredient.id, in: recentIngredients)
        choose(ingredient)
    }

    private func beginCreating() {
        // Snapshot when tapped: presenting a sheet must not depend on a search field's dismissal lifecycle.
        creation = Creation(name: query.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// "新建材料": the cabinet's page for an ingredient the catalog lacks. Saving picks the new ingredient; for a name the
/// catalog already has, the page offers that one instead (就用「…」).
struct NewRecipeIngredient: View {
    let choose: (Ingredient) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CustomIngredientDraft

    init(draft: CustomIngredientDraft, choose: @escaping (Ingredient) -> Void) {
        _draft = State(initialValue: draft)
        self.choose = choose
    }

    var body: some View {
        NavigationStack {
            CustomIngredientScreen(
                model: .init(catalog: model.catalog),
                draft: $draft,
                actions: .init(
                    save: {
                        guard draft.isValid else { return }
                        pick(model.addCustomIngredient(name: draft.trimmedName, kind: draft.kind, parent: draft.parent, abv: draft.alcoholByVolume))
                    },
                    cancel: { dismiss() },
                    useExisting: pick
                )
            )
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        .presentationBackground { PaperBackground() }
    }

    private func pick(_ id: IngredientID) {
        if let ingredient = model.catalog[id] { choose(ingredient) }
    }
}

extension CoastSession {
    /// A partial cup can be transcribed even before its first pour.
    func recipeDraft(in catalog: Catalog) -> RecipeDraft {
        var page = RecipeDraft()
        if let cup = personalRecipe(id: page.id, name: L10n.tr("我的版本"), in: catalog) {
            page = RecipeDraft(cup, editing: true, catalog: catalog)
            page.name = ""
        } else {
            page.glass = cup.glass
            page.ice = cup.ice
            page.garnish = cup.garnishes
            if let mint = cup.mint {
                page.items.append(EditableMeasure(RecipeItem("mint", Amount(Double(mint.leaves), .leaf))))
            }
            if let sugar = cup.sugar { page.items.append(EditableMeasure(RecipeItem("sugar", sugar.amount))) }
        }
        return page
    }
}
