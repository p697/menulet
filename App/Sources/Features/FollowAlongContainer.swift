import Catalog
import Engine
import Ink
import Screens
import SwiftUI
import UIKit

/// 跟着调 opens straight on its prep list, matched against what is really at home: missing lines in red with their
/// cart buttons. "这次换一下" changes this one drink in `MeasureContainer`.
struct FollowAlongContainer: View {
    let target: Router.FollowTarget
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    /// The drink as the guide opened it: from a recipe page with its servings, or a past drink as it was made.
    @State private var opened: RecipeSnapshot?
    /// What is being made: `opened` until "这次换一下" changes it.
    @State private var snapshot: RecipeSnapshot?
    @State private var adjusting = false

    var body: some View {
        Group {
            if let opened, let snapshot {
                let catalog = snapshot.catalog(merging: model.catalog)
                FollowAlongScreen(
                    model: .init(recipe: snapshot.recipe, strength: StrengthEstimator(catalog: catalog).estimate(snapshot.recipe),
                                 servings: snapshot.servings,
                                 lines: Matcher(catalog: catalog).match(snapshot.recipe, pantry: pantry(opened: opened, making: snapshot)).lines,
                                 catalog: catalog, onShoppingList: model.onShoppingList, openedRecipe: opened.recipe),
                    actions: .init(
                        close: { dismiss() },
                        finish: { tasted in
                            router.finishFollowing(recipeID: snapshot.recipe.id, snapshot: snapshot.tasted(tasted, catalog: catalog),
                                                   beforeTasting: tasted.isEmpty ? nil : snapshot)
                        },
                        addToShoppingList: { model.addToShoppingList($0.id, reason: ShoppingReason.forRecipe(snapshot.recipe).stored) },
                        adjust: { adjusting = true }
                    ),
                    page: target.initialStep.map { .step($0) } ?? .prep
                )
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
                .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
                .sheet(isPresented: $adjusting) {
                    MeasureContainer(snapshot: snapshot, purpose: .follow, pantry: pantry(opened: opened, making: snapshot)) {
                        self.snapshot = $0
                        adjusting = false
                    }
                }
            } else if target.snapshot == nil, model.catalog.recipe(target.recipeID) == nil {
                ContentUnavailableView(L10n.tr("找不到这杯酒"), systemImage: "wineglass")
                    .overlay(alignment: .topLeading) { PaperCloseButton { dismiss() }.padding(16) }
            } else {
                PaperBackground().ignoresSafeArea()
            }
        }
        // Read once: the cabinet's brands are looked up bottle by bottle.
        .onAppear {
            guard opened == nil else { return }
            opened = target.snapshot ?? model.catalog.recipe(target.recipeID).map { model.snapshot(of: $0, servings: target.servings) }
            snapshot = opened
        }
    }

    /// The cabinet, plus whatever the user swapped in: they chose it, so they have it.
    private func pantry(opened: RecipeSnapshot, making snapshot: RecipeSnapshot) -> Pantry {
        let swapped = Set(snapshot.recipe.items.map(\.ingredient)).subtracting(opened.recipe.items.map(\.ingredient))
        return Pantry(owned: model.pantry.owned.union(swapped))
    }
}

/// "这次换一下" and "核对用量": `MeasureSheet` with the cabinet's brands, the ingredient picker for "换一样", and saving
/// the user's version when they ticked it.
struct MeasureContainer: View {
    let purpose: MeasureSheet.Purpose
    let pantry: Pantry
    let done: (RecipeSnapshot) -> Void
    @Environment(AppModel.self) private var model
    @Environment(PlusStore.self) private var plus
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MeasureDraft
    @State private var brands: [IngredientID: [String]] = [:]
    @State private var replacing: EditableMeasure.ID?
    @State private var error: String?
    @State private var showingPlus = false

    init(snapshot: RecipeSnapshot, purpose: MeasureSheet.Purpose, pantry: Pantry, done: @escaping (RecipeSnapshot) -> Void) {
        _draft = State(initialValue: MeasureDraft(snapshot))
        self.purpose = purpose
        self.pantry = pantry
        self.done = done
    }

    var body: some View {
        let catalog = draft.original.catalog(merging: model.catalog)
        NavigationStack {
            MeasureSheet(
                model: .init(purpose: purpose, catalog: catalog, pantry: pantry, brands: brands, error: error),
                draft: $draft,
                actions: .init(close: { dismiss() }, confirm: { confirm(catalog) }, replace: { replacing = $0 })
            )
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .localizedInterface()
        // Leave the save toggle above the sticky confirmation bar on an iPad.
        // The sheet's own scroll view still handles a keyboard or larger type.
        .presentationSizing(.page)
        .presentationBackground { PaperBackground() }
        .sheet(isPresented: $showingPlus, onDismiss: {
            if plus.hasPlus { confirm(draft.original.catalog(merging: model.catalog)) }
        }) { PlusPaywallSheet(reason: .recipes) }
        .sheet(isPresented: Binding(get: { replacing != nil }, set: { if !$0 { replacing = nil } })) {
            RecipeIngredientPicker { ingredient in
                if let replacing { draft.replace(replacing, with: ingredient.id) }
                replacing = nil
            }
        }
        // Looked up bottle by bottle, so only when the lines change.
        .onChange(of: draft.items.map(\.ingredient), initial: true) { _, ingredients in
            brands = Dictionary(Set(ingredients).map { ($0, model.bottles(for: $0).map(\.brand).filter { !$0.isEmpty }) },
                                uniquingKeysWith: { first, _ in first })
        }
    }

    private func confirm(_ catalog: Catalog) {
        guard let made = draft.snapshot(catalog: catalog) else { return }
        if let version = draft.version(catalog: catalog) {
            do { try model.savePersonalRecipe(version, hasPlus: plus.hasPlus) }
            catch is AppModel.PersonalRecipeLimit { showingPlus = true; return }
            catch {
                self.error = L10n.tr("常用版本没能保存，请重试。")
                return
            }
        }
        done(made)
    }
}
