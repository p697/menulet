import Catalog
import Engine
import Ink
import Testing
@testable import Screens

struct RecipeDraftTests {
    private let catalog = Catalog.shared

    private func draft(_ items: [(String, String)], method: Method = .shake) -> RecipeDraft {
        var draft = RecipeDraft()
        draft.name = "晚风"
        draft.method = method
        draft.items = items.map { id, amount in
            // Millilitres whatever the machine's region: in ounces "45" would mean 45 oz.
            var item = EditableMeasure(ingredient: IngredientID(id), ounces: false)
            item.amount = amount
            return item
        }
        return draft
    }

    @Test func reworkingRamosPreservesItsRaisedFoam() throws {
        let catalog = Catalog.shared
        let ramos = try #require(catalog.recipe("ramos_gin_fizz"))
        var draft = RecipeDraft(ramos, editing: false, catalog: catalog)
        #expect(draft.displayLook(catalog: catalog).foamRise == ramos.look.foamRise)
        draft.look.colors = ["#E8DDBA"]
        #expect(draft.displayLook(catalog: catalog).foamRise == ramos.look.foamRise)
        #expect(draft.displayLook(catalog: catalog).straw)
        let saved = try #require(draft.recipe(catalog: catalog))
        #expect(RecipeDraft(saved, editing: true, catalog: catalog).displayLook(catalog: catalog).straw)
        draft.look.foam = false
        #expect(!draft.displayLook(catalog: catalog).foam)
    }

    @Test func aNameAndOneIngredientAreEnough() {
        var empty = RecipeDraft()
        #expect(!empty.isValid)
        empty.name = "  "
        empty.items = [EditableMeasure(ingredient: "gin")]
        #expect(!empty.isValid)
        #expect(draft([("gin", "45")]).isValid)
        #expect(!draft([("gin", "0")]).isValid)
        #expect(!draft([("gin", "abc")]).isValid)
        #expect(draft([("gin", "30,5")]).recipe(catalog: catalog)?.items.first?.amount.value == 30.5)
    }

    @Test func aFreshDraftCanBePastedOverInEveryLanguage() {
        for language in L10n.languages {
            let draft = L10n.$override.withValue(language.id) { RecipeDraft() }
            #expect(!draft.hasUserInput, "\(language.id)")
            // A locale change must not turn the automatically supplied version name into an edit.
            #expect(!L10n.$override.withValue("en") { draft.hasUserInput })
        }
    }

    @Test func pasteProtectsEachEditableFieldEvenWithoutANameOrIngredient() {
        let edits: [(String, (inout RecipeDraft) -> Void)] = [
            ("name", { $0.name = "晚风" }),
            ("English name", { $0.nameEn = "Evening Breeze" }),
            ("version", { $0.versionName = "Less sweet" }),
            ("cleared version", { $0.versionName = "" }),
            ("tagline", { $0.tagline = "For a warm evening" }),
            ("ingredient", { $0.items = [EditableMeasure(ingredient: "gin", ounces: false)] }),
            ("steps", { $0.steps = "Stir gently." }),
            ("method", { $0.method = .stir }),
            ("glass", { $0.glass = .coupe }),
            ("ice", { $0.ice = .none }),
            ("garnish", { $0.garnish = [.cherry] }),
            ("color", { $0.look.colors = ["#FF0000"] }),
            ("layers", { $0.look.layered = false }),
            ("opacity", { $0.look.opacity = 0.8 }),
            ("foam", { $0.look.foam = false }),
            ("bubbles", { $0.look.bubbles = true }),
            ("source URL", { $0.sourceURL = "https://example.com/recipe" }),
            ("unfinished URL", { $0.sourceURL = "example" }),
            ("source note", { $0.sourceNote = "From a friend" }),
        ]
        for (field, edit) in edits {
            var draft = RecipeDraft()
            edit(&draft)
            #expect(draft.hasUserInput, "\(field)")
        }
        var literal = RecipeDraft()
        let defaultName = literal.versionName
        literal.versionName = defaultName
        #expect(literal.hasUserInput) // Explicitly typed text stays literal, even when it matches the default.
    }

    @Test func clearingEditsRestoresAnEmptyDraftButUnresolvedPasteStillNeedsProtection() {
        var draft = RecipeDraft()
        draft.sourceNote = "From a friend"
        draft.glass = .coupe
        draft.look.foam = true
        draft.items = [EditableMeasure(ingredient: "gin", ounces: false)]
        draft.sourceNote = ""
        draft.glass = .rocks
        draft.look = LookChoice()
        draft.items = []
        #expect(!draft.hasUserInput)

        let reading = RecipeText.parse("30 ml mystery cordial", catalog: catalog)
        let pasted = RecipeDraft(pasting: reading, ounces: false)
        #expect(!pasted.pastedLines.isEmpty)
        #expect(pasted.hasUserInput)
    }

