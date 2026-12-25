import Catalog
import Engine
import Foundation
import Ink
import Testing
@testable import Screens

struct FollowPreparationTests {
    private let catalog = Catalog.shared

    private func model(_ recipe: Recipe, opened: Recipe? = nil, pantry: Pantry = Pantry()) -> FollowAlongScreen.Model {
        let known = opened == nil ? catalog : RecipeSnapshot(recipe: recipe).catalog(merging: catalog)
        return .init(recipe: recipe, strength: StrengthEstimator(catalog: known).estimate(recipe), servings: 2,
                     lines: Matcher(catalog: known).match(recipe, pantry: pantry).lines, catalog: known, openedRecipe: opened)
    }

    @Test func guideFollowsTheSamePoursAsTheFilmAndNeverRepeatsATotal() throws {
        for recipe in catalog.recipes {
            let score = try #require(PreparationProgram.bundled[recipe.id])
            let plan = FollowPlan(model(recipe))
            let steps = score.operations.map(\.step)
            #expect(steps == steps.sorted(), "\(recipe.id)")
            #expect(plan.steps.map(\.text) == recipe.steps, "\(recipe.id)")
            for (index, page) in plan.steps.enumerated() {
                let slots = score.operations.filter { $0.step == index }.compactMap(\.ingredient)
                #expect(page.measures.map(\.id) == slots, "\(recipe.id), \(index)")
                #expect(Set(slots).count == slots.count)
            }
            let uses = plan.steps.flatMap(\.measures)
            for measure in plan.measures {
                let sum = uses.filter { $0.id == measure.id }.reduce(0.0) { $0 + $1.amount.value }
                #expect(abs(sum - measure.amount.value) < 0.000001, "\(recipe.id), \(measure.id)")
            }
        }
    }

    @Test func tastingChangesThePouredGlassAndTheReceiptOncePerServing() throws {
        try L10n.$override.withValue("zh-Hans") {
            let recipe = try #require(catalog.recipe("daiquiri"))
            let additions = [TasteFix.Remedy.add("simple_syrup", perGlass: 5)]
            let base = FollowPlan(model(recipe))
            // The receipt is written in the units of the moment.
            let adjusted = VolumeUnit.$override.withValue(.millilitres) { FollowPlan(model(recipe), after: additions) }
            let journal = RecipeSnapshot(recipe: recipe, servings: 2).tasted(additions, catalog: catalog)
            #expect(adjusted.servedRecipe.items == journal.recipe.items)
            #expect(adjusted.swaps.map(\.replacement) == ["糖浆 15 ml → 20 ml"])
            #expect(adjusted.steps.dropLast() == base.steps.dropLast())
            let sharedGlass = try #require(adjusted.steps.last?.glass)
            #expect(sharedGlass.look == adjusted.servedRecipe.look)
            #expect(abs(sharedGlass.look.fill - recipe.look.fill - 0.025) < 0.000001)
            #expect(base.servedRecipe == recipe)
            #expect(!FolioDrink.isInEdition(adjusted.servedRecipe))
            #expect(recipe.afterTasting([.mixLonger(seconds: 5)]) == recipe)
            #expect(recipe.afterTasting([.add("simple_syrup", perGlass: 75)]).look.fill == 0.95)
        }
    }

    @Test func correctionOnlyRemovesOneSpoonOfTheChosenIngredient() throws {
        let recipe = try #require(catalog.recipe("daiquiri"))
        let taste = try #require(FollowPlan(model(recipe)).taste)
        let one = taste.adjusting([], ingredient: "simple_syrup")
        let two = taste.adjusting(one, ingredient: "simple_syrup")
        let both = taste.adjusting(two, ingredient: "lime_juice")
        #expect(both == [.add("simple_syrup", perGlass: 10), .add("lime_juice", perGlass: 5)])
        let once = taste.adjusting(both, ingredient: "simple_syrup", undo: true)
        #expect(once == [.add("simple_syrup", perGlass: 5), .add("lime_juice", perGlass: 5)])
        #expect(taste.adjusting(once, ingredient: "lime_juice", undo: true) == one)
        #expect(taste.adjusting(one, ingredient: "simple_syrup", undo: true).isEmpty)
        #expect(taste.adjusting(one, ingredient: "gin") == one)
        #expect(taste.adjusting([], ingredient: "lime_juice", undo: true).isEmpty)
    }

