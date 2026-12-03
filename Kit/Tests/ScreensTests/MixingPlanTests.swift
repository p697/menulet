import Catalog
import Engine
import Foundation
import Ink
import Testing

@testable import Screens

struct MixingPlanTests {
    private let catalog = Catalog.shared
    private static let recipes = ["daiquiri", "negroni", "mojito"]

    private func plan(_ recipe: Recipe, pantry: Pantry = Pantry()) -> MixingPlan? {
        MixingPlan(
            recipe: recipe, lines: Matcher(catalog: catalog).match(recipe, pantry: pantry).lines, catalog: catalog)
    }

    private func storyboard(_ id: String) throws -> MixingStoryboard {
        let recipe = try #require(catalog.recipe(id))
        return try #require(plan(recipe)).storyboard
    }

    @Test func daiquiriMeasuresThenIcesSealsShakesAndStrainsWithoutServingOldIce() throws {
        let board = try storyboard("daiquiri")
        let actions = board.beats.map(\.action)
        let pours = actions.enumerated().compactMap { index, action -> Int? in
            if case .pour(_, _, true) = action { index } else { nil }
        }
        let ice = try #require(actions.firstIndex(of: .ice))
        let seal = try #require(actions.firstIndex(of: .seal))
        let shake = try #require(actions.firstIndex(of: .shake))
        let strain = try #require(actions.firstIndex(of: .strain))
        #expect(pours.count == 3 && pours.allSatisfy { $0 < ice })
        #expect(ice < seal && seal < shake && shake < strain)
        #expect(!actions.contains(.stir) && !actions.contains(.muddle))
        #expect(board.shaken && board.drink.ice == .none)
        #expect((4...5).contains(board.beats[shake].duration), "Leave room for lift, repeated strokes and a controlled finish")
        #expect(board.beats[shake].detail.contains("10") && board.beats[shake].detail.contains("12"))
        #expect(board.beats[shake].duration < 10, "The demonstration is separate from actual preparation timing")
    }

    @Test func negroniIsBuiltAndStirredInItsServingGlass() throws {
        let board = try storyboard("negroni")
        let actions = board.beats.map(\.action)
        let ice = try #require(actions.firstIndex(of: .ice))
        let stir = try #require(actions.firstIndex(of: .stir))
        let garnish = try #require(actions.firstIndex(of: .garnish))
        let pours = actions.enumerated().compactMap { index, action -> Int? in
            if case .pour = action { index } else { nil }
        }
        #expect(pours.count == 3 && pours.allSatisfy { ice < $0 && $0 < stir })
        #expect(stir < garnish)
        #expect(!board.shaken && board.drink.glass == .rocks && board.drink.ice == .bigCube)
        #expect(!actions.contains(.shake) && !actions.contains(.strain) && !actions.contains(.seal))
    }

    @Test func mojitoMuddlesBeforeIceAndSplitsSodaWithoutShakingCarbonation() throws {
        let recipe = try #require(catalog.recipe("mojito"))
        let soda = try #require(recipe.items.firstIndex { $0.ingredient == "soda_water" })
        let rum = try #require(recipe.items.firstIndex { $0.ingredient == "white_rum" })
        let board = try #require(plan(recipe)).storyboard
        let actions = board.beats.map(\.action)
        let muddle = try #require(actions.firstIndex(of: .muddle))
        let ice = try #require(actions.firstIndex(of: .ice))
        let stir = try #require(actions.firstIndex(of: .stir))
        let sodaPours = actions.enumerated().compactMap {
            index, action -> (index: Int, portion: Double, measured: Bool)? in
            if case .pour(soda, let portion, let measured) = action { (index, portion, measured) } else { nil }
        }
        let rumPour = try #require(actions.firstIndex { $0.ingredient == rum })
        #expect(sodaPours.count == 2)
        #expect(muddle < sodaPours[0].index && sodaPours[0].index < ice)
        #expect(ice < rumPour && rumPour < sodaPours[1].index && sodaPours[1].index < stir)
        #expect(sodaPours.allSatisfy { !$0.measured })
        #expect(abs(sodaPours.reduce(0) { $0 + $1.portion } - 1) < 0.000001)
        #expect(!actions.contains(.shake) && !actions.contains(.seal) && !actions.contains(.strain))
        #expect(!board.shaken && board.drink.ice == .crushed)

        let firstPour = sodaPours[0].index
        let afterFirst = board.frame(at: board.start(of: firstPour) + board.beats[firstPour].duration - 0.000001)
        #expect(abs(afterFirst.amounts[soda] - sodaPours[0].portion) < 0.000001)
        #expect(abs(board.frame(at: board.duration).amounts[soda] - 1) < 0.000001)
    }

