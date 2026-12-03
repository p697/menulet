import Catalog
import Engine
import Foundation
import Testing

@testable import Ink
@testable import Screens

struct MixingMotionTests {
    private static let recipes = ["daiquiri", "negroni", "mojito"]

    private func storyboard(_ id: String) throws -> MixingStoryboard {
        let catalog = Catalog.shared
        let recipe = try #require(catalog.recipe(id))
        let lines = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
        return try #require(MixingPlan(recipe: recipe, lines: lines, catalog: catalog)).storyboard
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }
    private func values(_ pose: MixingMotion.Pose) -> [Double] {
        [pose.x, pose.y, pose.rotation, pose.scale, pose.opacity]
    }

    private func localPoint(_ world: CGPoint, in parent: MixingMotion.Pose) -> CGPoint {
        let x = (world.x - parent.x) / parent.scale
        let y = (world.y - parent.y) / parent.scale
        let angle = parent.rotation * .pi / 180
        return CGPoint(x: x * cos(angle) + y * sin(angle), y: -x * sin(angle) + y * cos(angle))
    }

    /// Compare two shrinking neighbourhoods, so fast continuous motion is not mistaken for a jump.
    private func isContinuous(
        _ farLeft: MixingMotion.Pose, _ farRight: MixingMotion.Pose,
        _ nearLeft: MixingMotion.Pose, _ nearRight: MixingMotion.Pose
    ) -> Bool {
        zip(zip(values(farLeft), values(farRight)), zip(values(nearLeft), values(nearRight))).allSatisfy { far, near in
            let coarse = abs(far.0 - far.1)
            let fine = abs(near.0 - near.1)
            return fine <= max(0.000_000_1, coarse * 0.05)
        }
    }

    private func boundaryTimes(_ board: MixingStoryboard) -> [Double] {
        var times: Set<Double> = [0, board.duration]
        for (index, beat) in board.beats.enumerated() {
            let start = board.start(of: index)
            times.insert(start)
            times.insert(start + beat.duration)
            let windows: [ClosedRange<Double>]
            switch beat.action {
            case .pour(_, _, true): windows = [MixingStoryboard.measuredFill, MixingStoryboard.measuredEmpty]
            case .pour(_, _, false): windows = [MixingStoryboard.directPour]
            case .strain: windows = [MixingStoryboard.strainPour]
            default: windows = []
            }
            for window in windows {
                times.insert(start + beat.duration * window.lowerBound)
                times.insert(start + beat.duration * window.upperBound)
            }
            if beat.action == .ice {
                let count = MixingMotion.sample(board, at: start).ice.count
                for particle in 0..<count {
                    // Choreography's release, landing and settled keyframes, in normalized ice-beat time.
                    let release = MixingMotion.iceRelease(particle, count: count)
                    for progress in [release, release + 0.19, release + 0.29] {
                        times.insert(start + beat.duration * progress)
                    }
                }
            }
        }
        return times.sorted()
    }

    @Test func openBottlesHaveAVisibleLipAtTheirStreamOrigin() {
        for vessel in [
            VesselShape.tallBottle, .roundBottle, .squareBottle, .slimBottle,
            .wineBottle, .squatBottle, .syrupBottle, .smallBottle,
        ] {
            let parts = BottleRenderer.parts(for: vessel)
            #expect(parts.openLip?.contains(parts.outlet) == true)
        }
    }