    @Test func tastingInTheGlassDoesNotChangeEarlierSteps() throws {
        let recipe = try #require(catalog.recipe("gin_tonic"))
        let base = FollowPlan(model(recipe))
        let adjusted = FollowPlan(model(recipe), after: [.add("tonic_water", perGlass: 30)])
        #expect(adjusted.servedRecipe.look.fill > recipe.look.fill)
        #expect(adjusted.swaps.count == 1)
        if base.pages.suffix(2) == [.taste, .done] { #expect(adjusted.steps == base.steps) }
        #expect(adjusted.steps.first == base.steps.first)
        #expect(adjusted.servedRecipe.garnish == base.servedRecipe.garnish)
    }

    @Test func twoHighballsKeepIceThenSpiritThenWaterAfterASwap() throws {
        let recipe = try #require(catalog.recipe("mizuwari"))
        var draft = MeasureDraft(RecipeSnapshot(recipe: recipe, servings: 2))
        draft.replace(draft.items[0].id, with: "gin")
        let made = try #require(draft.snapshot(catalog: catalog))
        #expect(made.recipe.look.colors != recipe.look.colors)
        #expect(made.recipe.look.fill == recipe.look.fill)
        for language in L10n.languages {
            try L10n.$override.withValue(language.id) {
                let changed = FollowPlan(model(made.recipe, opened: recipe))
                let gin = try #require(catalog["gin"])
                #expect(changed.steps[1].text.contains(gin.name), "\(language.id)")
                #expect(!changed.steps[1].text.localizedCaseInsensitiveContains("whisky"))
                #expect(changed.steps[0].text == recipe.steps[0] && changed.steps[2].text == recipe.steps[2])
                for plan in [FollowPlan(model(recipe)), changed] {
                    #expect(plan.perGlass)
                    #expect(plan.steps.map { $0.measures.map(\.id) } == [[], [0], [1]])
                    #expect(plan.steps[0].glass == nil && plan.steps[0].servingIce == .cubes)
                    let partial = try #require(plan.steps[1].glass)
                    #expect(abs(partial.look.fill - recipe.look.fill * 45 / 145) < 0.000001)
                    #expect(partial.ice == recipe.ice)
                    #expect(plan.steps[1].measures.first?.amount == Amount(45, .ml))
                    #expect(plan.steps[2].measures.first?.amount == Amount(100, .ml))
                    #expect(plan.steps[2].glass?.look.fill == recipe.look.fill)
                }
                #expect(changed.steps[1].glass?.look.colors == [gin.color])
                #expect(changed.steps[2].glass?.look.colors == made.recipe.look.colors)
                #expect(changed.servedRecipe.look.colors == made.recipe.look.colors)
                let first = try #require(changed.steps[1].measures.first)
                #expect(first.ingredient == "gin" && first.prepNote == nil)
                let value = Serving.text(for: first.amount, servings: 1, spoken: true)
                #expect(first.spoken(onStep: true, servings: 2).contains(L10n.tr("每杯 {0}，共 {1} 杯", value, 2)))
            }
        }
        #expect(recipe.items[0].ingredient == "whiskey")
    }

    @Test func splashAndTopUpAreGuidesAndAgreeWithTheDemonstration() throws {
        try L10n.$override.withValue("zh-Hans") {
            for id in ["mojito", "mojito_sugar", "bourbon_lift", "lemon_mint"] {
                let recipe = try #require(catalog.recipe(id))
                let model = model(recipe)
                let plan = FollowPlan(model)
                let film = try #require(MixingPlan(recipe: recipe, lines: model.lines, catalog: catalog)).storyboard
                for slot in recipe.items.indices {
                    let uses = plan.steps.flatMap(\.measures).filter { $0.id == slot }
                    guard uses.count == 2 else { continue }
                    let details = film.beats.filter { $0.action.ingredient == slot }.map(\.detail)
                    let expected = uses.map {
                        let text = Serving.text(for: $0.amount)
                        return $0.approximate ? L10n.tr("约 {0}", text) : text
                    }
                    #expect(details == expected, "\(id), \(slot)")
                }
                if id == "lemon_mint" {
                    let uses = plan.steps.flatMap(\.measures)
                    #expect(uses.filter { $0.ingredient == "water" }.map(\.amount) == [Amount(125, .ml), Amount(125, .ml)])
                    #expect(uses.filter { $0.ingredient == "sugar" }.map(\.amount) == [Amount(3, .tsp), Amount(3, .tsp)])
                } else {
                    let soda = plan.steps.flatMap(\.measures).filter { $0.ingredient == "soda_water" }
                    #expect(soda.map(\.amount) == (id == "bourbon_lift" ? [Amount(51, .topUp), Amount(9, .ml)] : [Amount(7, .ml), Amount(53, .topUp)]))
                    #expect(soda.filter(\.approximate).count == 1)
                    #expect(soda.allSatisfy { $0.spoken(onStep: true, servings: 2).contains("约") })
                }
            }
        }
    }

    @Test func skippingAnOptionalLineKeepsTheLaterSlotsAndDropsTheOldInstruction() throws {
        try L10n.$override.withValue("zh-Hans") {
            let recipe = try #require(catalog.recipe("ve_n_to"))
            var draft = MeasureDraft(RecipeSnapshot(recipe: recipe))
            draft.skipped.insert(draft.items[4].id)
            let made = try #require(draft.snapshot(catalog: catalog))
            let plan = FollowPlan(model(made.recipe, opened: recipe))
            #expect(plan.steps[3].measures.map(\.ingredient) == [IngredientID("grapes")])
            #expect(!plan.steps[1].text.contains("蛋清"))
            let sour = try #require(catalog.recipe("whiskey_sour"))
            let noEgg = RecipeSnapshot(recipe: sour).with(items: sour.items.filter { !$0.optional }, catalog: catalog)
            let steps = FollowPlan(model(noEgg.recipe)).steps
            #expect(!steps.contains { $0.text.contains("蛋清") })
            #expect(steps[1].seconds == 15)
        }
    }

    @Test func aCatalogCopyKeptInAnotherLanguageStaysOnTheRightStep() throws {
        let source = try #require(catalog.recipe("mizuwari"))
        let saved = try L10n.$override.withValue("ja") {
            var draft = MeasureDraft(RecipeSnapshot(recipe: source))
            draft.replace(draft.items[0].id, with: "gin")
            draft.savesVersion = true
            return try #require(draft.version(catalog: catalog))
        }
        L10n.$override.withValue("en") {
            let plan = FollowPlan(model(saved))
            #expect(plan.steps.map { $0.measures.map(\.id) } == [[], [0], [1]])
            #expect(plan.steps[1].text.contains("Gin"))
        }
    }

    @Test func signedSlotsDoNotOverrideHandwrittenSteps() throws {
        try L10n.$override.withValue("zh-Hans") {
            var personal = try #require(catalog.recipe("mizuwari")).personalVersion(basedOn: "A")
            personal.steps = ["杯底先加水。", "倒入威士忌。", "搅拌。"]
            var draft = MeasureDraft(RecipeSnapshot(recipe: personal))
            draft.replace(draft.items[0].id, with: "gin")
            let changed = try #require(draft.snapshot(catalog: catalog))
            let plan = FollowPlan(model(changed.recipe, opened: personal))
            #expect(plan.steps.map { $0.measures.map(\.id) } == [[1], [0], []])
            #expect(plan.steps.map(\.text) == ["杯底先加水。", "倒入金酒。", "搅拌。"])
        }
    }
}

extension FollowPreparationTests {
    @Test func theBookNamesTheActualReplacementEvenWhenItAppearsTwice() throws {
        try L10n.$override.withValue("zh-Hans") {
            let mint = try #require(catalog.recipe("mojito_sugar"))
            var draft = MeasureDraft(RecipeSnapshot(recipe: mint))
            draft.replace(draft.items[0].id, with: "basil")
            let basil = try #require(draft.snapshot(catalog: catalog))
            let revised = FollowPlan(model(basil.recipe))
            #expect(!revised.steps[0].text.contains("薄荷"))
            #expect(revised.steps[0].text.contains("罗勒"))

            let airmail = try #require(catalog.recipe("airmail"))
            var other = MeasureDraft(RecipeSnapshot(recipe: airmail))
            other.replace(other.items[1].id, with: "soda_water")
            let sparkling = try #require(other.snapshot(catalog: catalog))
            let steps = FollowPlan(model(sparkling.recipe)).steps
            #expect(steps[0].text.contains("苏打水以外") && !steps[0].text.contains("香槟"))
            #expect(steps[1].text.contains("香槟杯") && steps[1].text.hasSuffix("加入苏打水"))
            #expect(steps[1].measures.map(\.ingredient) == [IngredientID("soda_water")])

            let mojito = try #require(catalog.recipe("mojito"))
            let swapped = FollowPlan(model(mojito, pantry: Pantry(owned: ["cachaca"])))
            let rum = try #require(swapped.steps[2].measures.first { $0.ingredient == "white_rum" })
            #expect(rum.useName == "卡莎萨")
            #expect(swapped.steps[2].text.contains(rum.useName) && !swapped.steps[2].text.contains("白朗姆"))
        }
    }

