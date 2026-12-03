import Catalog
import Engine
import SwiftUI
import Testing

@testable import Ink
@testable import Screens

@MainActor @Suite
struct MixingToolContinuityTests {
    private func board(_ id: String) throws -> MixingStoryboard {
        let catalog = Catalog.shared, recipe = try #require(catalog.recipe(id))
        return try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines, catalog: catalog)).storyboard
    }
    private func pose(_ tool: String, in board: MixingStoryboard, at time: Double) throws -> MixingMotion.Pose {
        try #require(MixingMotion.sample(board, at: time).poses[tool])
    }
    private func bridgeRange(_ board: MixingStoryboard, from index: Int) -> ClosedRange<Double> {
        (board.start(of: index) + board.beats[index].duration * MixingToolContinuity.departure(board.beats[index]))
        ... (board.start(of: index + 1) + board.beats[index + 1].duration * MixingToolContinuity.arrival(board.beats[index + 1]))
    }

    @Test func oolongSpoonStaysInsideAcrossStirGuideAndStirThenReturnsOnce() throws {
        let board = try board("oolong_hai")
        let pour = try #require(board.beats.firstIndex { $0.technique == .alongSpoon })
        #expect(board.beats[pour - 1].action == .stir && board.beats[pour + 1].action == .stir)
        let range = bridgeRange(board, from: pour - 1).lowerBound...bridgeRange(board, from: pour).upperBound
        let geometry = GlassGeometry.make(board.drink.glass).preparation
        for t in stride(from: range.lowerBound, through: range.upperBound, by: 1.0 / 120) {
            let spoon = try pose("spoon", in: board, at: t), glass = try pose("glass", in: board, at: t)
            let rim = glass.point(CGPoint(x: geometry.rim.center.x - 50, y: geometry.rim.center.y - 134))
            #expect(spoon.y > rim.y + 20 && spoon.y < glass.y)
            #expect(abs(spoon.x - glass.x) < geometry.rim.rx * glass.scale * 0.7)
            #expect(spoon.opacity == 1)
        }
        let home = try pose("spoon", in: board, at: 0)
        let end = board.start(of: pour + 1) + board.beats[pour + 1].duration
        let returned = try pose("spoon", in: board, at: end)
        #expect(abs(returned.x - home.x) < 0.00001 && abs(returned.y - home.y) < 0.00001)
        // Reversing the scrub order must not depend on whether the preceding step played.
        let time = board.start(of: pour)
        let direct = MixingMotion.sample(board, at: time)
        _ = MixingMotion.sample(board, at: end)
        #expect(MixingMotion.sample(board, at: time) == direct)
    }

    @Test func b52KeepsItsSpoonBetweenLayersWithoutChangingTheFlow() throws {
        let board = try board("b52")
        let index = try #require(board.beats.indices.first {
            MixingToolContinuity.connects(.spoon, in: board, from: $0, to: $0 + 1)
        })
        let home = try pose("spoon", in: board, at: 0), range = bridgeRange(board, from: index)
        for time in stride(from: range.lowerBound, through: range.upperBound, by: 0.01) {
            let spoon = try pose("spoon", in: board, at: time)
            #expect(abs(spoon.x - home.x) > 80)
            #expect(spoon.opacity == 1)
            for stream in MixingMotion.sample(board, at: time).streams { #expect(stream.from.y < stream.to.y) }
        }
    }

    @Test func everyCatalogHandoffHasContinuousPositionAndVelocity() throws {
        var counts: [MixingToolContinuity.Tool: Int] = [:]
        for recipe in Catalog.shared.recipes {
            let board = try board(recipe.id)
            for tool in MixingToolContinuity.Tool.allCases {
                for index in board.beats.indices where MixingToolContinuity.connects(tool, in: board, from: index, to: index + 1) {
                    counts[tool, default: 0] += 1
                    let boundary = board.start(of: index + 1), h = 0.0001
                    let a = try pose(tool.rawValue, in: board, at: boundary - h)
                    let b = try pose(tool.rawValue, in: board, at: boundary)
                    let c = try pose(tool.rawValue, in: board, at: boundary + h)
                    #expect(hypot(c.x - a.x, c.y - a.y) < 0.05, "\(recipe.id): \(tool) jumps")
                    let dv = hypot(c.x - 2 * b.x + a.x, c.y - 2 * b.y + a.y) / h
                    #expect(dv < 0.2, "\(recipe.id): \(tool) changes velocity at the boundary")
                    #expect(abs(c.rotation - 2 * b.rotation + a.rotation) / h < 0.2)
                }
            }
        }
        #expect(counts[.spoon, default: 0] >= 14)
        #expect(counts[.jigger, default: 0] > 600)
    }

    @Test func repeatedMuddlingAndWhiskingUseTheSameHandoffPolicy() throws {
        let reference = try board("oolong_hai")
        for (tool, action) in [(MixingToolContinuity.Tool.muddler, MixingStoryboard.Action.muddle), (.whisk, .whisk)] {
            let beats: [MixingStoryboard.Beat] = [
                .init(.prepare, duration: 0.7, step: nil, caption: ""),
                .init(action, duration: 2.4, step: 0, caption: "", target: .mixing),
                .init(action, duration: 2.4, step: 1, caption: "", target: .mixing),
                .init(.serve, duration: 1.6, step: nil, caption: "")]
            let board = MixingStoryboard(ingredients: reference.ingredients, beats: beats, drink: reference.drink,
                shaken: false, vessel: .bowl)
            #expect(MixingToolContinuity.connects(tool, in: board, from: 1, to: 2))
            let home = try pose(tool.rawValue, in: board, at: 0), range = bridgeRange(board, from: 1)
            for t in stride(from: range.lowerBound, through: range.upperBound, by: 0.01) {
                let current = try pose(tool.rawValue, in: board, at: t)
                #expect(hypot(current.x - home.x, current.y - home.y) > 40)
                #expect(abs(current.x - MixingStage.workingVessel.x) < 10)
            }
            let returned = try pose(tool.rawValue, in: board, at: board.start(of: 3))
            #expect(hypot(returned.x - home.x, returned.y - home.y) < 0.00001)
        }
    }

    @Test func vesselChangesAndReloadingBreakToolRuns() throws {
        let reference = try board("oolong_hai")
        let beats: [MixingStoryboard.Beat] = [
            .init(.stir, duration: 2.4, step: 0, caption: "", target: .mixing),
            .init(.stir, duration: 2.4, step: 1, caption: "", target: .serving),
            .init(.ice, duration: 3.2, step: 1, caption: "", target: .serving),
            .init(.stir, duration: 2.4, step: 1, caption: "", target: .serving),
            .init(.prep(.discardMeltwater), duration: 3.8, step: 1, caption: "", target: .serving),
            .init(.stir, duration: 2.4, step: 2, caption: "", target: .serving)]
        let board = MixingStoryboard(ingredients: reference.ingredients, beats: beats, drink: reference.drink,
            shaken: false, vessel: .mixingGlass)
        for i in beats.indices {
            #expect(!MixingToolContinuity.connects(.spoon, in: board, from: i, to: i + 1))
        }
        #expect(!MixingToolContinuity.connects(.spoon, in: board, from: 1, to: 3))
        #expect(!MixingToolContinuity.uses(.jigger, in: beats[2]))
        let home = try pose("spoon", in: board, at: 0)
        for boundary in [1, 2, 3, 4, 5] {
            let current = try pose("spoon", in: board, at: board.start(of: boundary))
            #expect(abs(current.x - home.x) < 0.00001)
        }
    }
}
