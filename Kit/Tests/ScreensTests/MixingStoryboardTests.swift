import Catalog
import Engine
import Foundation
import Ink
import Testing

@testable import Screens

struct MixingStoryboardTests {
    private static let recipes = ["daiquiri", "negroni", "mojito"]
    private let catalog = Catalog.shared
    private let tolerance = 0.000_000_1

    private func storyboard(_ id: String, adjusted: Bool = false) throws -> MixingStoryboard {
        var recipe = try #require(catalog.recipe(id))
        if adjusted {
            for index in recipe.items.indices where recipe.items[index].amount.unit == .ml {
                let item = recipe.items[index]
                recipe.items[index] = RecipeItem(item.ingredient, Amount(12.5 + Double(index) * 17.25, .ml))
            }
        }
        let lines = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
        return try #require(MixingPlan(recipe: recipe, lines: lines, catalog: catalog)).storyboard
    }

    private func frame(_ board: MixingStoryboard, beat: Int, progress: Double) -> MixingStoryboard.Frame {
        board.frame(at: board.start(of: beat) + board.beats[beat].duration * progress)
    }

    private func near(_ actual: Double, _ expected: Double) -> Bool { abs(actual - expected) < tolerance }

    @Test(arguments: recipes)
    func everyFrameConservesEachIngredientInBothReferenceAndAdjustedRecipes(id: String) throws {
        for adjusted in [false, true] {
            let board = try storyboard(id, adjusted: adjusted)
            // A 120 Hz traversal also covers time between nominal keyframes, not just their endpoints.
            for tick in 0...Int(ceil(board.duration * 120)) {
                let frame = board.frame(at: Double(tick) / 120)
                #expect(frame.liquids.count == board.ingredients.count)
                for (index, liquid) in frame.liquids.enumerated() {
                    let total = board.ingredients[index].millilitres
                    let positions = [liquid.source, liquid.measure, liquid.mixing, liquid.serving]
                    #expect(positions.allSatisfy { $0.isFinite && $0 >= -tolerance })
                    #expect(
                        near(positions.reduce(0, +), total), "\(id), ingredient \(index), time \(Double(tick) / 120)")
                    #expect(near(frame.amounts[index], total > 0 ? (liquid.mixing + liquid.serving) / total : 0))
                    if !board.shaken { #expect(liquid.mixing == 0, "Built drinks stay in the serving glass") }
                    if total == 0 { #expect(positions.allSatisfy { $0 == 0 }, "Mint is solid, not liquid volume") }
                }
            }
            let final = board.frame(at: board.duration)
            for (index, liquid) in final.liquids.enumerated() {
                #expect(near(liquid.source, 0) && near(liquid.measure, 0) && near(liquid.mixing, 0))
                #expect(near(liquid.serving, board.ingredients[index].millilitres))
            }
        }
    }

    @Test(arguments: recipes)
    func measuredPoursFillTheMeasureBeforeTransferringExactlyTheSameVolume(id: String) throws {
        let board = try storyboard(id, adjusted: true)
        for (beat, action) in board.beats.map(\.action).enumerated() {
            guard case .pour(let ingredient, let portion, true) = action else { continue }
            let quantity = board.ingredients[ingredient].millilitres * portion
            let initial = frame(board, beat: beat, progress: 0).liquids[ingredient]
            let fillStart = frame(board, beat: beat, progress: MixingStoryboard.measuredFill.lowerBound).liquids[
                ingredient]
            #expect(near(fillStart.source, initial.source) && near(fillStart.measure, initial.measure))
            #expect(near(fillStart.mixing, initial.mixing) && near(fillStart.serving, initial.serving))
            let halfFill = frame(board, beat: beat, progress: 0.325).liquids[ingredient]
            #expect(near(halfFill.source, initial.source - quantity / 2))
            #expect(near(halfFill.measure, quantity / 2))
            #expect(near(halfFill.mixing + halfFill.serving, initial.mixing + initial.serving))
            let filled = frame(board, beat: beat, progress: 0.53).liquids[ingredient]
            #expect(near(filled.source, initial.source - quantity) && near(filled.measure, quantity))
            #expect(near(filled.mixing + filled.serving, initial.mixing + initial.serving))
            let halfEmpty = frame(board, beat: beat, progress: (MixingStoryboard.measuredEmpty.lowerBound + MixingStoryboard.measuredEmpty.upperBound) / 2).liquids[ingredient]
            #expect(near(halfEmpty.source, filled.source) && near(halfEmpty.measure, quantity / 2))
            #expect(near(halfEmpty.mixing + halfEmpty.serving, initial.mixing + initial.serving + quantity / 2))
            let emptied = frame(board, beat: beat, progress: MixingStoryboard.measuredEmpty.upperBound).liquids[
                ingredient]
            #expect(near(emptied.measure, 0))
            #expect(near(emptied.mixing + emptied.serving, initial.mixing + initial.serving + quantity))
            #expect(
                frame(board, beat: beat, progress: 0.99).liquids[ingredient] == emptied,
                "Moving the empty tool home must not add more liquid")
        }
    }