    @Test func scoopingKeepsTheHandleAboveTheBucketAndBowlBehindItsFrontWall() throws {
        for id in Self.recipes {
            let board = try storyboard(id)
            let index = try #require(board.beats.firstIndex { $0.action == .ice })
            let time = board.start(of: index) + board.beats[index].duration * 0.16
            let frame = MixingMotion.sample(board, at: time)
            let bucket = try #require(frame.poses["ice.bucket"])
            let scoop = try #require(frame.poses["scoop"])
            let mouth = localPoint(scoop.point(MixingMotion.scoopMouth), in: bucket)
            #expect(MixingToolPainter.bucketFront.contains(mouth), "The inserted bowl must be occluded")
            #expect(
                scoop.point(MixingMotion.scoopHandle).y < bucket.point(CGPoint(x: 0, y: -32)).y,
                "The hand-held end must leave through the opening, not the bucket wall")
        }
    }

    @Test func liftedScoopPassesInFrontOfTheBucketOnTheWayToTheServingGlass() throws {
        let board = try storyboard("new_york_sour")
        let event = try #require(
            board.beats.indices.first {
                board.beats[$0].action == .ice && board.target(for: board.beats[$0]) == .serving
            })
        #expect(board.scoopIsBehindBucket(at: board.start(of: event) + board.beats[event].duration * 0.16))
        #expect(!board.scoopIsBehindBucket(at: board.start(of: event) + board.beats[event].duration * 0.65))
    }

    @Test func scoopChangesDepthOnlyAfterItHasClearedTheBucketRim() throws {
        for id in ["daiquiri", "new_york_sour", "pisco_sour", "negroni", "mojito"] {
            let board = try storyboard(id)
            for event in board.beats.indices where board.beats[event].action == .ice {
                for phase in [MixingMotion.scoopClearsBucket, MixingMotion.scoopReturnsToBucket] {
                    let snapshot = MixingMotion.sample(
                        board, at: board.start(of: event) + board.beats[event].duration * phase)
                    let scoop = try #require(snapshot.poses["scoop"])
                    let bucket = try #require(snapshot.poses["ice.bucket"])
                    let corners = [
                        CGPoint(x: -38, y: -15), CGPoint(x: -38, y: 18),
                        CGPoint(x: 35, y: -15), CGPoint(x: 35, y: 18),
                    ]
                    let bowlBounds = corners.map { scoop.point($0) }.reduce(CGRect.null) {
                        $0.union(CGRect(x: $1.x, y: $1.y, width: 0.01, height: 0.01))
                    }
                    let bucketBounds = CGRect(x: bucket.x - 34 * bucket.scale, y: bucket.y - 32 * bucket.scale,
                                              width: 68 * bucket.scale, height: 70 * bucket.scale)
                    #expect(!bowlBounds.intersects(bucketBounds),
                            "Depth must not change while the scoop still overlaps the bucket")
                }
            }
        }
    }

    @Test func poseProjectsTheLocalOutletWithScaleAndRotation() {
        let pose = MixingMotion.Pose(10, 20, rotation: 90, scale: 2)
        #expect(distance(pose.point(CGPoint(x: 3, y: 4)), CGPoint(x: 2, y: 26)) < 0.000_001)
        #expect(pose.point() == CGPoint(x: 10, y: 20))
    }

    @Test(arguments: recipes)
    func propAndParticleIdentitiesPersistAcrossTheWholeFilm(id: String) throws {
        let board = try storyboard(id)
        let opening = MixingMotion.sample(board, at: 0)
        let keys = Set(opening.poses.keys)
        let iceIDs = opening.ice.map(\.id)
        let solidIDs = opening.solids.map(\.id)
        #expect(Set(iceIDs).count == iceIDs.count && Set(solidIDs).count == solidIDs.count)
        #expect(!iceIDs.isEmpty)
        var landedIce: Set<Int> = []
        var landedLeaves: Set<Int> = []
        for tick in 0...Int(ceil(board.duration * 120)) {
            let snapshot = MixingMotion.sample(board, at: Double(tick) / 120)
            #expect(Set(snapshot.poses.keys) == keys)
            #expect(snapshot.ice.map(\.id) == iceIDs && snapshot.solids.map(\.id) == solidIDs)
            #expect(snapshot.ice.map(\.size) == opening.ice.map(\.size))
            #expect(snapshot.solids.map(\.size) == opening.solids.map(\.size))
            for particle in snapshot.ice {
                if landedIce.contains(particle.id) { #expect(particle.landed) }
                if particle.landed { landedIce.insert(particle.id) }
            }
            for particle in snapshot.solids {
                if landedLeaves.contains(particle.id) { #expect(particle.landed) }
                if particle.landed { landedLeaves.insert(particle.id) }
            }
            for pose in Array(snapshot.poses.values) + snapshot.ice.map(\.pose) + snapshot.solids.map(\.pose) {
                #expect(values(pose).allSatisfy { $0.isFinite })
                #expect(pose.scale > 0 && (0...1).contains(pose.opacity))
            }
        }
        let final = MixingMotion.sample(board, at: board.duration)
        #expect(final.ice.allSatisfy { $0.landed } && final.solids.allSatisfy { $0.landed })
    }

    @Test(arguments: recipes)
    func posesAreContinuousAtBeatsFlowWindowsAndIceReleaseLandingAndSettling(id: String) throws {
        let board = try storyboard(id)
        for time in boundaryTimes(board) {
            let farLeft = MixingMotion.sample(board, at: time - 0.000_01)
            let farRight = MixingMotion.sample(board, at: time + 0.000_01)
            let nearLeft = MixingMotion.sample(board, at: time - 0.000_000_1)
            let nearRight = MixingMotion.sample(board, at: time + 0.000_000_1)
            for key in nearLeft.poses.keys {
                let a = try #require(farLeft.poses[key])
                let b = try #require(farRight.poses[key])
                let c = try #require(nearLeft.poses[key])
                let d = try #require(nearRight.poses[key])
                #expect(isContinuous(a, b, c, d), "\(id) \(key) discontinuous at \(time)")
            }
            for index in nearLeft.ice.indices {
                #expect(
                    isContinuous(
                        farLeft.ice[index].pose, farRight.ice[index].pose,
                        nearLeft.ice[index].pose, nearRight.ice[index].pose), "\(id) ice \(index) at \(time)")
            }
            for index in nearLeft.solids.indices {
                #expect(
                    isContinuous(
                        farLeft.solids[index].pose, farRight.solids[index].pose,
                        nearLeft.solids[index].pose, nearRight.solids[index].pose), "\(id) leaf \(index) at \(time)")
            }
        }
    }

    @Test(arguments: recipes)
    func everyStreamBeginsAtItsMovingOutletAndMovesLiquidDownIntoTheNamedTarget(id: String) throws {
        let board = try storyboard(id)
        var sampled = Set<String>()
        for tick in 0...Int(ceil(board.duration * 120)) {
            let time = Double(tick) / 120
            let snapshot = MixingMotion.sample(board, at: time)
            for stream in snapshot.streams {
                sampled.insert(stream.source + ">" + stream.target)
                let source = try #require(snapshot.poses[stream.source])
                _ = try #require(snapshot.poses[stream.target])
                let outlet: CGPoint
                if stream.source.hasPrefix("bottle.") {
                    outlet = MixingMotion.bottlePourOutlet(board.ingredients[try #require(stream.ingredient)].vessel, at: source)
                } else if stream.source == "jigger" {
                    outlet = source.point(MixingMotion.jiggerOutlet)
                } else {
                    outlet = source.point(MixingMotion.shakerOutlet)
                }
                #expect(distance(stream.from, outlet) < 0.000_001, "\(id): \(stream.source) at \(time)")
                #expect(stream.to.y > stream.from.y, "Gravity should not carry a stream upward")
                #expect(stream.strength.isFinite && (0...1).contains(stream.strength))
                guard stream.strength > 0.01 else { continue }
                let before = board.frame(at: time - 0.000_01).liquids
                let after = board.frame(at: time + 0.000_01).liquids
                if let ingredient = stream.ingredient {
                    if stream.source.hasPrefix("bottle.") {
                        #expect(after[ingredient].source < before[ingredient].source)
                    } else {
                        #expect(after[ingredient].measure < before[ingredient].measure)
                    }
                    let receivedBefore =
                        stream.target == "jigger"
                        ? before[ingredient].measure
                        : (stream.target == "shaker" ? before[ingredient].mixing : before[ingredient].serving)
                    let receivedAfter =
                        stream.target == "jigger"
                        ? after[ingredient].measure
                        : (stream.target == "shaker" ? after[ingredient].mixing : after[ingredient].serving)
                    #expect(receivedAfter > receivedBefore)
                } else {
                    #expect(stream.source == "shaker" && stream.target == "glass")
                    #expect(after.reduce(0) { $0 + $1.mixing } < before.reduce(0) { $0 + $1.mixing })
                    #expect(after.reduce(0) { $0 + $1.serving } > before.reduce(0) { $0 + $1.serving })
                }
            }
        }
        #expect(sampled.contains(board.shaken ? "jigger>shaker" : "jigger>glass"))
        if board.shaken { #expect(sampled.contains("shaker>glass")) }
    }

    @Test(arguments: recipes)
    func streamsFadeToZeroAtTheSameWindowsThatControlLiquidTransfer(id: String) throws {
        let board = try storyboard(id)
        for (index, beat) in board.beats.enumerated() {
            let transfers: [(source: String, target: String, window: ClosedRange<Double>)]
            switch beat.action {
            case .pour(let ingredient, _, true):
                transfers = [
                    ("bottle.\(ingredient)", "jigger", MixingStoryboard.measuredFill),
                    ("jigger", board.shaken ? "shaker" : "glass", MixingStoryboard.measuredEmpty),
                ]
            case .pour(let ingredient, _, false):
                transfers = [("bottle.\(ingredient)", "glass", MixingStoryboard.directPour)]
            case .strain: transfers = [("shaker", "glass", MixingStoryboard.strainPour)]
            default: transfers = []
            }
            for transfer in transfers {
                let start = board.start(of: index) + beat.duration * transfer.window.lowerBound
                let end = board.start(of: index) + beat.duration * transfer.window.upperBound
                func strength(at time: Double) -> Double? {
                    MixingMotion.sample(board, at: time).streams.first {
                        $0.source == transfer.source && $0.target == transfer.target
                    }?.strength
                }
                #expect(strength(at: start - 0.000_000_1) == nil)
                #expect(strength(at: end + 0.000_000_1) == nil)
                let opening = try #require(strength(at: start + 0.000_000_1))
                let closing = try #require(strength(at: end - 0.000_000_1))
                #expect(opening < 0.000_001 && closing < 0.000_001)
                #expect(try #require(strength(at: (start + end) / 2)) > 0.9)
            }
        }
    }

    @Test(arguments: recipes)
    func seekAndStepExcerptsReconstructExactlyTheSamePhysicalState(id: String) throws {
        let board = try storyboard(id)
        var times = boundaryTimes(board)
        for step in Set(board.beats.compactMap(\.step)) {
            let interval = try #require(board.interval(forStep: step))
            times += [interval.lowerBound, (interval.lowerBound + interval.upperBound) / 2, interval.upperBound]
        }
        let expected = times.map { MixingMotion.sample(board, at: $0) }
        for index in times.indices.reversed() {
            _ = MixingMotion.sample(board, at: 0)
            _ = MixingMotion.sample(board, at: board.duration)
            #expect(MixingMotion.sample(board, at: times[index]) == expected[index])
        }
    }

    @Test func theLidFollowsTheShakerRigidlyDuringShakingAndIceStaysBehindWhenServed() throws {
        let board = try storyboard("daiquiri")
        let shake = try #require(board.beats.firstIndex { $0.action == .shake })
        for tick in 0...120 {
            let snapshot = MixingMotion.sample(
                board, at: board.start(of: shake) + board.beats[shake].duration * Double(tick) / 120)
            let shaker = try #require(snapshot.poses["shaker"])
            let lid = try #require(snapshot.poses["lid"])
            #expect(distance(lid.point(), shaker.point(CGPoint(x: 0, y: -85))) < 0.000_001)
            #expect(abs(lid.rotation - shaker.rotation) < 0.000_001 && abs(lid.scale - shaker.scale) < 0.000_001)
        }
        let serve = try #require(board.beats.firstIndex { $0.action == .serve })
        let serving = MixingMotion.sample(board, at: board.start(of: serve))
        let served = MixingMotion.sample(board, at: board.duration)
        let initialShaker = try #require(serving.poses["shaker"])
        for tick in 0...120 {
            let snapshot = MixingMotion.sample(
                board, at: board.start(of: serve) + board.beats[serve].duration * Double(tick) / 120)
            let shaker = try #require(snapshot.poses["shaker"])
            for index in serving.ice.indices {
                let initial = serving.ice[index]
                let current = snapshot.ice[index]
                #expect(initial.id == current.id && current.landed)
                #expect(
                    distance(
                        localPoint(initial.pose.point(), in: initialShaker),
                        localPoint(current.pose.point(), in: shaker)) < 0.000_001,
                    "The same ice must stay inside the shaker as it retreats, not follow the serving glass")
                #expect(
                    abs((current.pose.rotation - shaker.rotation) - (initial.pose.rotation - initialShaker.rotation))
                        < 0.000_001)
                #expect(abs(current.pose.scale / shaker.scale - initial.pose.scale / initialShaker.scale) < 0.000_001)
            }
        }
        #expect(serving.poses["glass"] != served.poses["glass"])
        #expect(
            serving.poses["shaker"] != served.poses["shaker"],
            "Exercise the retreating parent, not a stationary fixture")
    }

    @Test func theLargeCubeRestsOnTheEmptyGlassFloorThenRisesWithTheLiquid() throws {
        let board = try storyboard("negroni")
        let firstPour = try #require(board.beats.firstIndex { if case .pour = $0.action { true } else { false } })
        let stir = try #require(board.beats.firstIndex { $0.action == .stir })
        let start = board.start(of: firstPour)
        let end = board.start(of: stir)
        let empty = MixingMotion.sample(board, at: start)
        let emptyGlass = try #require(empty.poses["glass"])
        let cube = try #require(empty.ice.first)
        #expect(empty.ice.count == 1 && cube.landed)
        let emptyCentre = localPoint(cube.pose.point(), in: emptyGlass)
        let geometry = GlassGeometry.make(board.drink.glass)
        let floor = geometry.liquidBottom - 134
        let angle = (cube.pose.rotation - emptyGlass.rotation) * .pi / 180
        let footprint = DrinkIce.piece(center: emptyCentre, side: cube.size * cube.pose.scale / emptyGlass.scale, angle: angle).shape.boundingRect
        let halfHeight = footprint.height / 2
        let floorGap = floor - footprint.maxY
        #expect(floorGap >= -0.5 && floorGap < 2, "The cube's lower edge should touch the empty glass floor")

        let measuringTime = start + board.beats[firstPour].duration * 0.53
        #expect(board.frame(at: measuringTime).liquids.allSatisfy { $0.serving == 0 })
        let measuring = MixingMotion.sample(board, at: measuringTime)
        let measuringGlass = try #require(measuring.poses["glass"])
        #expect(
            distance(emptyCentre, localPoint(try #require(measuring.ice.first).pose.point(), in: measuringGlass))
                < 0.000_001,
            "Filling a separate jigger must not make dry ice float")

        var previousY = emptyCentre.y
        for tick in 0...240 {
            let snapshot = MixingMotion.sample(board, at: start + (end - start) * Double(tick) / 240)
            let glass = try #require(snapshot.poses["glass"])
            let current = try #require(snapshot.ice.first)
            let centre = localPoint(current.pose.point(), in: glass)
            #expect(current.id == cube.id && current.landed)
            #expect(centre.y <= previousY + 0.000_001, "More liquid should lift the cube, not push it down")
            previousY = centre.y
        }
        #expect(previousY < emptyCentre.y - 4, "The filled glass must visibly lift the cube off its floor")
        let surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * board.drink.look.fill - 134
        #expect(
            previousY > surface && previousY - halfHeight < surface,
            "The floating cube should be mostly submerged, with its top above the liquid")
    }

    @Test(arguments: recipes)
    func invalidTimesUseTheSameOpeningFrameAsTheStoryboard(id: String) throws {
        let board = try storyboard(id)
        let opening = MixingMotion.sample(board, at: 0)
        #expect(MixingMotion.sample(board, at: -100) == opening)
        #expect(MixingMotion.sample(board, at: .nan) == opening)
        #expect(MixingMotion.sample(board, at: .infinity) == opening)
        #expect(MixingMotion.sample(board, at: -.infinity) == opening)
        #expect(MixingMotion.sample(board, at: board.duration + 100) == MixingMotion.sample(board, at: board.duration))
    }
    @Test(arguments: recipes)
    func bottlesAndTheScoopKeepTheirSizeAndPourDownFromTheirOwnSide(id: String) throws {
        let board = try storyboard(id)
        let opening = MixingMotion.sample(board, at: 0)
        for (index, beat) in board.beats.enumerated() {
            if case .pour(let ingredient, _, true) = beat.action {
                let snapshot = MixingMotion.sample(board, at: board.start(of: index) + beat.duration * 0.32)
                let held = try #require(snapshot.poses["bottle.\(ingredient)"])
                let shelved = try #require(opening.poses["bottle.\(ingredient)"])
                #expect(held.scale / shelved.scale > 1.80 && held.scale / shelved.scale < 1.90,
                        "A bottle coming forward should have a clear, restrained perspective increase")
                let jigger = try #require(snapshot.poses["jigger"])
                // Its neck turns down towards the jigger from the side the bottle was standing on.
                #expect(abs(held.rotation) > 100)
                #expect((held.rotation < 0) == (shelved.x >= jigger.point(MixingMotion.jiggerMouth).x))
            }
        }
        let ice = try #require(board.beats.firstIndex { $0.action == .ice })
        for p in [0, 0.56, 0.62, 0.70, 1] {
            let snapshot = MixingMotion.sample(board, at: board.start(of: ice) + board.beats[ice].duration * p)
            let scoop = try #require(snapshot.poses["scoop"])
            #expect(abs(scoop.scale - MixingStage.scoopScale) < 0.000_001)
            if p > 0, p < 1 {
                #expect(scoop.point(MixingMotion.scoopHandle).y + 30 < scoop.point(MixingMotion.scoopMouth).y,
                        "The handle is the high end; ice leaves the lower open lip")
            }
        }
    }

    @Test func theShakerIsWorkedAtItsOwnSizeWhileTheBarStaysBehindIt() throws {
        let board = try storyboard("daiquiri")
        let shake = try #require(board.beats.firstIndex { $0.action == .shake })
        for p in stride(from: 0.2, through: 0.8, by: 0.025) {
            let snapshot = MixingMotion.sample(board, at: board.start(of: shake) + board.beats[shake].duration * p)
            let shaker = try #require(snapshot.poses["shaker"])
            #expect(snapshot.focus == 1)
            #expect(shaker.scale == 1 && shaker.rotation > 60 && shaker.rotation < 72)
            let glass = try #require(snapshot.poses["glass"]?.opacity)
            #expect(abs(glass - (1 - MixingStage.backgroundFade)) < 0.000_001, "The bar recedes but stays in place")
            #expect(!snapshot.poses.keys.contains { $0.hasPrefix("hand.") })
        }
        #expect(MixingMotion.sample(board, at: board.duration).focus == 0)
    }

    @Test(arguments: ["daiquiri", "cosmopolitan", "dry_martini", "manhattan"])
    func theStrainerComesDownFromItsHookOntoTheMouthForStraining(id: String) throws {
        let board = try storyboard(id)
        let opening = MixingMotion.sample(board, at: 0)
        #expect(try #require(opening.poses["strainer"]) == MixingStage.strainer)
        let pouring = try #require(board.beats.firstIndex { $0.action == .strain })
        let mouthY = MixingVesselGeometry(vessel: board.vessel(at: board.start(of: pouring))).mouthY
        for p in stride(from: MixingStoryboard.strainPour.lowerBound, through: MixingStoryboard.strainPour.upperBound, by: 0.02) {
            let snapshot = MixingMotion.sample(board, at: board.start(of: pouring) + board.beats[pouring].duration * p)
            let vessel = try #require(snapshot.poses["shaker"])
            let filter = try #require(snapshot.poses["strainer"])
            #expect(distance(filter.point(), vessel.point(CGPoint(x: 0, y: mouthY - 1))) < 0.000_001)
            #expect(abs(filter.rotation - vessel.rotation) < 0.000_001)
        }
        #expect(try #require(MixingMotion.sample(board, at: board.duration).poses["strainer"]).point()
                == MixingStage.strainer.point())
    }

}