    @Test func blankStepsBecomeTheMethodsBasics() throws {
        let shaken = try #require(L10n.$override.withValue("zh-Hans") { draft([("gin", "45")]).recipe(catalog: catalog) })
        #expect(shaken.steps == ["把所有材料和冰块放进摇酒壶，用力摇约 12 秒。", "滤入装好冰的杯中。"])
        var written = draft([("gin", "45")])
        written.steps = "  第一步 \n\n第二步"
        #expect(written.recipe(catalog: catalog)?.steps == ["第一步", "第二步"])
        for method in Method.allCases {
            var draft = draft([("gin", "45")], method: method)
            draft.garnish = [.lemonTwist]
            #expect(draft.recipe(catalog: catalog)?.steps.isEmpty == false)
        }
    }

    /// 跟着调 reads the written-in steps like any recipe's: every amount lands on a step, and shaking draws the shaker.
    @Test(arguments: Method.allCases)
    func basicStepsFollowAlong(method: Method) throws {
        try L10n.$override.withValue("zh-Hans") {
            var draft = draft([("white_rum", "45"), ("lime_juice", "20"), ("simple_syrup", "15"), ("mint", "6")], method: method)
            draft.items[3].unit = .sprig
            draft.garnish = [.mint]
            let plan = followPlan(try #require(draft.recipe(catalog: catalog)))
            #expect(Set(plan.steps.flatMap { $0.measures.map(\.id) }) == Set(plan.measures.map(\.id)))
            if method == .shake { #expect(plan.steps[0].tool == .shaker) }
        }
    }

    @Test func everyGarnishHasOneTrayRow() {
        let rows = RecipeFinish.citrus + RecipeFinish.others
        #expect(rows.count == Garnish.allCases.count && Set(rows) == Set(Garnish.allCases))
    }

    @Test func garnishesKeepTheLatestThree() {
        var draft = RecipeDraft()
        for garnish in [Garnish.lemonTwist, .cherry, .mint, .umbrella] { draft.toggle(garnish) }
        #expect(draft.garnish == [.cherry, .mint, .umbrella])
        draft.toggle(.mint)
        #expect(draft.garnish == [.cherry, .umbrella])
    }

    @Test func theLookFollowsTheIngredientsUntilPicked() throws {
        var draft = draft([("gin", "45")], method: .stir)
        let pale = draft.displayLook(catalog: catalog)
        draft.items.append(EditableMeasure(ingredient: "campari", ounces: false))
        #expect(draft.displayLook(catalog: catalog) != pale)
        #expect(RecipeDraft().displayLook(catalog: catalog) == .clear)
        // Saved following the ingredients, it reopens following them; so does one with nothing liquid in it.
        let saved = try #require(draft.recipe(catalog: catalog))
        #expect(RecipeDraft(saved, editing: true, catalog: catalog).look == LookChoice())
        let dry = try #require(self.draft([("mint", "6")]).recipe(catalog: catalog))
        #expect(RecipeDraft(dry, editing: true, catalog: catalog).look == LookChoice())
        // A picked colour stays; a texture picked on its own leaves the colour following.
        draft.look.colors = ["#2A9AD4"]
        let picked = try #require(draft.recipe(catalog: catalog))
        #expect(RecipeDraft(picked, editing: true, catalog: catalog).look.colors == ["#2A9AD4"])
        var fizzy = self.draft([("gin", "45")], method: .stir)
        fizzy.look.bubbles = true
        fizzy.items.append(EditableMeasure(ingredient: "campari", ounces: false))
        #expect(fizzy.displayLook(catalog: catalog).bubbles)
        #expect(fizzy.displayLook(catalog: catalog).colors == fizzy.suggestedLook(catalog: catalog).colors)
        // A catalogue drink keeps its own colours and fill.
        let negroni = try #require(catalog.recipe("negroni"))
        #expect(RecipeDraft(negroni, editing: false, catalog: catalog).displayLook(catalog: catalog) == negroni.look)
    }

    /// Steps written in on saving are the method's: reopened, they change with it.
    @Test func basicStepsFollowTheMethodWhenReopened() throws {
        try L10n.$override.withValue("zh-Hans") {
            var shaken = draft([("gin", "45")])
            shaken.garnish = [.lemonTwist]
            let saved = try #require(shaken.recipe(catalog: catalog))
            var reopened = RecipeDraft(saved, editing: true, catalog: catalog)
            #expect(reopened.steps.isEmpty)
            reopened.method = .stir
            reopened.garnish = [.olive]
            #expect(try #require(reopened.recipe(catalog: catalog)).steps
                == ["把所有材料和冰块放进调酒杯，搅拌约 20 秒。", "滤入装好冰的杯中。", "用橄榄装饰。"])
        }
    }

    /// In another language the basic steps still tell 跟着调 the tool and the time.
    @Test func basicStepsReadBackInOtherLanguages() throws {
        try L10n.$override.withValue("en") {
            let recipe = try #require(draft([("gin", "45"), ("lime_juice", "20")]).recipe(catalog: catalog))
            #expect(recipe.steps[0] == "Put all the ingredients in a cocktail shaker with ice and shake hard for about 12 seconds.")
            let plan = followPlan(recipe)
            #expect(plan.steps[0].tool == .shaker && plan.steps[0].seconds == 12)
            #expect(plan.steps[0].measures.count == 2)
        }
        #expect(RecipeDraft.sourceStep("自己写的一步") == "自己写的一步")
    }

    @Test func muddlingNamesTheFruitAndHerbs() throws {
        try L10n.$override.withValue("zh-Hans") {
            var draft = draft([("mint", "6"), ("lime", "1"), ("white_rum", "45")], method: .muddle)
            draft.items[0].unit = .sprig
            draft.items[1].unit = .wedge
            let recipe = try #require(draft.recipe(catalog: catalog))
            #expect(recipe.steps[0] == "在杯中轻轻捣压薄荷、青柠。")
            #expect(Set(followPlan(recipe).steps[0].measures.map(\.name)) == ["薄荷", "青柠"])
        }
    }

    private func followPlan(_ recipe: Recipe) -> FollowPlan {
        let lines = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
        return FollowPlan(.init(recipe: recipe, strength: StrengthEstimator(catalog: catalog).estimate(recipe), servings: 1, lines: lines, catalog: catalog))
    }

    @Test func ownDrinksAreNotVersions() throws {
        let negroni = try #require(catalog.recipe("negroni"))
        #expect(RecipeDraft(negroni, editing: false, catalog: catalog).isVersion)
        let own = try #require(draft([("gin", "45")]).recipe(catalog: catalog))
        #expect(!RecipeDraft(own, editing: true, catalog: catalog).isVersion)
        let version = try #require(RecipeDraft(negroni, editing: false, catalog: catalog).recipe(catalog: catalog))
        #expect(RecipeDraft(version, editing: true, catalog: catalog).isVersion)
        #expect(!RecipeDraft().isVersion)
    }

    @Test func versionsKeepTheirSourceAndNewRecipesStartBlank() throws {
        let negroni = try #require(catalog.recipe("negroni"))
        let version = RecipeDraft(negroni, editing: false, catalog: catalog)
        #expect(version.id != negroni.id && version.cocktailID == negroni.cocktailID)
        #expect(version.garnish == negroni.garnish && version.glass == negroni.glass)
        #expect(version.hasUserInput)
        let saved = try #require(version.recipe(catalog: catalog))
        let reopened = try #require(RecipeDraft(saved, editing: true, catalog: catalog).recipe(catalog: catalog))
        #expect(reopened.sourceRecipeID == negroni.id)
        #expect(reopened.generatedVersionLabel == .myVersion)
        var link = draft([("gin", "45")])
        link.sourceURL = "example.com/negroni"
        #expect(link.hasInvalidSource && link.recipe(catalog: catalog) == nil)
        link.sourceURL = "https://example.com/negroni"
        #expect(!link.hasInvalidSource && link.recipe(catalog: catalog)?.sourceURL == "https://example.com/negroni")
    }
}

extension RecipeDraftTests {
    @Test func preservingATeaWhenRenamedAlsoPreservesItsStirAndTopUp() throws {
        var tea = CoastCup(ice: .cubes)
        try tea.apply(.pour("jasmine_tea", 75), in: catalog)
        try tea.apply(.pour("lemon_juice", 10), in: catalog)
        try tea.apply(.mix(.stir), in: catalog)
        try tea.apply(.pour("soda_water", 55), in: catalog)
        let recipe = try #require(tea.recipe(id: "personal_jasmine", name: "Garden", catalog: catalog))
        let cue = try #require(recipe.coastMix)
        #expect(cue.technique == .stir && cue.mixedCount == 2 && recipe.method == .build)
        var draft = RecipeDraft(recipe, editing: true, catalog: catalog)
        draft.name = "After the rain"
        let renamed = try #require(draft.recipe(catalog: catalog))
        #expect(renamed.isNonAlcoholic && renamed.coastMix == cue)
        draft.items[1].amount = "15"
        let adjusted = try #require(draft.recipe(catalog: catalog))
        #expect(adjusted.isNonAlcoholic && adjusted.coastMix == cue)
        draft.items.swapAt(0, 1)
        #expect(draft.recipe(catalog: catalog)?.coastMix == nil)
        draft.items.swapAt(0, 1)
        draft.items[0].ingredient = "gin"
        let fortified = try #require(draft.recipe(catalog: catalog))
        #expect(!fortified.isNonAlcoholic && fortified.coastMix == nil)
        var rewritten = RecipeDraft(recipe, editing: true, catalog: catalog)
        rewritten.steps = "Shake only the tea"
        #expect(rewritten.recipe(catalog: catalog)?.coastMix == nil)
    }
}
