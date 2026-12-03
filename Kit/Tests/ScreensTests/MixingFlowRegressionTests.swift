import Catalog
import Engine
import SwiftUI
import Testing

@testable import Ink
@testable import Screens

@MainActor @Suite
struct MixingFlowRegressionTests {
    private func board(_ id: String) throws -> MixingStoryboard {
        let catalog = Catalog.shared, recipe = try #require(catalog.recipe(id))
        return try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines, catalog: catalog)).storyboard
    }

    @Test func tiltedBottlesPourFromTheLowestPointOnTheMouth() throws {
        for vessel: VesselShape in [.tallBottle, .roundBottle, .squareBottle, .slimBottle, .wineBottle, .smallBottle, .syrupBottle] {
            let parts = BottleRenderer.parts(for: vessel), lip = try #require(parts.openLip)
            for angle in stride(from: -125.0, through: 125.0, by: 5) {
                let pose = MixingMotion.Pose(150, 190, rotation: angle, scale: 1.7)
                let outlet = MixingMotion.bottlePourOutlet(vessel, at: pose)
                let sampledBottom = (0..<360).map { degree in
                    let a = Double(degree) * .pi / 180
                    return pose.point(CGPoint(x: lip.midX - parts.outlet.x + lip.width / 2 * cos(a),
                                              y: lip.midY - parts.outlet.y + lip.height / 2 * sin(a))).y
                }.max()!
                #expect(abs(outlet.y - sampledBottom) < 0.001)
                #expect(outlet.y > pose.y + 1)
            }
        }
    }

    @Test func shadowStaysOnCounterWhileGlassLiftsAndTurns() throws {
        let board = try board("oolong_hai")
        let event = try #require(board.beats.firstIndex { $0.action == .prep(.discardMeltwater) })
        var lifted = false
        for p in stride(from: 0.0, through: 1.0, by: 0.01) {
            let frame = MixingMotion.sample(board, at: board.start(of: event) + board.beats[event].duration * p)
            let glass = try #require(frame.poses["glass"]), shadow = try #require(frame.poses["glass.shadow"])
            #expect(shadow.y == MixingStage.standing)
            #expect(shadow.rotation == 0)
            if abs(glass.rotation) > 60 { #expect(shadow.opacity == 0); lifted = true }
        }
        #expect(lifted)
    }

    @Test func meltwaterDrainIsClearGradualAndFinishesBeforeReturn() throws {
        let board = try board("oolong_hai")
        let event = try #require(board.beats.firstIndex { $0.action == .prep(.discardMeltwater) })
        let start = board.start(of: event), duration = board.beats[event].duration
        #expect(duration >= 3.5)
        #expect(MixingMeltwater.fraction(board, at: start) > 0.05)
        let water = RGB(hex: MixingMeltwater.color)
        #expect(water.b >= water.r && water.g > 0.8)
        var previous = MixingMotion.sample(board, at: start).poses["glass"]!
        var amount = MixingMeltwater.fraction(board, at: start)
        var flowing = 0
        for tick in 1...Int(duration * 120) {
            let time = start + Double(tick) / 120
            let frame = MixingMotion.sample(board, at: time), glass = try #require(frame.poses["glass"])
            #expect(abs(glass.rotation - previous.rotation) * 120 < 260, "No sudden wrist flick")
            let nextAmount = MixingMeltwater.fraction(board, at: time)
            #expect(nextAmount <= amount + 0.000001)
            for stream in frame.streams where stream.target == "rinseBowl" {
                #expect(stream.ingredient == nil)
                #expect(glass.rotation < -95)
                #expect(stream.to.y > stream.from.y)
                #expect(abs(stream.from.x - stream.to.x) < 4)
                flowing += 1
            }
            previous = glass; amount = nextAmount
        }
        #expect(flowing > 100)
        #expect(amount == 0)
        #expect(abs(previous.rotation) < 0.01)
        let served = try #require(MixingMotion.sample(board, at: board.duration).poses["glass"])
        #expect(abs(served.x - 180) < 0.001, "Draining must not override the later serving motion")
    }

    @Test func guidedPourEntersThroughRimAndFollowsShaft() throws {
        let board = try board("oolong_hai")
        let event = try #require(board.beats.firstIndex { $0.technique == .alongSpoon })
        let geometry = GlassGeometry.make(board.drink.glass).preparation
        #expect(board.beats[event].duration >= 3)
        var flowing = 0
        for p in stride(from: 0.31, through: 0.77, by: 0.01) {
            let frame = MixingMotion.sample(board, at: board.start(of: event) + board.beats[event].duration * p)
            let glass = try #require(frame.poses["glass"]), spoon = try #require(frame.poses["spoon"])
            let rim = glass.point(CGPoint(x: 0, y: geometry.rim.center.y - 134))
            let jet = try #require(frame.streams.first { $0.guided })
            #expect(jet.from.y < rim.y)
            #expect(jet.to.y > rim.y)
            #expect(abs(jet.to.x - spoon.x) < 0.001)
            // Every submerged segment must be inside the real tapered bowl, with room for steel.
            for t in stride(from: 0.0, through: 1.0, by: 0.05) {
                let point = MixingLiquidJet(stream: jet, end: jet.to, viscosity: 1).point(t)
                let local = CGPoint(x: (point.x - glass.x) / glass.scale + 50,
                                    y: (point.y - glass.y) / glass.scale + 134)
                if local.y >= geometry.rim.center.y, let width = geometry.width(at: local.y) {
                    #expect(local.x > width.0 + 2 && local.x < width.1 - 2)
                }
                let cross = (point.x - spoon.x) * cos(spoon.rotation * .pi / 180)
                    + (point.y - spoon.y) * sin(spoon.rotation * .pi / 180)
                #expect(abs(cross) < 0.001, "Guided liquid must remain on the rod")
            }
            for stream in frame.streams { #expect(stream.to.y > stream.from.y) }
            flowing += 1
        }
        #expect(flowing > 30)
    }

    @Test func scoopTravelsContinuouslyThroughBothFormerWaypoints() throws {
        // Cover a receiver on either side, including ice delivered into a mixing vessel.
        for id in ["oolong_hai", "negroni", "new_york_sour", "daiquiri"] {
            let board = try board(id)
            for event in board.beats.indices where board.beats[event].action == .ice {
                let start = board.start(of: event), duration = board.beats[event].duration
                func position(_ phase: Double) throws -> CGPoint {
                    try #require(MixingMotion.sample(board, at: start + duration * phase).poses["scoop"]).point()
                }
                // Exclude intentional acceleration, pouring and arrival; no intermediate stop.
                for range in [0.25...0.41, 0.79...0.95] {
                    for p in stride(from: range.lowerBound, through: range.upperBound, by: 0.002) {
                        let left = try position(p - 0.0001), right = try position(p + 0.0001)
                        let speed = hypot(right.x - left.x, right.y - left.y) / (duration * 0.0002)
                        #expect(speed > 30, "\(id): scoop stalls at \(p)")
                        #expect(range.lowerBound < 0.5 ? right.x > left.x : right.x < left.x,
                            "The flight must not reverse at a waypoint")
                    }
                }
                // Tangents must also join without an abrupt change at the old segment boundaries.
                for p in [0.32, 0.79, 0.83, 0.88, 0.93, 0.95] {
                    let a = try position(p - 0.0001), b = try position(p), c = try position(p + 0.0001)
                    let dv = hypot((c.x - b.x) - (b.x - a.x), (c.y - b.y) - (b.y - a.y))
                        / (duration * 0.0001)
                    #expect(dv < 2, "\(id): velocity discontinuity at \(p)")
                }
            }
        }
    }

    @Test func scoopHasTimeToRecoverWithoutChangingItsLoad() throws {
        let board = try board("oolong_hai")
        let event = try #require(board.beats.firstIndex { $0.action == .ice })
        #expect(board.beats[event].duration * (1 - 0.74) >= 0.8)
        let start = board.start(of: event), duration = board.beats[event].duration
        let end = MixingMotion.sample(board, at: start + duration - 0.00001)
        #expect(end.ice.count == MixingServingIce.crystals(for: board.drink).count)
        #expect(end.ice.allSatisfy { $0.landed })
        let scoop = try #require(end.poses["scoop"])
        #expect(hypot(scoop.x - MixingStage.scoopRest.x, scoop.y - MixingStage.scoopRest.y) < 0.001)
    }
}
