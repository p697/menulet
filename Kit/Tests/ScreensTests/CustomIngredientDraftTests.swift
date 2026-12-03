import Catalog
import Testing
@testable import Screens

struct CustomIngredientDraftTests {
    /// The app's catalog: everything built in, plus an ingredient the user added earlier.
    private func catalog(adding name: String) -> Catalog {
        let custom = Ingredient(id: "custom_aaaa1111", name: name, nameEn: "", kind: .herb, vessel: .leaf, color: "#5E9B4C")
        return Catalog(ingredients: Array(Catalog.shared.ingredients.values) + [custom], products: [], recipes: [])
    }

    /// A name that starts with an earlier custom ingredient's still counts as the built-in one it points to: the store
    /// would drop a custom parent, and its kind and drawing with it.
    @Test(arguments: [
        ("zh-Hans", "斑斓叶", "斑斓叶糖浆", "simple_syrup"),
        ("en", "Homemade Grenadine", "Homemade Grenadine No.2", "grenadine"),
    ])
    func guessesOnlyBuiltInParents(language: String, existing: String, typed: String, parent: String) {
        L10n.$override.withValue(language) {
            #expect(CustomIngredientDraft.likelyParent(of: typed, in: catalog(adding: existing))?.id == IngredientID(parent))
        }
    }

    /// "相当于" offers built-in ingredients only, so a search that finds just the user's own says why, by its name,
    /// instead of claiming the library lacks it.
    @MainActor @Test func searchingForOnesOwnIngredientSaysItCantBeChosen() {
        L10n.$override.withValue("zh-Hans") {
            let catalog = catalog(adding: "斑斓叶")
            let own = CustomIngredientScreen.parentMatches(for: "斑斓", in: catalog)
            #expect(own.items.isEmpty && own.miss == "「斑斓叶」是你自己添的，这里只能选材料库自带的。")
            #expect(CustomIngredientScreen.parentMatches(for: "斑兰叶", in: catalog).miss == "材料库里没有「斑兰叶」，换个叫法，或者选「都不是」。")
            #expect(CustomIngredientScreen.parentMatches(for: "金酒", in: catalog).miss == nil)
        }
    }

    /// Circling 金酒 and then 香草 would store a herb that counts as gin.
    @Test func anotherKindLetsGoOfTheParent() {
        var draft = CustomIngredientDraft(name: "斑斓叶", kind: .spirit, parent: "gin")
        draft.choose(kind: .spirit)
        #expect(draft.parent == "gin")
        draft.choose(kind: .herb)
        #expect(draft.parent == nil && draft.kind == .herb)
    }

    /// Ingredients saved while the two could disagree read back as the parent's kind.
    @Test func kindFollowsTheParent() {
        let stored = CustomIngredientDraft(name: "斑斓叶", kind: .herb, parent: "gin")
        #expect(stored.makeIngredient(id: "custom_aaaa1111", catalog: .shared).kind == .spirit)
    }
}