    @Test(arguments: recipes)
    func filmsAreFiniteAndFinishWithEveryIngredientAddedExactlyOnce(id: String) throws {
        let board = try storyboard(id)
        #expect(board.duration > 5 && board.duration < 35)
        #expect(board.beats.first?.action == .prepare && board.beats.last?.action == .serve)
        #expect(board.beats.allSatisfy { $0.duration.isFinite && $0.duration > 0 })
        let frame = board.frame(at: board.duration)
        #expect(frame.beat == board.beats.count - 1 && abs(frame.presented - 1) < 0.000001)
        for (index, ingredient) in board.ingredients.enumerated() where ingredient.millilitres > 0 {
            #expect(abs(frame.amounts[index] - 1) < 0.000001, "\(id): \(ingredient.name)")
        }
        if id == "mojito" { #expect(frame.additions[0] == 1) }
        if id == "daiquiri" {
            #expect(frame.strained == 1 && frame.sealed == 0)
        } else {
            #expect(frame.garnished == 1 && frame.strained == 0)
        }
    }

    @Test(arguments: recipes)
    func seekingBackwardAndForwardReconstructsTheSameAmounts(id: String) throws {
        let board = try storyboard(id)
        let times = [0.0, board.duration * 0.23, board.duration * 0.61, board.duration * 0.86, board.duration]
        let forward = times.map(board.frame)
        for index in times.indices.reversed() {
            _ = board.frame(at: board.duration)
            _ = board.frame(at: 0)
            #expect(board.frame(at: times[index]) == forward[index])
            #expect(forward[index].amounts.allSatisfy { (0...1).contains($0) })
        }
        #expect(board.frame(at: -5) == board.frame(at: 0))
        #expect(board.frame(at: board.duration + 5) == board.frame(at: board.duration))
        #expect(board.frame(at: .nan) == board.frame(at: 0))
    }

    @Test(arguments: recipes)
    func stepExcerptsStartAndEndOnThatStepsOwnActions(id: String) throws {
        let recipe = try #require(catalog.recipe(id))
        let board = try #require(plan(recipe)).storyboard
        for step in recipe.canonicalSteps.indices {
            let interval = try #require(board.interval(forStep: step))
            #expect(interval.lowerBound < interval.upperBound)
            #expect(
                board.beats[board.frame(at: interval.lowerBound).beat].step == step, "\(id), step \(step), beginning")
            #expect(board.beats[board.frame(at: interval.upperBound).beat].step == step, "\(id), step \(step), ending")
            #expect(interval.upperBound < board.duration)
        }
        #expect(board.interval(forStep: -1) == nil && board.interval(forStep: recipe.steps.count) == nil)
    }

