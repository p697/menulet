import Catalog
import Engine
import Foundation
import Testing
@testable import Screens

struct MeasureDraftTests {
    let catalog = Catalog.shared

    @Test(arguments: ["daiquiri", "negroni", "mojito", "old_fashioned", "manhattan", "dry_martini"])
    func classicSnapshotsSurviveOunceEditingAndReplay(recipeID: String) throws {
        let recipe = try #require(catalog.recipe(recipeID))
        let snapshot = RecipeSnapshot(recipe: recipe, servings: 3, brands: [recipe.items[0].ingredient.rawValue: "My bottle"],
                                      ingredients: recipe.items.compactMap { catalog[$0.ingredient] }, baseline: .init(recipe: recipe))
        let made = VolumeUnit.$override.withValue(.ounces) { MeasureDraft(snapshot).snapshot(catalog: catalog) }
        #expect(made == snapshot)
        let encoded = try JSONEncoder().encode(try #require(made))
        #expect(try JSONDecoder().decode(RecipeSnapshot.self, from: encoded) == snapshot)
    }

    private func draft(_ id: String, servings: Int = 1, brands: [String: String] = [:]) -> MeasureDraft {
        VolumeUnit.$override.withValue(.millilitres) {
            MeasureDraft(RecipeSnapshot(recipe: catalog.recipe(id)!, servings: servings, brands: brands))
        }
    }

    @Test func leftAsItWasItIsTheSameDrink() {
        let draft = draft("negroni", servings: 2, brands: ["gin": "Test Gin"])
        #expect(draft.snapshot(catalog: catalog) == draft.original)
        #expect(draft.version(catalog: catalog) == nil)
    }

    @Test func amountsBrandsAndGlassesAreThisTimeOnly() throws {
        var draft = draft("negroni")
        draft.items[0].amount = "25"
        draft.items[1].brand = "  Campari  "
        draft.servings = 3
        let made = try #require(draft.snapshot(catalog: catalog))
        #expect(made.recipe.items[0].amount == Amount(25, .ml))
        #expect(made.brands == ["campari": "Campari"])
        #expect(made.servings == 3)
        #expect(made.recipe.id == "negroni")
        #expect(made.recipe.versionName.hasSuffix(L10n.tr(" · 本次调整")))
    }

    @Test func somethingElseInItsPlace() throws {
        var draft = draft("negroni", brands: ["gin": "Test Gin"])
        draft.replace(draft.items[0].id, with: "vodka")
        let made = try #require(draft.snapshot(catalog: catalog))
        #expect(made.recipe.items.map(\.ingredient) == ["vodka", "campari", "sweet_vermouth"])
        #expect(made.brands.isEmpty)
        #expect(made.ingredients.contains { $0.id == "vodka" })
    }

    @Test func choosingTheSameIngredientKeepsItsBrandAndNote() throws {
        var draft = draft("negroni", brands: ["gin": "Test Gin"])
        draft.items[0].note = "Keep this exact bottle"
        draft.replace(draft.items[0].id, with: "gin")
        #expect(draft.items[0].brand == "Test Gin")
        #expect(draft.items[0].note == "Keep this exact bottle")
        #expect(draft.snapshot(catalog: catalog)?.brands["gin"] == "Test Gin")
    }

    @Test func anOptionalLineLeftOut() throws {
        let recipe = try #require(catalog.recipes.first { $0.items.contains(where: \.optional) && $0.items.count > 1 })
        var draft = MeasureDraft(RecipeSnapshot(recipe: recipe))
        let optional = try #require(draft.items.first { $0.optional })
        draft.skipped.insert(optional.id)
        let made = try #require(draft.snapshot(catalog: catalog))
        #expect(made.recipe.items.count == recipe.items.count - 1)
        #expect(!made.recipe.items.contains { $0.optional && $0.ingredient == optional.ingredient })
    }

    @Test func notANumberIsNotADrink() {
        var draft = draft("negroni")
        draft.items[2].amount = "abc"
        #expect(!draft.isValid)
        #expect(draft.snapshot(catalog: catalog) == nil)
    }

    @Test func keptAsTheUsersOwnVersion() throws {
        var draft = draft("negroni")
        draft.items[0].amount = "40"
        draft.savesVersion = true
        let kept = L10n.$override.withValue("en") { draft.version(catalog: catalog) }
        let version = try #require(kept)
        #expect(version.isPersonal)
        #expect(version.cocktailID == "negroni")
        #expect(version.items[0].amount == Amount(40, .ml))
        // In the words it was read in, not the catalog's source.
        #expect(version.name == "Negroni")
        #expect(version.source == .original)
    }
}
