import Catalog
import CoreGraphics
import Engine
import Foundation
import Ink
import Testing

@testable import Screens

struct MixingCatalogTests {
    private let catalog = Catalog.shared
    private func plan(_ id: String) throws -> MixingStoryboard {
        let recipe = try #require(catalog.recipe(id))
        return try #require(
            MixingPlan(
                recipe: recipe, lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines, catalog: catalog
            )
        ).storyboard
    }

    @Test func everyBundledRecipeHasAValidCurrentScoreAndCompleteIngredientLedger() throws {
        #expect(PreparationProgram.bundled.count == catalog.recipes.count)
        for recipe in catalog.recipes {
            let score = try #require(PreparationProgram.bundled[recipe.id])
            #expect(score.signature == PreparationProgram.signature(for: recipe), "Stale score: \(recipe.id)")
            let board = try plan(recipe.id)
            #expect(
                board.duration.isFinite && board.duration > 2 && board.duration < 90, "\(recipe.id): \(board.duration)")
            let finish = board.frame(at: board.duration)
            for i in board.ingredients.indices {
                let ingredient = board.ingredients[i]
                let liquid = finish.liquids[i]
                #expect(
                    abs(
                        liquid.source + liquid.measure + liquid.mixing + liquid.serving + liquid.sidecar
                            + liquid.discarded - ingredient.millilitres) < 0.000001, "\(recipe.id), \(i)")
                #expect(
                    liquid.source < 0.000001 && liquid.measure < 0.000001 && liquid.mixing < 0.000001,
                    "Ingredient not served: \(recipe.id), \(i)")
                #expect(finish.additions[i] > 0.999, "Solid/liquid omitted: \(recipe.id), \(i)")
            }
        }
    }

    @Test func fullCatalogGeometryAndTransferAmountsStayFinite() throws {
        for recipe in catalog.recipes {
            let board = try plan(recipe.id)
            for t in stride(from: 0.0, through: board.duration, by: 0.31) {
                let frame = board.frame(at: t)
                let motion = MixingMotion.sample(board, at: t)
                for liquid in frame.liquids {
                    #expect(
                        [
                            liquid.source, liquid.measure, liquid.mixing, liquid.serving, liquid.sidecar,
                            liquid.discarded,
                        ].allSatisfy { $0.isFinite && $0 >= -0.000001 }, "\(recipe.id), \(t)")
                }
                #expect(
                    motion.poses.values.allSatisfy {
                        [$0.x, $0.y, $0.rotation, $0.scale, $0.opacity].allSatisfy(\.isFinite)
                    }, "\(recipe.id), \(t)")
                #expect(motion.streams.allSatisfy { $0.from.y <= $0.to.y }, "A stream flows uphill: \(recipe.id), \(t)")
            }
        }
    }

    @Test func catalogActionBoundariesHaveNoVisiblePoseTeleports() throws {
        var failures: [String] = []
        for recipe in catalog.recipes {
            let board = try plan(recipe.id)
            for index in board.beats.indices.dropFirst() {
                let t = board.start(of: index)
                let a = MixingMotion.sample(board, at: t - 0.00001)
                let b = MixingMotion.sample(board, at: t + 0.00001)
                for (key, p) in a.poses {
                    guard let q = b.poses[key], p.opacity > 0.05, q.opacity > 0.05 else { continue }
                    let distance = hypot(p.x - q.x, p.y - q.y) + abs(p.rotation - q.rotation)
                    if distance > 0.1 { failures.append("\(recipe.id) beat \(index) \(key): \(distance)") }
                }
            }
        }
        #expect(failures.count == 0, "\(failures.count) discontinuities: \(failures.prefix(30).joined(separator:"; "))")
    }

    @Test func carbonatedToppersAndSidecarAreNeverShaken() throws {
        for id in ["french_75", "gin_fizz", "tom_collins", "porn_star_martini", "pisco_sour", "penicillin"] {
            let board = try plan(id)
            let strain = try #require(board.beats.firstIndex { $0.action == .strain })
            let recipe = try #require(catalog.recipe(id))
            for (i, item) in recipe.items.enumerated()
            where ["soda_water", "sparkling_wine", "champagne", "islay_scotch"].contains(item.ingredient.rawValue) {
                let addition = try #require(board.beats.firstIndex { $0.action.ingredient == i })
                #expect(addition > strain, "\(id), \(item.ingredient)")
                #expect(board.target(for: board.beats[addition]) != .mixing)
            }
        }
        let side = try plan("porn_star_martini")
        #expect(side.hasSidecar && side.frame(at: side.duration).liquids.contains { $0.sidecar > 0 })
    }

    @Test func methodsUseDistinctEquipmentAndDryShakeHasNoIce() throws {
        #expect(try plan("manhattan").vessel == .mixingGlass)
        #expect(try plan("pina_colada").vessel == .blender)
        #expect(try plan("mulled_wine").vessel == .saucepan)
        #expect(try plan("dalgona_coffee").vessel == .bowl)
        #expect(try plan("b52").vessel == .serving)
        let pisco = try plan("pisco_sour")
        let firstShake = try #require(pisco.beats.firstIndex { $0.action == .shake })
        #expect(pisco.frame(at: pisco.start(of: firstShake) + 1).mixingIce == 0)
        let shakes = pisco.beats.filter { $0.action == .shake }
        #expect(shakes.count == 2)
        let lastShake = try #require(pisco.beats.lastIndex { $0.action == .shake })
        let second = MixingMotion.sample(pisco, at: pisco.start(of: lastShake) + 1)
        #expect(second.focus > 0.9 && second.poses["shaker"]!.opacity > 0.9)
    }
    @Test func repeatedIngredientsAndFreshBlenderIceBelongToTheirOwnEvent() throws {
        let board = try plan("lemon_mint")
        let sugar = try #require(board.ingredients.firstIndex { $0.identity == "sugar" })
        let secondSugar = try #require(board.beats.indices.filter { board.beats[$0].action == .add(sugar) }.last)
        let sugarMotion = MixingMotion.sample(
            board, at: board.start(of: secondSugar) + board.beats[secondSugar].duration * 0.55)
        #expect(sugarMotion.solids.contains { $0.introducedAt == secondSugar && $0.pose.opacity > 0.5 && !$0.landed })
        let freshIce = try #require(board.beats.lastIndex { $0.action == .ice })
        let loaded = MixingMotion.sample(board, at: board.start(of: freshIce) + board.beats[freshIce].duration * 0.99)
        #expect(loaded.ice.filter { $0.target == "shaker" }.allSatisfy { $0.pose.opacity > 0.9 })
        let blended = try #require(board.beats.lastIndex { $0.action == .blend })
        let smooth = MixingMotion.sample(board, at: board.start(of: blended) + board.beats[blended].duration * 0.95)
        #expect(smooth.ice.filter { $0.target == "shaker" }.allSatisfy { $0.pose.opacity < 0.01 })
    }

    @Test func jarLeavesItsStationaryMotorAndClosesBeforeBlending() throws {
        let board = try plan("pina_colada")
        let blend = try #require(board.beats.firstIndex { $0.action == .blend })
        let motor = MixingMotion.sample(board, at: 0).poses["appliance"]!
        let running = MixingMotion.sample(board, at: board.start(of: blend) + board.beats[blend].duration * 0.4)
        let mouth = running.poses["shaker"]!.point(CGPoint(x: 0, y: -85))
        #expect(hypot(running.poses["blender.lid"]!.x - mouth.x, running.poses["blender.lid"]!.y - mouth.y) < 0.001)
        let pour = try #require(board.beats.firstIndex { $0.action == .dump })
        let pouring = MixingMotion.sample(board, at: board.start(of: pour) + board.beats[pour].duration * 0.6)
        #expect(pouring.poses["appliance"] == motor)
        #expect(abs(pouring.poses["shaker"]!.rotation) > 80)
    }

    @Test func cookedMilkTransfersIntoANewVesselWithoutTakingTheSpicesAlong() throws {
        let board = try plan("coquito")
        let transfer = try #require(board.beats.firstIndex { $0.action == .decant(.blender) })
        #expect(board.vessel(at: 0) == .saucepan)
        #expect(board.vessel(at: board.start(of: transfer) + board.beats[transfer].duration) == .blender)
        let midpoint = MixingMotion.sample(board, at: board.start(of: transfer) + board.beats[transfer].duration * 0.5)
        #expect(midpoint.poses["decant.receiver"]!.opacity > 0.9)
        #expect(midpoint.streams.contains { $0.target == "decant.receiver" })
        let afterwards = MixingMotion.sample(board, at: board.start(of: transfer + 1) + 0.1)
        #expect(
            afterwards.solids.filter { ($0.introducedAt ?? Int.max) < transfer }.allSatisfy { $0.pose.opacity < 0.01 })
    }

    @Test func foamBittersAreDiscreteDropsAndSidecarsReachTheFrontTogether() throws {
        let sour = try plan("pisco_sour")
        let dose = try #require(
            sour.beats.firstIndex {
                if case .dose = $0.action { return true }
                return false
            })
        let finished = MixingMotion.sample(sour, at: sour.start(of: dose) + sour.beats[dose].duration)
        #expect(finished.drops.filter { $0.landed && $0.pose.opacity > 0.5 }.count == 3)
        #expect(
            !sour.beats.contains {
                if case .float = $0.action { return true }
                return false
            })
        let pickle = try plan("pickleback")
        let both = MixingMotion.sample(pickle, at: pickle.duration)
        #expect(pickle.hasSidecar)
        #expect(both.poses["glass"]!.y == both.poses["sidecar"]!.y)
        #expect(both.poses["glass"]!.scale == both.poses["sidecar"]!.scale)
    }

}