    @Test func splitSodaPoursNeverUseTheMeasureOrPourMoreAfterTheStreamEnds() throws {
        let board = try storyboard("mojito")
        var sodaQuantity = 0.0
        for (beat, action) in board.beats.map(\.action).enumerated() {
            guard case .pour(let ingredient, let portion, false) = action else { continue }
            let quantity = board.ingredients[ingredient].millilitres * portion
            sodaQuantity += quantity
            let initial = frame(board, beat: beat, progress: 0).liquids[ingredient]
            #expect(frame(board, beat: beat, progress: 0.29).liquids[ingredient] == initial)
            let halfway = frame(board, beat: beat, progress: 0.54).liquids[ingredient]
            #expect(near(halfway.source, initial.source - quantity / 2))
            #expect(near(halfway.serving, initial.serving + quantity / 2))
            #expect(halfway.measure == 0 && halfway.mixing == 0)
            let ended = frame(board, beat: beat, progress: MixingStoryboard.directPour.upperBound).liquids[ingredient]
            #expect(near(ended.serving, initial.serving + quantity))
            #expect(frame(board, beat: beat, progress: 0.99).liquids[ingredient] == ended)
        }
        let soda = try #require(
            board.beats.first { if case .pour(_, _, false) = $0.action { true } else { false } }?.action.ingredient)
        #expect(near(sodaQuantity, board.ingredients[soda].millilitres))
    }

    @Test func unsealingMovesNoLiquidAndStrainingTransfersEveryIngredientProportionally() throws {
        let board = try storyboard("daiquiri", adjusted: true)
        let shake = try #require(board.beats.firstIndex { $0.action == .shake })
        let unseal = try #require(board.beats.firstIndex { $0.action == .unseal })
        let strain = try #require(board.beats.firstIndex { $0.action == .strain })
        #expect(shake < unseal && unseal < strain)
        #expect(board.beats[unseal].step == 2 && board.beats[strain].step == 2)
        let beforeOpening = frame(board, beat: unseal, progress: 0)
        #expect(beforeOpening.sealed == 1 && frame(board, beat: unseal, progress: 0.08).sealed == 1)
        #expect(
            near(
                frame(
                    board, beat: unseal,
                    progress: (MixingStoryboard.unsealLift.lowerBound + MixingStoryboard.unsealLift.upperBound) / 2
                ).sealed, 0.5))
        #expect(near(frame(board, beat: unseal, progress: MixingStoryboard.unsealLift.upperBound).sealed, 0))
        #expect(frame(board, beat: unseal, progress: 0.99).liquids == beforeOpening.liquids)
        let beforePouring = frame(board, beat: strain, progress: 0.29)
        #expect(beforePouring.sealed == 0 && beforePouring.strained == 0)
        #expect(beforePouring.liquids == beforeOpening.liquids)
        let half = frame(
            board, beat: strain,
            progress: (MixingStoryboard.strainPour.lowerBound + MixingStoryboard.strainPour.upperBound) / 2)
        #expect(half.sealed == 0 && near(half.strained, 0.5))
        for (index, liquid) in half.liquids.enumerated() {
            #expect(near(liquid.mixing, board.ingredients[index].millilitres / 2))
            #expect(near(liquid.serving, board.ingredients[index].millilitres / 2))
        }
        let ended = frame(board, beat: strain, progress: MixingStoryboard.strainPour.upperBound)
        #expect(near(ended.strained, 1) && ended.sealed == 0)
        #expect(frame(board, beat: strain, progress: 0.99).liquids == ended.liquids)
    }

    @Test(arguments: recipes)
    func liquidsStayContinuousAcrossEveryBeatAndArbitrarySeeksReconstructTheSameState(id: String) throws {
        let board = try storyboard(id)
        for beat in 1..<board.beats.count {
            let time = board.start(of: beat)
            let before = board.frame(at: time - 0.000_000_1)
            let after = board.frame(at: time + 0.000_000_1)
            for index in board.ingredients.indices {
                let left = before.liquids[index]
                let right = after.liquids[index]
                #expect(near(left.source, right.source) && near(left.measure, right.measure))
                #expect(near(left.mixing, right.mixing) && near(left.serving, right.serving))
            }
            #expect(near(before.sealed, after.sealed))
            #expect(near(before.strained, after.strained))
        }
        let times = [0.0, board.duration * 0.43, board.duration * 0.76, board.duration]
        let expected = times.map(board.frame)
        for index in times.indices.reversed() {
            _ = board.frame(at: 0)
            _ = board.frame(at: board.duration)
            #expect(board.frame(at: times[index]) == expected[index])
        }
    }

    @Test(arguments: recipes)
    func fourStagesPartitionTheWholeFilmAndSeekToTheirOwnActions(id: String) throws {
        let board = try storyboard(id)
        #expect(board.duration > 12 && board.duration < 35, "Allow a deliberate pour without making the tutorial lengthy")
        #expect(board.stages.map(\.id) == [0, 1, 2, 3])
        #expect(board.stages.first?.start == 0 && board.stages.last?.end == board.duration)
        let actions: [MixingStoryboard.Action]
        switch id {
        case "daiquiri": actions = [.prepare, .seal, .strain, .serve]
        case "negroni": actions = [.prepare, .stir, .garnish, .serve]
        default:
            actions = [.prepare, .muddle, .garnish, .serve]
        }
        for stage in board.stages {
            #expect(!stage.title.isEmpty && stage.end > stage.start)
            #expect(board.stage(at: stage.start) == stage.id)
            #expect(board.stage(at: stage.end - 0.001) == stage.id, "Reduce Motion displays this stage's ending")
            #expect(board.beats[board.frame(at: stage.start).beat].action == actions[stage.id])
            if stage.id > 0 {
                #expect(board.stages[stage.id - 1].end == stage.start)
                #expect(board.stage(at: stage.start - 0.000_000_1) == stage.id - 1)
            }
        }
        #expect(board.stage(at: -100) == 0 && board.stage(at: .nan) == 0)
        #expect(board.stage(at: board.duration) == 3 && board.stage(at: board.duration + 100) == 3)
    }

    @Test(arguments: recipes)
    func actionToRecipeStepMappingStillMatchesTheRealInstructions(id: String) throws {
        let board = try storyboard(id)
        let steps: [Int?]
        switch id {
        case "daiquiri": steps = [nil, 0, 0, 0, 0, 1, 1, 2, 2, nil]
        case "negroni": steps = [nil, 0, 1, 1, 1, 2, 3, nil]
        default: steps = [nil, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, nil]
        }
        #expect(board.beats.map(\.step) == steps)
        for step in Set(steps.compactMap { $0 }) {
            let interval = try #require(board.interval(forStep: step))
            #expect(board.beats[board.frame(at: interval.lowerBound).beat].step == step)
            #expect(board.beats[board.frame(at: interval.upperBound).beat].step == step)
        }
    }
}
