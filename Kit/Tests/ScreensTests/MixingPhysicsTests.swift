import Catalog
import Engine
import SwiftUI
import Testing

@testable import Ink
@testable import Screens

struct MixingPhysicsTests {
    private func board(_ id: String) throws -> MixingStoryboard {
        let catalog = Catalog.shared, recipe = try #require(Catalog.shared.recipe(id))
        return try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines, catalog: catalog)).storyboard
    }

    private func fill(_ board: MixingStoryboard, at time: Double, motion: MixingMotion.Snapshot) throws -> (base: Double, actual: Double) {
        let frame = board.frame(at: time), shape = MixingVesselGeometry(vessel: board.vessel(at: time))
        let amount = frame.liquids.reduce(0) { $0 + $1.mixing }
        let total = max(1, board.frame(at: board.duration).liquids.reduce(0) { $0 + $1.serving })
        let base = amount / max(210, total / 0.64)
        return (base, MixingIceDisplacement.fraction(base: base, maximum: frame.mixingIce * 0.11 * min(amount / 12, 1),
            polygon: shape.polygon, vessel: try #require(motion.poses["shaker"]), ice: motion.ice))
    }

    @Test func gibsonIceRaisesTheSurfaceOnlyAfterVisibleContact() throws {
        let board = try board("gibson"), event = try #require(board.beats.firstIndex { $0.action == .ice })
        let start = board.start(of: event), duration = board.beats[event].duration
        let shape = MixingVesselGeometry(vessel: board.vessel(at: start))
        var airborneFrames = 0, immersedFrames = 0
        for p in stride(from: 0.0, through: 1.0, by: 0.005) {
            let time = start + duration * p, motion = MixingMotion.sample(board, at: time)
            let vessel = try #require(motion.poses["shaker"]), contents = try fill(board, at: time, motion: motion)
            let level = vessel.y + MixingLiquidSurface(polygon: shape.polygon, angle: 0, fraction: contents.base).level
            let touches = motion.ice.contains { particle in
                guard particle.target == "shaker" else { return false }
                let r = particle.size / 2
                let corners = [CGPoint(x: -r, y: -r), CGPoint(x: r, y: -r), CGPoint(x: r, y: r), CGPoint(x: -r, y: r)]
                    .map { particle.pose.point($0) }
                return corners.contains { $0.y >= level && abs($0.x - vessel.x) < shape.halfWidth - 2 }
            }
            if !touches {
                #expect(abs(contents.actual - contents.base) < 0.000001, "No liquid rise before a cube reaches the water")
                airborneFrames += 1
            } else if contents.actual > contents.base + 0.001 { immersedFrames += 1 }
            if p < 0.56 { #expect(contents.actual == contents.base, "Loading and carrying the scoop displace nothing") }
        }
        #expect(airborneFrames > 100 && immersedFrames > 10)
        let end = start + duration, contents = try fill(board, at: end, motion: MixingMotion.sample(board, at: end))
        #expect(contents.actual > contents.base + 0.04)
    }

    @Test func partialIceImmersionRaisesWaterGraduallyAndEmptyVesselsStayEmpty() {
        let shape = MixingVesselGeometry(vessel: .mixingGlass), vessel = MixingMotion.Pose(0, 0)
        let level = MixingLiquidSurface(polygon: shape.polygon, angle: 0, fraction: 0.4).level
        func fraction(_ bottom: Double, base: Double = 0.4) -> Double {
            let cube = MixingMotion.Particle(id: 0, pose: .init(0, bottom - 11.5), size: 23, landed: false, target: "shaker")
            return MixingIceDisplacement.fraction(base: base, maximum: 0.11,
                polygon: shape.polygon, vessel: vessel, ice: [cube])
        }
        #expect(fraction(level - 0.5) == 0.4)
        #expect(fraction(level + 0.5) > 0.4 && fraction(level + 0.5) < 0.405)
        #expect(fraction(level + 23) > 0.42)
        #expect(fraction(level + 23, base: 0) == 0)
    }

    @Test func strainingStartsAtTheWetLipWhileTheVesselIsStillMoving() throws {
        for id in ["gibson", "daiquiri", "manhattan"] {
            let board = try board(id), event = try #require(board.beats.firstIndex { $0.action == .strain })
            let start = board.start(of: event), duration = board.beats[event].duration
            let shape = MixingVesselGeometry(vessel: board.vessel(at: start))
            for p in [0.32, 0.35, 0.38, 0.385] {
                let time = start + duration * p, motion = MixingMotion.sample(board, at: time)
                let vessel = try #require(motion.poses["shaker"]), contents = try fill(board, at: time, motion: motion)
                let level = vessel.y + MixingLiquidSurface(polygon: shape.polygon, angle: vessel.rotation, fraction: contents.actual).level
                let lip = vessel.point(shape.outlet)
                if p < 0.38 {
                    #expect(level >= lip.y - 2, "\(id): do not tilt past the wet lip before flow starts")
                } else if p == 0.38 {
                    #expect(abs(level - lip.y) < 4, "\(id): flow must start at the liquid's actual spill angle")
                } else {
                    #expect(motion.streams.contains { $0.source == "shaker" })
                }
            }
            let a = try #require(MixingMotion.sample(board, at: start + duration * 0.39).poses["shaker"])
            let b = try #require(MixingMotion.sample(board, at: start + duration * 0.44).poses["shaker"])
            #expect(abs(a.rotation - b.rotation) > 2)
            #expect(hypot(a.point(shape.outlet).x - b.point(shape.outlet).x, a.point(shape.outlet).y - b.point(shape.outlet).y) > 2, "Continue approaching and turning during the stream")
        }
    }

    @Test func bottlePerspectiveGrowsAndReturnsWithoutScaleJumps() throws {
        let board = try board("gibson")
        for (index, beat) in board.beats.enumerated() {
            guard case .pour(let ingredient, _, _) = beat.action else { continue }
            var previous = MixingStage.shelfScale, peak = previous
            for p in stride(from: 0.0, through: 1.0, by: 0.001) {
                let pose = try #require(MixingMotion.sample(board, at: board.start(of: index) + beat.duration * p).poses["bottle.\(ingredient)"])
                #expect(abs(pose.scale - previous) / (MixingStage.heldScale - MixingStage.shelfScale) < 0.012)
                #expect(pose.scale >= MixingStage.shelfScale && pose.scale <= MixingStage.heldScale + 0.000001)
                previous = pose.scale; peak = max(peak, previous)
            }
            #expect(peak / MixingStage.shelfScale > 1.8)
            #expect(abs(previous - MixingStage.shelfScale) < 0.000001)
        }
    }
}