    @Test(arguments: recipes)
    func exactActionBoundariesBelongToTheNewActionWithoutMovingEarlierFrames(id: String) throws {
        let board = try storyboard(id)
        for index in board.beats.indices {
            let start = board.start(of: index)
            let opening = board.frame(at: start)
            #expect(opening.beat == index, "\(id), action \(index)")
            #expect(abs(opening.progress) < 0.00000001)
            if index > 0 {
                #expect(
                    board.frame(at: start - 0.0000001).beat == index - 1,
                    "A boundary fix must not consume the previous action's final frames")
            }
        }
    }

    @Test func fillingAJiggerDoesNotYetAddThatLiquidToTheShaker() throws {
        let board = try storyboard("daiquiri")
        let pour = try #require(board.beats.firstIndex { if case .pour = $0.action { true } else { false } })
        let ingredient = try #require(board.beats[pour].action.ingredient)
        let start = board.start(of: pour)
        let duration = board.beats[pour].duration
        #expect(board.frame(at: start + duration * 0.45).amounts[ingredient] == 0)
        let halfPoured = board.frame(at: start + duration * 0.75).amounts[ingredient]
        #expect(halfPoured > 0 && halfPoured < 1)
        #expect(board.frame(at: start + duration * 0.95).amounts[ingredient] == 1)
    }

    @Test(arguments: recipes)
    func adjustedAmountsUseTheActualRecipeRatherThanTheReference(id: String) throws {
        var recipe = try #require(catalog.recipe(id))
        let index = try #require(recipe.items.firstIndex { $0.amount.unit == .ml })
        let item = recipe.items[index]
        recipe.items[index] = RecipeItem(item.ingredient, Amount(42.5, .ml))
        let board = try #require(plan(recipe)).storyboard
        #expect(board.ingredients[index].millilitres == 42.5)
        #expect(board.ingredients[index].measure == Serving.text(for: Amount(42.5, .ml), servings: 1))
        #expect(board.beats.contains { $0.action.ingredient == index && $0.detail == board.ingredients[index].measure })
    }

    @Test func changedTechniqueStepsIngredientsAndUnitsFallBackInsteadOfGuessing() throws {
        let original = try #require(catalog.recipe("daiquiri"))
        let changes: [(String, (inout Recipe) -> Void)] = [
            ("method", { $0.method = .stir }),
            ("glass", { $0.glass = .highball }),
            ("ice", { $0.ice = .cubes }),
            ("garnish", { $0.garnish = [.mint] }),
            ("steps", { $0.steps = ["Blend with crushed ice."] }),
            ("replacement", { $0.items[0] = RecipeItem("gin", $0.items[0].amount) }),
            ("extra ingredient", { $0.items.append(RecipeItem("mint", Amount(1, .sprig))) }),
            ("missing ingredient", { $0.items.removeLast() }),
            ("dash", { $0.items[0] = RecipeItem("white_rum", Amount(2, .dash)) }),
            ("top-up", { $0.items[0] = RecipeItem("white_rum", Amount(60, .topUp)) }),
            ("zero", { $0.items[0] = RecipeItem("white_rum", Amount(0, .ml)) }),
            ("non-finite", { $0.items[0] = RecipeItem("white_rum", Amount(.infinity, .ml)) }),
        ]
        for (name, change) in changes {
            var recipe = original
            change(&recipe)
            #expect(plan(recipe) == nil, "Must fall back for \(name)")
        }
        var mojito = try #require(catalog.recipe("mojito"))
        let mint = try #require(mojito.items.firstIndex { $0.ingredient == "mint" })
        mojito.items[mint] = RecipeItem("mint", Amount(5, .ml))
        #expect(plan(mojito) == nil, "Liquid mint cannot be demonstrated as leaves")
        let manhattan = try #require(catalog.recipe("manhattan"))
        #expect(plan(manhattan)?.storyboard.vessel == .mixingGlass)
    }

    @Test func staleMatchingLinesCannotShowAFormerAmountOrVersion() throws {
        var recipe = try #require(catalog.recipe("daiquiri"))
        let stale = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
        recipe.items[0] = RecipeItem("white_rum", Amount(45, .ml))
        #expect(MixingPlan(recipe: recipe, lines: stale, catalog: catalog) == nil)
        #expect(plan(recipe) != nil)
    }

    @Test(arguments: recipes)
    func unchangedEnglishPersonalStepsAndOunceAmountsKeepTheAuditedAnimation(id: String) throws {
        try L10n.$override.withValue("en") {
            try VolumeUnit.$override.withValue(.ounces) {
                let original = try #require(catalog.recipe(id))
                var personal = original.personalVersion(basedOn: original.versionName)
                let liquid = try #require(personal.items.firstIndex { $0.amount.unit == .ml })
                let ingredient = personal.items[liquid].ingredient
                personal.items[liquid] = RecipeItem(ingredient, Amount(45, .ml))
                #expect(personal.canonicalSteps == original.steps)
                #expect(personal.canonicalSteps != original.canonicalSteps)
                let board = try #require(plan(personal)).storyboard
                #expect(board.ingredients[liquid].measure == "1½ oz")
                #expect(board.ingredients[liquid].millilitres == 45)
                // A subsequent app-language change must not lose recognition of the saved English wording.
                #expect(L10n.$override.withValue("zh-Hans") { plan(personal) } != nil)
            }
        }
    }

    @Test func preparedJuiceIsNotDrawnAsWholeFruitBeingPoured() throws {
        let recipe = try #require(catalog.recipe("daiquiri"))
        let lime = try #require(recipe.items.firstIndex { $0.ingredient == "lime_juice" })
        let pantry = Pantry(owned: ["white_rum", "lime", "simple_syrup"])
        let board = try #require(plan(recipe, pantry: pantry)).storyboard
        #expect(board.ingredients[lime].millilitres == 20)
        #expect(board.ingredients[lime].vessel != .fruit)
        #expect(board.ingredients[lime].name == catalog["lime_juice"]?.name)
    }
}