    @Test func skippingAFruitDropsOnlyItsOwnGarnishAndKeepsActualJuiceSeparate() throws {
        func omitting(_ ingredient: IngredientID, from recipe: Recipe) throws -> FollowPlan {
            var draft = MeasureDraft(RecipeSnapshot(recipe: recipe))
            let optional = try #require(draft.items.first { $0.ingredient == ingredient && $0.optional })
            draft.skipped.insert(optional.id)
            let made = try #require(draft.snapshot(catalog: catalog))
            return FollowPlan(model(made.recipe, opened: recipe))
        }
        try L10n.$override.withValue("zh-Hans") {
            let gin = try #require(catalog.recipe("gin_tonic"))
            let withoutLime = try omitting("lime", from: gin)
            let last = try #require(withoutLime.steps.last)
            #expect(last.measures.isEmpty && last.glass?.garnish.isEmpty == true)
            #expect(last.text == Method.stir.name)
            #expect(withoutLime.servedRecipe.garnish.isEmpty)
            #expect(gin.garnish == [.limeWedge])
            #expect(FollowPlan(model(gin)).steps.last?.measures.first?.ingredient == "lime")

            let crushed = try #require(catalog.recipe("caipirinha_caipirosca"))
            let withoutJuice = try omitting("lime_juice", from: crushed)
            #expect(withoutJuice.steps[0].measures.contains { $0.ingredient == "lime" })
            #expect(!withoutJuice.steps[1].measures.contains { $0.ingredient == "lime_juice" })
            #expect(withoutJuice.servedRecipe.garnish == [.limeWheel])

            let lillet = try #require(catalog.recipe("lillet_tonic"))
            let noMint = try omitting("mint", from: lillet)
            #expect(noMint.servedRecipe.garnish == [.strawberry, .cucumber])
            #expect(noMint.steps.last?.text.contains("薄荷") == false)
            let horse = try #require(catalog.recipe("horses_neck"))
            let noPeel = try omitting("lemon", from: horse)
            #expect(!noPeel.steps.contains { $0.text.contains("柠檬皮") || $0.text.contains("放好杯饰") })
        }
    }

