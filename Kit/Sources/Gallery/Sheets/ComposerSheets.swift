import Catalog
import Engine
import Ink
import Screens
import SwiftUI

/// 写一款配方: a blank page, one being written, a version of a classic, every row of the dress-up tray, and contact
/// sheets of the drawings the tray offers. "composer-looks" sets catalogue drinks' hand-picked colours beside what
/// their ingredients suggest, to keep the suggestion honest.
enum ComposerSheets {
    @MainActor static var all: [GallerySheet] {
        [
            GallerySheet("composer-new") { Phone(height: 1250) { ComposerPreview(draft: RecipeDraft()) } },
            GallerySheet("composer-filled") { Phone(height: 1450) { ComposerPreview(draft: ComposerSamples.evening) } },
            GallerySheet("composer-version") {
                Phone(height: 1500) { ComposerPreview(draft: RecipeDraft(Sample.catalog.recipe("negroni")!, editing: false, catalog: Sample.catalog)) }
            },
            GallerySheet("composer-version-oz", volume: .ounces) {
                Phone(height: 1500) { ComposerPreview(draft: RecipeDraft(Sample.catalog.recipe("whiskey_sour")!, editing: false, catalog: Sample.catalog)) }
            },
            GallerySheet("composer-looks") { ComposerLooks() },
            // "新建材料" in the ingredient picker opens the cabinet's page (custom-* in OnboardingSheets), linked and
            // unlinked. The names are written in the render's script (`-AppleLanguages "(en)"` after the sheet names),
            // since a name guesses its link from the catalog's names in that language.
            GallerySheet("composer-new-ingredient") {
                Phone { CustomIngredientPreview(name: written("烟熏枫糖浆", "煙燻楓糖漿", "Smoked maple syrup")) }
            },
            GallerySheet("composer-new-ingredient-unlinked") {
                Phone { CustomIngredientPreview(name: written("斑斓叶", "斑斕葉", "Pandan leaves"), kind: .herb) }
            },
            // Pandan leaves added earlier, then searched for under "相当于": only built-in ingredients can be chosen.
            GallerySheet("composer-new-ingredient-own-parent") {
                let own = Ingredient(id: "custom_gallery1", name: written("斑斓叶", "斑斕葉", "Pandan leaves"), nameEn: "",
                                     kind: .herb, vessel: .leaf, color: "#5E9B4C")
                let catalog = Catalog(ingredients: Array(Sample.catalog.ingredients.values) + [own],
                                      products: Sample.catalog.products, recipes: Sample.catalog.recipes)
                return Phone {
                    CustomIngredientPreview(name: written("斑斓叶糖浆", "斑斕葉糖漿", "Pandan syrup"), catalog: catalog,
                                            parentQuery: written("斑斓", "斑斕", "Pandan"))
                }
            },
        ]
    }
}

/// A name the user typed, in the render's script: simplified, traditional, or English for every other language.
private func written(_ simplified: String, _ traditional: String, _ english: String) -> String {
    switch L10n.language {
    case "zh-Hans": simplified
    case "zh-Hant": traditional
    default: english
    }
}

enum ComposerSamples {
    static var evening: RecipeDraft {
        var draft = RecipeDraft()
        // A fixed id keeps the drawing's pen and wash the same from one render to the next.
        draft.id = "personal_gallery_evening"
        draft.name = "晚风"
        draft.items = [("gin", "45"), ("campari", "20"), ("sweet_vermouth", "15"), ("soda_water", "60")].map { id, amount in
            var item = EditableMeasure(ingredient: IngredientID(id))
            item.amount = amount
            return item
        }
        draft.items[3].unit = .topUp
        draft.method = .build
        draft.glass = .highball
        draft.ice = .cubes
        draft.garnish = [.orangeWheel, .rosemary]
        return draft
    }
}

private struct ComposerPreview: View {
    @State var draft: RecipeDraft

    var body: some View {
        RecipeRecord(model: .init(catalog: Sample.catalog), draft: $draft,
                       actions: .init(save: {}, cancel: {}, addIngredient: {}))
    }
}

/// Each row of the tray in turn, on the drink being written.
private struct ComposerLooks: View {
    private static let ids = ["negroni", "gin_tonic", "mojito", "margarita", "white_russian", "old_fashioned", "daiquiri", "whiskey_sour",
                              "tequila_sunrise", "espresso_martini", "pina_colada", "blue_lagoon", "cosmopolitan", "kir", "aperol_spritz", "b52"]

    var body: some View {
        let recipes = Self.ids.compactMap { Sample.catalog.recipe($0) }
        Rows(items: recipes, columns: 4, spacing: 18) { recipe in
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    DrinkIllustration(recipe).frame(height: 110)
                    if let look = DrinkLook.suggested(for: recipe.items, method: recipe.method, catalog: Sample.catalog) {
                        DrinkIllustration(DrinkSpec(glass: recipe.glass, look: look, ice: recipe.ice, garnish: recipe.garnish, seed: InkRandom.hash(recipe.id)))
                            .frame(height: 110)
                    }
                }
                Text(recipe.name).font(InkFont.caption(12))
            }
            .frame(width: 150)
        }
        .padding(24)
        .background(PaperBackground())
    }
}
