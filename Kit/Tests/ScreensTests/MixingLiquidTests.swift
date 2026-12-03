import Catalog
import Engine
import Foundation
import Testing
@testable import Ink
@testable import Screens

struct MixingLiquidTests {
    private func board(_ id: String) throws -> MixingStoryboard {
        let catalog = Catalog.shared, recipe = try #require(Catalog.shared.recipe(id))
        return try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines, catalog: catalog)).storyboard
    }
    @Test func invertedJiggerNeverShowsAFullColouredOpening() throws {
        for amount in [0.001, 0.02, 0.1, 0.75, 1.0] {
            for angle in stride(from: 95.0, through: 180.0, by: 0.5) {
                #expect(MixingJigger.surfaceVisibility(amount: amount, angle: angle) == 0)
                #expect(MixingJigger.surfaceVisibility(amount: amount, angle: -angle) == 0)
            }
        }
        let board = try board("oolong_hai")
        var invertedFlowFrames = 0
        for (index, beat) in board.beats.enumerated() {
            guard case .pour(_, _, true) = beat.action else { continue }
            var previous = 1.0
            for p in stride(from: 0.56, through: 0.78, by: 0.001) {
                let time = board.start(of: index) + beat.duration * p
                let motion = MixingMotion.sample(board, at: time)
                let angle = try #require(motion.poses["jigger"]).rotation
                let amount = board.frame(at: time).liquids.reduce(0) { $0 + $1.measure } / MixingJigger.capacity(board)
                let visibility = MixingJigger.surfaceVisibility(amount: amount, angle: angle)
                #expect(visibility <= previous + 0.000001, "The visible pool must not flash back during inversion")
                #expect(abs(visibility - previous) < 0.08, "No single-frame appearance or disappearance")
                if angle >= 95, motion.streams.contains(where: { $0.source == "jigger" }) {
                    #expect(visibility == 0)
                    invertedFlowFrames += 1
                }
                previous = visibility
            }
        }
        #expect(invertedFlowFrames > 20, "The outlet keeps draining after the pool is hidden by the steel")
    }

    @Test func jiggerPoolFadesSmoothlyWithTheLastDrops() {
        #expect(MixingJigger.surfaceVisibility(amount: 0.75, angle: 0) == 1)
        #expect(MixingJigger.surfaceVisibility(amount: 0, angle: 0) == 0)
        var previous = 0.0
        for amount in stride(from: 0.0, through: 0.1, by: 0.0001) {
            let current = MixingJigger.surfaceVisibility(amount: amount, angle: 0)
            #expect(current >= previous && current - previous < 0.003)
            previous = current
        }
        for boundary in [55.0, 95.0] {
            let a = MixingJigger.surfaceVisibility(amount: 0.5, angle: boundary - 0.001)
            let b = MixingJigger.surfaceVisibility(amount: 0.5, angle: boundary + 0.001)
            #expect(abs(a - b) < 0.000001)
        }
    }

    @Test func lessLiquidNeedsMoreTiltToReachTheLip() {
        var previous = -1.0
        for fraction in stride(from: 0.94, through: 0.04, by: -0.05) {
            let angle = MixingJigger.tilt(remaining: fraction)
            #expect(angle > previous)
            #expect(abs(MixingJigger.retained(at: angle) - fraction) < 0.0002)
            previous = angle
        }
        #expect(MixingJigger.retained(at: MixingJigger.tilt(remaining: 0)) < 0.00001)
        #expect(MixingJigger.tilt(remaining: 0) < 90, "The tapered cup drains before a cylindrical vessel")
    }
    @Test func measureDrainsWhileTurningAndKeepsItsLipAboveTheReceiver() throws {
        for id in ["daiquiri", "negroni", "dry_martini", "mojito"] {
            let board = try board(id)
            for (i, beat) in board.beats.enumerated() {
                guard case .pour(let ingredient, _, true) = beat.action else { continue }
                var previous = 0.0
                var lip: CGPoint?
                for fraction in [0.05, 0.25, 0.5, 0.75, 0.95] {
                    let window = MixingStoryboard.measuredEmpty
                    let p = window.lowerBound + (window.upperBound - window.lowerBound) * fraction
                    let time = board.start(of: i) + beat.duration * p
                    let state = MixingMotion.sample(board, at: time)
                    let measure = try #require(state.poses["jigger"])
                    let stream = try #require(state.streams.first { $0.source == "jigger" })
                    let remaining = board.frame(at: time).liquids[ingredient].measure / MixingJigger.capacity(board) * 0.94
                    #expect(measure.rotation >= previous)
                    // The continuous wrist roll drives liquid out dynamically after reaching
                    // the initial spill threshold; it never turns too little to release the liquid.
                    #expect(MixingJigger.retained(at: measure.rotation) <= remaining + 0.002)
                    #expect(stream.to.y - stream.from.y >= 23 && stream.to.y - stream.from.y < 80)
                    if let lip {
                        #expect(abs(stream.from.x - lip.x) < 0.001)
                        #expect(stream.from.y >= lip.y - 0.001, "Approach the receiving mouth as the measure tips")
                    }
                    lip = stream.from; previous = measure.rotation
                }
            }
        }
    }
    @Test func consecutiveMeasuresWaitStillInsteadOfHoppingInPlace() throws {
        let board = try board("cosmopolitan")
        for index in board.beats.indices.dropFirst() {
            guard case .pour(_, _, true) = board.beats[index].action,
                  case .pour(_, _, true) = board.beats[index - 1].action else { continue }
            let start = board.start(of: index)
            let initial = try #require(MixingMotion.sample(board, at: start).poses["jigger"])
            for p in stride(from: 0.02, through: 0.18, by: 0.02) {
                let pose = try #require(MixingMotion.sample(board, at: start + board.beats[index].duration * p).poses["jigger"])
                #expect(hypot(pose.x - initial.x, pose.y - initial.y) < 0.01,
                        "An already-positioned measure must not take an empty arc into the same position")
            }
        }
    }

    @Test func drainedMeasureReturnsWithoutAnExtraFlick() throws {
        for id in ["cosmopolitan", "dry_martini", "mojito"] {
            let board = try board(id)
            for (index, beat) in board.beats.enumerated() {
                guard case .pour(_, _, true) = beat.action else { continue }
                let start = board.start(of: index)
                var previous = try #require(MixingMotion.sample(board, at: start + beat.duration * MixingJigger.recoveryStart).poses["jigger"])
                for p in stride(from: MixingJigger.recoveryStart + 0.005, through: 1.0, by: 0.005) {
                    let pose = try #require(MixingMotion.sample(board, at: start + beat.duration * p).poses["jigger"])
                    #expect(pose.rotation <= previous.rotation + 0.01,
                            "Once empty, turn upright once without a second tipping gesture")
                    previous = pose
                }
            }
        }
    }

    @Test func measuredPoursAllowTimeToDrainAndRecoverWithoutSnapping() throws {
        for id in ["gibson", "daiquiri", "mojito", "cosmopolitan"] {
            let board = try board(id)
            for (i, beat) in board.beats.enumerated() {
                guard case .pour(_, _, true) = beat.action else { continue }
                let window = MixingStoryboard.measuredEmpty
                #expect((window.upperBound - window.lowerBound) * beat.duration >= 0.75)
                #expect((MixingJigger.recoveryStart - MixingJigger.drainStart) * beat.duration >= 0.20)
                #expect((MixingJigger.recoveryEnd - MixingJigger.recoveryStart) * beat.duration >= 0.50)
                let start = board.start(of: i)
                let dt = 0.005
                var previous = try #require(MixingMotion.sample(board, at: start).poses["jigger"])
                for t in stride(from: dt, through: beat.duration - dt, by: dt) {
                    let pose = try #require(MixingMotion.sample(board, at: start + t).poses["jigger"])
                    #expect(abs(pose.rotation - previous.rotation) / dt < 520,
                            "\(id): avoid a last-moment snap back to upright")
                    previous = pose
                }
                let upright = try #require(MixingMotion.sample(board, at: start + beat.duration - 0.000001).poses["jigger"])
                #expect(abs(upright.rotation) < 0.001, "Arrive at the station upright")
            }
        }
    }

    @Test func jiggerVelocityAndAccelerationJoinWithoutKinks() throws {
        for id in ["gibson", "mojito", "cosmopolitan"] {
            let board = try board(id)
            for (i, beat) in board.beats.enumerated() {
                guard case .pour(_, _, true) = beat.action else { continue }
                let start = board.start(of: i)
                func values(_ time: Double) throws -> [Double] {
                    let pose = try #require(MixingMotion.sample(board, at: time).poses["jigger"])
                    return [pose.x, pose.y, pose.rotation]
                }
                func accelerationGap(_ t: Double, _ h: Double) throws -> [Double] {
                    let a = try values(t - 2 * h), b = try values(t - h), c = try values(t)
                    let d = try values(t + h), e = try values(t + 2 * h)
                    return c.indices.map { abs((c[$0] - 2 * b[$0] + a[$0]) - (e[$0] - 2 * d[$0] + c[$0])) / (h * h) }
                }
                for phase in [0.18, 0.44, 0.46, 0.56, 0.76, 0.82, 0.90, 0.94, 0.97] {
                    let t = start + beat.duration * phase
                    let coarse = try accelerationGap(t, 0.001), fine = try accelerationGap(t, 0.0001)
                    for axis in coarse.indices {
                        #expect(fine[axis] <= max(1, coarse[axis] * 0.3),
                                "\(id), phase \(phase), axis \(axis): acceleration must converge across the join")
                    }
                }
            }
        }
    }

    @Test func fallingJetAcceleratesNarrowsAndHasAnArrival() {
        let stream = MixingMotion.Stream(source: "jigger", target: "shaker", from: CGPoint(x: 30, y: 20),
            to: CGPoint(x: 40, y: 60), ingredient: 0, strength: 1, elapsed: 0.02, duration: 0.6)
        let jet = MixingLiquidJet(stream: stream, end: CGPoint(x: 40, y: 130), viscosity: 1)
        #expect(jet.point(0) == stream.from)
        #expect(jet.point(1) == jet.end)
        #expect(jet.point(0.5).y - jet.point(0).y < jet.point(1).y - jet.point(0.5).y)
        #expect(jet.radius(0.8) < jet.radius(0.1))
        #expect(jet.head < 1 && jet.tail == 0)
        #expect(!jet.ribbon.isEmpty)
    }
    @Test func closingJetDetachesFromTheLipBeforeDisappearing() {
        let stream = MixingMotion.Stream(source: "jigger", target: "glass", from: CGPoint(x: 30, y: 20),
            to: CGPoint(x: 40, y: 60), ingredient: 0, strength: 0.15, elapsed: 0.59, duration: 0.6)
        let jet = MixingLiquidJet(stream: stream, end: CGPoint(x: 40, y: 100), viscosity: 1)
        #expect(jet.head == 1 && jet.tail > 0.3 && jet.tail < 1)
    }
    @Test func doubleStrainingAndFloatingKeepTheSameFlowClock() throws {
        for id in ["daiquiri", "b52", "new_york_sour", "coquito"] {
            let board = try board(id)
            for tick in 0...Int(board.duration * 20) {
                let state = MixingMotion.sample(board, at: Double(tick) / 20)
                for stream in state.streams {
                    #expect(stream.elapsed >= 0 && stream.elapsed <= stream.duration)
                    #expect(stream.duration > 0 && stream.duration.isFinite)
                }
                for source in ["spoon", "fineStrainer"] {
                    if let first = state.streams.first(where: { $0.target == source }),
                       let second = state.streams.first(where: { $0.source == source }) {
                        #expect(first.elapsed == second.elapsed && first.duration == second.duration)
                    }
                }
            }
        }
    }
}