    @Test func theLastSplashOfBourbonLiftIsNotAnotherTopUp() throws {
        try L10n.$override.withValue("zh-Hans") {
            let recipe = try #require(catalog.recipe("bourbon_lift"))
            let board = try #require(MixingPlan(recipe: recipe, lines: model(recipe).lines, catalog: catalog)).storyboard
            let captions = MixingCaptions(board)
            let soda = board.beats.indices.filter { board.beats[$0].action.ingredient == 4 }
            #expect(soda.map { captions.cue(at: board.start(of: $0)).current.text } == ["苏打水 加满", "苏打水 少许"])
        }
    }

    @Test func checkThePhysicalOrderAgainstSpecificRecipes() throws {
        let fixtures: [(String, IngredientID, [Int])] = [
            ("americano", "soda_water", [2]), ("spritz_campari", "soda_water", [2]),
            ("mojito_sugar", "soda_water", [1, 2]), ("penicillin", "lemon_juice", [1]),
            ("penicillin", "islay_scotch", [3]), ("ti_punch", "rhum_agricole", [2]),
            ("gin_gin_mule", "ginger_beer", [2]), ("airmail", "champagne", [1]),
            ("juliet_romeo", "salt", [0]), ("juliet_romeo", "rose_water", [3]),
            ("juliet_romeo", "angostura_bitters", [3]), ("sgroppino", "prosecco", [2]),
            ("transfusion", "grape_juice", [0]), ("transfusion", "grapes", [2]),
            ("dons_special_daiquiri", "passion_fruit_syrup", [0]), ("dons_special_daiquiri", "passion_fruit", [2]),
            ("sweet_tart", "sugar", [0]), ("brandy_crusta", "lemon", [1]),
            ("espresso_martini", "espresso", [2]), ("yuzu_toddy", "water", [1]),
        ]
        for (id, ingredient, expected) in fixtures {
            let recipe = try #require(catalog.recipe(id))
            let steps = FollowPlan(model(recipe)).steps
            let actual = steps.indices.filter { index in steps[index].measures.contains { $0.ingredient == ingredient } }
            #expect(actual == expected, "\(id), \(ingredient)")
        }
        let ramos = try #require(catalog.recipe("ramos_gin_fizz"))
        let plan = FollowPlan(model(ramos))
        #expect(plan.steps[2].glass == nil && plan.steps[2].note == nil)
        #expect(plan.steps[4].glass != nil && plan.steps[4].note != nil)
        #expect(plan.steps[5].measures.first?.individual == true)
    }
}

extension FollowPreparationTests {
    @Test func whiskeyAndAReplacementAppearBeforeWaterWithTheRightInk() throws {
        let original = try #require(catalog.recipe("mizuwari"))
        let whiskey = try #require(catalog["whiskey"])
        let gin = try #require(catalog["gin"])
        var draft = MeasureDraft(RecipeSnapshot(recipe: original))
        draft.replace(draft.items[0].id, with: "gin")
        let swapped = try #require(draft.snapshot(catalog: catalog))
        for servings in [1, 2] {
            var source = model(original)
            source.servings = servings
            var edited = model(swapped.recipe, opened: original)
            edited.servings = servings
            let old = FollowPlan(source), new = FollowPlan(edited)
            #expect(old.steps[1].glass?.look.colors == [whiskey.color])
            #expect(new.steps[1].glass?.look.colors == [gin.color])
            #expect(old.steps[2].glass?.look == original.look)
            #expect(new.steps[2].glass?.look == swapped.recipe.look)
            #expect(old.steps[1].glass?.look.fill == new.steps[1].glass?.look.fill)
        }
    }

