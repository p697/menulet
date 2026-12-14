import Catalog
import Engine
import Foundation
import Testing
@testable import Screens

@MainActor struct StrengthPresentationTests {
    private let catalog = Catalog(ingredients: [
        Ingredient(id: "gin", name: "Gin", nameEn: "Gin", kind: .spirit, abv: 0.4, vessel: .tallBottle, color: "#F7F5E9"),
        Ingredient(id: "custom_inherited", name: "Dry", nameEn: "", kind: .spirit, parent: "gin", vessel: .tallBottle, color: "#F7F5E9"),
        Ingredient(id: "custom_secret", name: "House", nameEn: "", kind: .spirit, vessel: .roundBottle, color: "#C09B53"),
        Ingredient(id: "custom_trace", name: "Dash", nameEn: "", kind: .liqueur, abv: 0.008, vessel: .squatBottle, color: "#F2DD96"),
        Ingredient(id: "soda", name: "Soda", nameEn: "Soda", kind: .soda, vessel: .can, color: "#F4F7FF")
    ], products: [], recipes: [])

    private func drink(_ ingredient: IngredientID, markedFree: Bool = false) -> DrinkSummary {
        let items = [RecipeItem(ingredient, Amount(30, .ml)), RecipeItem("water", Amount(90, .ml))]
        let recipe = Recipe(id: "personal_pour", name: "My pour", nameEn: "", tagline: "", base: nil, items: items,
                            method: .build, glass: .highball, ice: .none, garnish: [], steps: ["Pour"],
                            flavors: [.refreshing], occasions: [.party], look: DrinkLook(colors: ["#F7F5E9"]),
                            source: .original, nonAlcoholic: markedFree)
        return DrinkSummary(recipe: recipe, strength: StrengthEstimator(catalog: catalog).estimate(recipe),
                            missing: [], usesSubstitute: false)
    }

    private func printed(_ drink: DrinkSummary) -> String {
        let item = DrinkMenu.Drink(snapshot: RecipeSnapshot(recipe: drink.recipe))
        return MenuEntry(item, in: DrinkMenu(title: "Home"), catalog: catalog).strength
    }

    @Test func anUnmarkedSpiritCanBeFoundButNeverRecommendedByStrength() throws {
        let unknown = drink("custom_secret")
        let line = try #require(catalog["custom_secret"])
        let pending = L10n.tr("酒精度待确认")
        #expect(line.strengthText(in: catalog) == pending)
        #expect(printed(unknown) == pending)
        #expect(unknown.menuDescription().contains(pending))
        #expect(!unknown.menuDescription(status: "Ready").contains("0%"))
        #expect(unknown.strength.compactLabel == "—")
        #expect(!MenuCollection.gentle.contains(unknown, in: catalog))
        let index = SearchBrowseIndex(drinks: [unknown], catalog: catalog)
        for band in SearchStrength.allCases {
            #expect(index.groups[.strength(band)] == nil)
            #expect(!SearchFilter.strength(band).includes(unknown, catalog: catalog))
        }
        #expect(index.groups[.mood(.gentle)] == nil)
        #expect(index.groups[.mood(.refreshing)] == [unknown])
        let reminder = unknown.strength.followReminder(servings: 1)
        #expect(reminder.contains(pending))
        #expect(reminder.contains(CoastOrder.tr("慢慢喝，喝完就别开车了。")))
    }

    @Test func staleAlcoholFreeFlagsCannotOverrideMeasurements() {
        for id: IngredientID in ["custom_secret", "custom_trace", "gin"] {
            let stale = drink(id, markedFree: true)
            #expect(!stale.strength.confirmsAlcoholFree(stale.recipe))
            #expect(!MenuCollection.alcoholFree.contains(stale, in: catalog))
        }
        let soda = drink("soda", markedFree: true)
        #expect(MenuCollection.alcoholFree.contains(soda, in: catalog))
        #expect(soda.strength.followReminder(servings: 1) == L10n.tr("慢慢享用。"))
    }

    @Test func aTraceDoesNotRoundToZeroOnTheMenuOrInTheReminder() throws {
        let trace = drink("custom_trace")
        let ingredient = try #require(catalog["custom_trace"])
        #expect(ingredient.strengthText(in: catalog) == "<1%")
        #expect(printed(trace) == "<1%")
        #expect(trace.menuDescription().contains("<1%"))
        #expect(SearchStrength.of(trace.strength) == .gentle)
        #expect(trace.strength.alcoholGrams > 0 && trace.strength.alcoholGrams < 0.5)
        let reminder = trace.strength.followReminder(servings: 2)
        #expect(reminder.contains("<1%"))
        #expect(reminder.contains(CoastOrder.tr("慢慢喝，喝完就别开车了。")))
    }

    @Test func inheritedStrengthPreservesExistingMenuAndServingLabels() throws {
        let known = drink("custom_inherited")
        let ingredient = try #require(catalog["custom_inherited"])
        #expect(ingredient.strengthText(in: catalog) == "40%")
        #expect(printed(known) == L10n.tr("约 {0}%", 10))
        #expect(known.menuDescription() == L10n.tr("{0}，约 {1}% 酒精度，{2}", known.recipe.name, 10, ""))
        #expect(known.strength.followReminder(servings: 2) == L10n.tr("每杯约含 {0} 克酒精。慢慢喝，喝完就别开车了。", 9))
    }

    @Test func changingAZeroProofMeasureRechecksTheGlassAndSavedVersion() throws {
        let soda = drink("soda", markedFree: true)
        var draft = MeasureDraft(RecipeSnapshot(recipe: soda.recipe))
        draft.savesVersion = true
        let line = try #require(draft.items.first?.id)
        #expect(draft.strength(in: catalog)?.abv == 0)
        for id: IngredientID in ["gin", "custom_secret", "custom_trace"] {
            draft.replace(line, with: id)
            let preview = try #require(draft.strength(in: catalog))
            let adjusted = try #require(draft.snapshot(catalog: catalog))
            #expect(!adjusted.recipe.isNonAlcoholic)
            #expect(draft.version(catalog: catalog)?.isNonAlcoholic == false)
            #expect(preview == StrengthEstimator(catalog: catalog).estimate(adjusted.recipe))
            #expect(preview.isKnown == (id != "custom_secret"))
            #expect(preview.isTrace == (id == "custom_trace"))
        }
        draft.items[0].amount = ""
        #expect(draft.strength(in: catalog) == nil)
    }
}
