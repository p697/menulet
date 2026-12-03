import Catalog
import Engine
import Foundation
import Ink
import Screens
import SwiftUI

/// Exercises the real snapshot comparison, including a pre-baseline log and a best-rated attempt that is not newest.
enum TweaksSheets {
    @MainActor static var all: [GallerySheet] {
        GallerySheet.bilingual("recipe-tweaks") { Phone(height: 2800) { TweaksRecipePreview() } }
        + GallerySheet.bilingual("tweaks-history") { TweaksHistoryPreview() }
        + GallerySheet.bilingual("tweaks-old-log") {
            Phone(height: 1200) {
                let entry = TweaksSample.entries.last!
                LogEntryScreen(model: .init(entry: entry, recipe: entry.snapshot?.recipe, catalog: Sample.catalog),
                               actions: .init(share: {}, edit: {}, delete: {}, openRecipe: {}))
            }
        }
        + [GallerySheet("tweaks-history-ar-large", language: "ar") {
            TweaksHistoryPreview().dynamicTypeSize(.accessibility3)
        }]
    }
}

private enum TweaksSample {
    static var recipe: Recipe { Sample.catalog.recipe("negroni")! }

    static var entries: [LogEntry] {
        let base = recipe
        let baseline = RecipeBaseline(recipe: base, brands: ["gin": "Beefeater London Dry Gin"],
                                      ingredients: base.items.compactMap { Sample.catalog[$0.ingredient] })
        return (0..<4).map { index in
            var actual = base
            var brands = baseline.brands
            switch index {
            case 0:
                actual.items = actual.items.map { item in
                    let amount = item.ingredient == "gin" ? Amount(35, .ml)
                        : item.ingredient == "sweet_vermouth" ? Amount(25, .ml) : item.amount
                    return RecipeItem(item.ingredient, amount, optional: item.optional, note: item.note)
                }
            case 1:
                actual.id = "personal_gallery_negroni"
                actual.sourceRecipeID = base.id
                actual.useVersionLabel(.goTo)
                brands["gin"] = "The Botanist Islay Dry Gin"
            case 2:
                actual.method = .shake
                actual.ice = .crushed
            default:
                actual.items = actual.items.map { item in
                    RecipeItem(item.ingredient, item.ingredient == "campari" ? Amount(20, .ml) : item.amount,
                               optional: item.optional, note: item.note)
                }
            }
            let snapshot = RecipeSnapshot(recipe: actual, servings: index == 0 ? 2 : 1, brands: brands,
                                          ingredients: actual.items.compactMap { Sample.catalog[$0.ingredient] },
                                          baseline: index == 3 ? nil : baseline)
            return LogEntry(id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index + 501))!,
                            recipeID: actual.id, title: actual.name, date: Sample.date.addingTimeInterval(Double(-index) * 86400),
                            rating: [4, 5, 3, 4][index], snapshot: snapshot)
        }
    }

    static var history: [RecipeTweak] {
        RecipeTweak.history(for: recipe, entries: entries, catalog: Sample.catalog)
    }
}

private struct TweaksRecipePreview: View {
    var body: some View {
        let recipe = TweaksSample.recipe
        let match = Matcher(catalog: Sample.catalog).match(recipe, pantry: Sample.pantry)
        RecipeDetailScreen(
            model: .init(recipe: recipe, strength: StrengthEstimator(catalog: Sample.catalog).estimate(recipe),
                         lines: match.lines, catalog: Sample.catalog, isFavorite: false, onShoppingList: [],
                         tweaks: TweaksSample.history),
            actions: .init(followAlong: { _ in }, log: {}, addToShoppingList: { _ in })
        )
    }
}

/// Intrinsic height keeps every comparison visible at the same phone width, including Accessibility Dynamic Type.
private struct TweaksHistoryPreview: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let history = TweaksSample.history
        VStack(alignment: .leading, spacing: 26) {
            RecipeTweaks(entries: history, catalog: Sample.catalog, replay: { _ in })
            if let oldest = history.last {
                HandRule(seed: 501)
                Text(L10n.tr("当时的配方 · {0} · {1} 杯", oldest.snapshot.recipe.versionName, oldest.snapshot.servings))
                    .font(InkFont.item(18)).foregroundStyle(theme.ink)
                RecipeChanges(tweak: oldest, catalog: Sample.catalog)
            }
        }
        .padding(24)
        .frame(width: 402, alignment: .leading)
        .background(PaperBackground())
    }
}
