import Catalog
import Engine
import Ink
import Screens
import SwiftUI

struct IngredientRoute: Identifiable, Hashable {
    let id: IngredientID
}

/// One ingredient's own page, opened from a recipe that calls for it.
struct IngredientDetailContainer: View {
    let ingredientID: IngredientID
    let openRecipe: (Recipe) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let ingredient = model.catalog[ingredientID] {
            NavigationStack {
                IngredientDetailScreen(
                    model: .init(entry: model.cabinet.first { $0.id == ingredientID }, coveredBy: model.coveringIngredient(for: ingredientID),
                                 ingredient: ingredient, usedIn: usedIn(ingredient), catalog: model.catalog),
                    actions: .init(
                        remove: {
                            model.remove([ingredientID])
                            dismiss()
                        },
                        add: {
                            model.add([ingredientID])
                            InkFeedback.saved()
                        },
                        openRecipe: openRecipe
                    )
                )
                .sheetCloseButton { dismiss() }
                .toolbarBackground(.hidden, for: .navigationBar)
            }.localizedInterface()
            .presentationBackground { PaperBackground() }
        }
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
