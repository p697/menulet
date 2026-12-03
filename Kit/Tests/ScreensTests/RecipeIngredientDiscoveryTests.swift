import Catalog
import Foundation
import Testing
@testable import Screens

struct RecipeIngredientDiscoveryTests {
    let catalog = Catalog.shared

    @Test func categoriesCoverEveryIngredientExactlyOnce() {
        let model = RecipeIngredientDiscovery(catalog: catalog, owned: [], recentJSON: "[]")
        let all = model.categories.flatMap { model.ingredients(in: $0) }
        #expect(all.count == catalog.ingredients.count)
        #expect(Set(all.map(\.id)) == Set(catalog.ingredients.keys))
        #expect(model.categories.first == .spirit)
    }

    @Test func cabinetUsesExactOwnershipWithoutInventingSubstitutesOrStaples() {
        let model = RecipeIngredientDiscovery(catalog: catalog, owned: ["london_dry_gin", "lemon", "missing_id"], recentJSON: "[]")
        #expect(Set(model.cabinet.map(\.id)) == ["london_dry_gin", "lemon"])
        #expect(!model.cabinet.contains { $0.id == "gin" || $0.id == "lemon_juice" || $0.id == "water" })
    }

    @Test func recentSelectionIsUniqueMostRecentFirstAndBounded() {
        var json = "[]"
        for id in catalog.ingredients.keys.sorted().prefix(20) { json = RecipeIngredientDiscovery.recording(id, in: json) }
        json = RecipeIngredientDiscovery.recording("gin", in: json)
        json = RecipeIngredientDiscovery.recording("lime_juice", in: json)
        json = RecipeIngredientDiscovery.recording("gin", in: json)
        let model = RecipeIngredientDiscovery(catalog: catalog, owned: [], recentJSON: json)
        #expect(model.recent.count == 12)
        #expect(model.recent.prefix(2).map(\.id) == ["gin", "lime_juice"])
        #expect(Set(model.recent.map(\.id)).count == 12)
        #expect(Set(model.recent.map(\.id)).isDisjoint(with: Set(model.common.map(\.id))))
    }

    @Test func staleAndMalformedHistoryDoNotHideTheLibrary() {
        let model = RecipeIngredientDiscovery(catalog: catalog, owned: [], recentJSON: #"["missing_id", "gin", "gin"]"#)
        #expect(model.recent.map(\.id) == ["gin"])
        let repaired = RecipeIngredientDiscovery.recording("gin", in: "invalid json")
        #expect(RecipeIngredientDiscovery(catalog: catalog, owned: [], recentJSON: repaired).recent.map(\.id) == ["gin"])
        #expect(!RecipeIngredientDiscovery(catalog: catalog, owned: [], recentJSON: "invalid json").common.isEmpty)
    }

    @Test func commonPicksComeFromRecipesAndExcludeImplicitStaples() {
        let model = RecipeIngredientDiscovery(catalog: catalog, owned: [], recentJSON: "[]")
        #expect(model.common.count == 12)
        #expect(model.common.contains { $0.id == "lime_juice" })
        #expect(!model.common.contains { $0.id == "ice" || $0.id == "water" })
        let used = Set(catalog.drinks.filter { !$0.isPersonal }.flatMap { $0.items.map(\.ingredient) })
        #expect(Set(model.common.map(\.id)).isSubset(of: used))
    }

    @Test func globalSearchPreservesNamesAliasesAndBrandsWithoutDuplicates() {
        let model = RecipeIngredientDiscovery(catalog: catalog, owned: [], recentJSON: "[]")
        #expect(model.search("gin").first?.id == "gin")
        #expect(model.search("青柠汁").first?.id == "lime_juice")
        let product = catalog.products.first { !L10n.searchKey($0.brandEn).isEmpty }!
        let found = model.search(product.brandEn)
        #expect(found.contains { $0.id == product.ingredient })
        #expect(Set(found.map(\.id)).count == found.count)
        #expect(model.search(" \n ").isEmpty)
    }

    @Test func customIngredientsRemainReachableByCategoryHistoryAndSearch() {
        let own = Ingredient(id: "custom_pandan", name: "斑斓叶", nameEn: "Pandan", kind: .herb, vessel: .leaf, color: "#448844")
        let expanded = Catalog(ingredients: Array(catalog.ingredients.values) + [own], products: catalog.products, recipes: catalog.recipes)
        let model = RecipeIngredientDiscovery(catalog: expanded, owned: [own.id], recentJSON: RecipeIngredientDiscovery.recording(own.id, in: "[]"))
        #expect(model.search("斑斓叶").first?.id == own.id)
        #expect(model.ingredients(in: .herb).contains { $0.id == own.id })
        #expect(model.recent.first?.id == own.id)
        #expect(model.cabinet.map(\.id) == [own.id])
    }
}