    @Test func aJuiceInTheBlenderCannotTintTheOtherGlass() throws {
        let original = try #require(catalog.recipe("garibaldi"))
        let campari = try #require(catalog["campari"])
        let plan = FollowPlan(model(original))
        #expect(plan.steps[0].glass == nil)
        #expect(plan.steps[1].glass?.look.colors == [campari.color])
        #expect(plan.steps[2].glass?.look.colors == original.look.colors)
        #expect(plan.steps[2].glass?.garnish.isEmpty == true)
        #expect(plan.steps[3].glass == DrinkSpec(original))
    }

    @Test func aStandInTintsOnlyItsOwnStepAndAPreparedSyrupStillLooksLikeSyrup() throws {
        let mojito = try #require(catalog.recipe("mojito"))
        let plan = FollowPlan(model(mojito, pantry: Pantry(owned: ["lemon_juice", "sugar"])))
        let first = [RecipeItem("lemon_juice", Amount(20, .ml)), RecipeItem("simple_syrup", Amount(15, .ml))]
        let splash = first + [RecipeItem("soda_water", Amount(7, .ml))]
        #expect(plan.steps[0].glass?.look.colors == DrinkLook.suggested(for: first, method: mojito.method, catalog: catalog)?.colors)
        #expect(plan.steps[1].glass?.look.colors == DrinkLook.suggested(for: splash, method: mojito.method, catalog: catalog)?.colors)
        #expect(plan.steps[2].glass?.look.colors == plan.servedRecipe.look.colors)
        #expect(plan.steps[2].glass?.garnish.isEmpty == true)
        #expect(plan.steps[3].glass?.garnish == mojito.garnish)
    }

