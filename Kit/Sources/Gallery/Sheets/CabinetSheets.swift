import Catalog
import Engine
import Ink
import Screens
import SwiftUI

enum CabinetSheets {
    @MainActor static var all: [GallerySheet] {
        [
            GallerySheet("ingredient-detail") { Phone(height: 1000) { IngredientDetailPreview(id: "gin") } },
            GallerySheet("ingredient-detail-low") { Phone { IngredientDetailPreview(id: "campari") } },
            GallerySheet("ingredient-detail-missing") { Phone { IngredientDetailPreview(id: "sweet_vermouth") } },
            // The sample owns plain gin, which covers London dry gin.
            GallerySheet("ingredient-detail-covered") { Phone(height: 1000) { IngredientDetailPreview(id: "london_dry_gin") } },
        ]
    }
}

/// Cabinet sample data derived from `Sample.pantry`.
enum CabinetSample {
    static let runningLow: Set<IngredientID> = ["campari", "lime_juice"]
    static let brands: [IngredientID: String] = ["gin": "孟买蓝宝石", "vodka": "绝对伏特加"]

    static func entries(_ owned: Set<IngredientID> = Sample.pantry.owned) -> [CabinetEntry] {
        owned.sorted().compactMap { id in
            Sample.catalog[id].map { CabinetEntry(ingredient: $0, brand: brands[id], isRunningLow: runningLow.contains(id), addedAt: Sample.date) }
        }
    }

    /// Every drink that calls for `id` (at any level of specificity), summarised for the sample pantry.
    static func usedIn(_ id: IngredientID) -> [DrinkSummary] {
        let catalog = Sample.catalog
        return Sample.menu.all.filter { drink in
            drink.recipe.items.contains { catalog.lineage(of: $0.ingredient).contains(id) || catalog.lineage(of: id).contains($0.ingredient) }
        }
    }
}

struct IngredientDetailPreview: View {
    let id: IngredientID

    var body: some View {
        let entry = CabinetSample.entries().first { $0.id == id }
        let cover = entry == nil ? Matcher(catalog: Sample.catalog).index(for: Sample.pantry).covering(id).flatMap { Sample.catalog[$0] } : nil
        IngredientDetailScreen(
            model: .init(entry: entry, coveredBy: cover, ingredient: Sample.catalog[id]!,
                         usedIn: CabinetSample.usedIn(id), catalog: Sample.catalog),
            actions: .init(remove: {}, add: {}, openRecipe: { _ in })
        )
    }
}