    @Test func addLayersOneAtATimeAndFallBackForAnUnknownBottle() throws {
        let shot = try #require(catalog.recipe("b52"))
        let plan = FollowPlan(model(shot))
        let coffee = try #require(catalog["coffee_liqueur"])
        let cream = try #require(catalog["irish_cream"])
        #expect(plan.steps[1].glass?.look.colors == [coffee.color])
        #expect(plan.steps[2].glass?.look.colors == [coffee.color, cream.color])
        #expect(plan.steps[3].glass?.look == shot.look)
        let old = FollowPlan.partial(shot, fraction: 0.5, iced: false,
                                     liquids: [RecipeItem("custom_unknown", Amount(10, .ml))], catalog: catalog)
        #expect(old.look.colors == shot.look.colors)
        #expect(old.look.layered == shot.look.layered)
    }
}

extension FollowPreparationTests {
    @Test func receiptNamesTheNewBottleWithoutRenamingTheDrink() throws {
        let original = try #require(catalog.recipe("mizuwari"))
        var draft = MeasureDraft(RecipeSnapshot(recipe: original))
        draft.replace(draft.items[0].id, with: "gin")
        let changed = try #require(draft.snapshot(catalog: catalog))
        for language in L10n.languages {
            try L10n.$override.withValue(language.id) {
                let old = try #require(catalog["whiskey"]).name
                let new = try #require(catalog["gin"]).name
                let made = FollowPlan(model(changed.recipe, opened: original))
                #expect(made.servedRecipe.name == original.name)
                #expect(made.swaps == [FollowSwap(original: old, replacement: new)])
                let actual = try #require(made.swaps.first)
                let line = actual.summary(rightToLeft: language.id == "ar")
                #expect(line.contains(old) && line.contains(new))
                #expect(line.contains(language.id == "ar" ? "←" : "→"))
                #expect(actual.spoken.contains(old) && actual.spoken.contains(new))
            }
        }
    }

    @Test func receiptDistinguishesSwapsFromQuantitiesOmissionsAndMakeAheadSyrup() throws {
        let recipe = try #require(catalog.recipe("gin_tonic"))
        var items = Array(recipe.items.dropLast())
        items[0] = RecipeItem("gin", Amount(30, .ml))
        let less = RecipeSnapshot(recipe: recipe).with(items: items, catalog: catalog)
        #expect(FollowPlan(model(less.recipe, opened: recipe)).swaps.isEmpty)

        let mojito = try #require(catalog.recipe("mojito"))
        let plan = FollowPlan(model(mojito, pantry: Pantry(owned: ["sugar", "cachaca", "lemon_juice"])))
        let lemon = try #require(catalog["lemon_juice"]).name
        let cane = try #require(catalog["cachaca"]).name
        #expect(plan.swaps.map(\.replacement) == [lemon, cane])
        #expect(plan.makeAhead.count == 1)
    }
}
