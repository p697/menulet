import Catalog
import Engine
import Ink
import Metal
import Screens
import simd
import XCTest

@testable import Xiaojiudan

@MainActor
final class AtelierTests: XCTestCase {
    private func storyboard(_ key: String) throws -> MixingStoryboard {
        let catalog = Catalog.shared
        let recipe = try XCTUnwrap(catalog.recipe(key))
        let lines = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
        return try XCTUnwrap(MixingPlan(recipe: recipe, lines: lines, catalog: catalog)).storyboard
    }

    func testEveryCatalogFilmCompilesAndSeeksInMetal() throws {
        let ice = try XCTUnwrap(AtelierIce.load())
        for recipe in Catalog.shared.recipes {
            let board = try storyboard(recipe.id)
            guard let film = AtelierSequence(board) else {
                XCTFail("Missing Metal timeline: \(recipe.id)")
                continue
            }
            let end = film.frame(at: board.duration)
            XCTAssertEqual(end.volume, 1, accuracy: 0.001, recipe.id)
            for (i, beat) in board.beats.enumerated().reversed() {
                let frame = film.frame(at: board.start(of: i) + beat.duration * 0.5)
                XCTAssertTrue(frame.packed(width: 540, samples: 1, iceBook: ice).allSatisfy(\.isFinite), recipe.id)
            }
            XCTAssertEqual(film.frame(at: board.duration), end, recipe.id)
        }
    }

    /// A step rests on its glass or its shaker, never on a page that one has just left.
    func testAStepEndsWithItsVesselOnThePage() throws {
        for recipe in Catalog.shared.recipes {
            let board = try storyboard(recipe.id), film = try XCTUnwrap(AtelierSequence(board), recipe.id)
            for step in Set(board.beats.compactMap(\.step)) {
                let excerpt = try XCTUnwrap(board.interval(forStep: step)), end = excerpt.upperBound
                XCTAssertEqual(film.frame(at: end, until: end).dock, 0, accuracy: 0.001, "\(recipe.id) step \(step)")
                // What is poured by then is poured all the same.
                XCTAssertEqual(film.frame(at: end, until: end).volume, film.frame(at: end).volume, accuracy: 0.01, recipe.id)
            }
        }
    }

    func testLayeredFilmKeepsTheCreamAboveTheFruitAndSidecarsHaveTheirOwnGlass() throws {
        let lava = try storyboard("lava_flow")
        let end = try XCTUnwrap(AtelierSequence(lava)).frame(at: lava.duration)
        XCTAssertEqual(end.layer, 0.5, accuracy: 0.001)
        XCTAssertEqual(end.lower, SIMD3<Float>(atelierHex: "#C8283A"))
        XCTAssertEqual(end.color, SIMD3<Float>(atelierHex: "#F3E6CF"))

        let board = try storyboard("pickleback")
        let film = try XCTUnwrap(AtelierSequence(board))
        let index = try XCTUnwrap(board.beats.firstIndex { $0.target == .sidecar })
        let side = film.frame(at: board.start(of: index + 1) - 0.001)
        XCTAssertEqual(side.vessel, .shot)
        XCTAssertEqual(side.volume, 1, accuracy: 0.001)
        XCTAssertNotEqual(side.color, film.frame(at: board.duration).color)
    }

    func testSignatureFilmsSeekAcrossEveryBeatWithoutCarryingState() throws {
        let ice = try XCTUnwrap(AtelierIce.load())
        let titles = [
            "negroni", "mojito", "spritz", "ramos_gin_fizz", "tequila_sunrise", "whiskey_sour",
            "gin_tonic", "daiquiri", "margarita", "espresso_martini", "boulevardier", "cuba_libre",
            "dry_martini", "gibson", "old_fashioned", "airmail", "mimosa", "french_75", "20th_century", "ferrari",
        ]
        for id in titles {
            let board = try storyboard(id)
            let film = try XCTUnwrap(AtelierSequence(board), id)
            let completed = film.frame(at: board.duration)
            XCTAssertEqual(completed.volume, 1, accuracy: 0.001, id)
            XCTAssertGreaterThan(completed.bloom, 2, id)
            for (i, beat) in board.beats.enumerated().reversed() {
                for phase in [0.0, 0.25, 0.625, 0.999] {
                    let time = board.start(of: i) + phase * beat.duration
                    let record = film.frame(at: time).packed(width: 540, samples: 1, iceBook: ice)
                    XCTAssertLessThan(record.count * MemoryLayout<Float>.stride, 4096)
                    XCTAssertTrue(record.allSatisfy(\.isFinite), "\(id) beat \(i)")
                }
            }
            XCTAssertEqual(film.frame(at: board.duration), completed, id)
            XCTAssertEqual(film.frame(at: 0).volume, 0, id)
        }
    }

    func testIceHasContactAndNeverCreatesLiquidOnItsOwn() throws {
        let tracks = try XCTUnwrap(AtelierIce.load())
        for glass in [Glassware.highball, .collins, .rocks, .wine] {
            for ice in [Ice.cubes, .crushed, .bigCube] {
                let frame = AtelierUniforms(.init(glass: glass, ice: ice))
                let record = frame.packed(width: 540, samples: 1, iceBook: tracks)
                XCTAssertEqual(record[47], frame.vessel.rig.bottom, accuracy: 0.001)
                let indices = stride(from: 48, to: 304, by: 8).filter { record[$0 + 3] > 0 }
                XCTAssertFalse(indices.isEmpty)
                if ice == .bigCube {
                    XCTAssertEqual(indices.count, 1)
                } else {
                    XCTAssertTrue(indices.contains { hypot(record[$0], record[$0 + 2]) > 0.26 })
                }
                for i in indices {
                    let norm = record[(i + 4)..<(i + 8)].reduce(Float.zero) { $0 + $1 * $1 }
                    XCTAssertEqual(norm, 1, accuracy: 0.001)
                    XCTAssertGreaterThan(record[i + 1], frame.vessel.rig.bottom)
                }
            }
        }
    }

    func testDryIceHasABroadBaseEvenViewedFromTheSide() throws {
        let tracks = try XCTUnwrap(AtelierIce.load())
        for glass in [Glassware.highball, .collins, .rocks, .wine] {
            var scene = AtelierUniforms(.init(glass: glass, ice: .cubes))
            let rig = scene.vessel.rig
            let curved = glass == .wine
            let radius = rig.outer - (curved ? 0.021 : 0.027)
            for angle in 0..<16 {
                scene.variation = Float(angle) / 16
                let data = scene.packed(width: 540, samples: 1, iceBook: tracks)
                var left = Float.zero, right = Float.zero
                var nearWall = 0, supports = 0, count = 0
                for i in 0..<AtelierUniforms.maxCubes {
                    let b = AtelierUniforms.firstCube + i * AtelierUniforms.cubeStride
                    let half = data[b + 3]
                    if half <= 0 { break }
                    count += 1
                    let centre = SIMD3(data[b], data[b + 1], data[b + 2])
                    let pose = simd_quatf(ix: data[b + 4], iy: data[b + 5], iz: data[b + 6], r: data[b + 7])
                    // Same eight rounded corners as the bake and shader.
                    let edge = half * (0.127 + 0.063 * sin(3.7 * Float(i) + 0.622))
                    var foot = Float.infinity, clearance = Float.infinity
                    var reach = Float.zero
                    for corner in 0..<8 {
                        let sign = SIMD3<Float>(corner & 1 == 0 ? -1 : 1, corner & 2 == 0 ? -1 : 1, corner & 4 == 0 ? -1 : 1)
                        let delta = pose.act(sign * (half - edge))
                        let p = centre + delta
                        let y = curved ? (p.y - 2.464) * radius / 1.174 : 0
                        clearance = min(clearance, radius - edge - simd_length(SIMD3(p.x, y, p.z)))
                        foot = min(foot, p.y - edge - rig.bottom)
                        reach = max(reach, abs(delta.x) + edge)
                    }
                    XCTAssertGreaterThanOrEqual(min(clearance, foot), -0.001)
                    if clearance < 0.04 { nearWall += 1 }
                    // In the bowl the supporting floor curves up to meet the sides.
                    if curved ? foot < 0.35 && clearance < 0.04 : foot < 0.014 {
                        supports += 1
                        left = min(left, centre.x - reach)
                        right = max(right, centre.x + reach)
                    }
                }
                XCTAssertGreaterThanOrEqual(supports, 3)
                XCTAssertGreaterThanOrEqual(nearWall * 2, count)
                XCTAssertGreaterThan((right - left) / (2 * radius), angle == 0 ? 0.80 : 0.65)
            }
        }
    }

    func testIceRaisesShortPoursContinuouslyWithoutChangingEitherEnd() throws {
        let tracks = try XCTUnwrap(AtelierIce.load())
        for glass in [Glassware.highball, .collins, .rocks, .wine] {
            for ice in [Ice.cubes, .crushed, .bigCube] {
                let vessel = AtelierVessel(glass)
                let rig = vessel.rig
                var last: Float = -1
                for step in 0...20 {
                    let scene = AtelierUniforms(.init(glass: glass, ice: ice, fill: Double(step) / 20))
                    let pack = scene.packed(width: 540, samples: 1, iceBook: tracks)
                    let level = (pack[47] - rig.bottom) / (rig.rim - rig.bottom)
                    XCTAssertGreaterThan(level, last)
                    if step == 0 { XCTAssertEqual(level, 0, accuracy: 0.0001) }
                    if step == 20 { XCTAssertEqual(level, glass == .wine ? 0.92 : 0.94, accuracy: 0.0001) }
                    last = level
                }
            }
        }
        // The same 150 ml as the catalogue plate, with the user still free
        // to add more. A cube must break the surface.
        let drink = AtelierUniforms(.init(glass: .highball, ice: .cubes, fill: 150.0 / 245))
        let packed = drink.packed(width: 540, samples: 1, iceBook: tracks)
        let glass = drink.vessel.rig
        XCTAssertEqual((packed[47] - glass.bottom) / (glass.rim - glass.bottom), 0.86, accuracy: 0.03)
        let tops = stride(from: 48, to: 304, by: 8).map { packed[$0 + 1] + packed[$0 + 3] }
        XCTAssertGreaterThan(try XCTUnwrap(tops.max()), packed[47])
    }

    func testHandGuidedSpoonWindsBothWaysAndKeepsItsPivot() {
        func shot(_ turns: Double) -> [Float] {
            AtelierUniforms(
                .init(
                    glass: .wine, ice: .cubes, fill: 0.7,
                    action: .swirl(turns: turns))
            ).packed(width: 540, samples: 1, iceBook: nil)
        }
        let start = shot(0)
        let right = shot(0.25)
        let left = shot(-0.25)
        XCTAssertEqual(start[40], shot(1)[40], accuracy: 0.001)
        XCTAssertEqual(start[42], shot(-1)[42], accuracy: 0.001)
        XCTAssertEqual(right[42], -left[42], accuracy: 0.001)
        XCTAssertGreaterThan(start[46], 0.1)
        let grip = AtelierVessel.wine.rig.grip
        XCTAssertLessThan(abs(hypot(start[40], start[42]) - sin(start[46]) * grip), 0.03)
    }

    func testShortScreensExtendThePaperWithoutExceedingTheLiveBudget() {
        for width in [384, 480, 540, 576, 720] {
            for size in [CGSize(width: 360, height: 480), CGSize(width: 375, height: 340),
                         CGSize(width: 834, height: 388), CGSize(width: 1024, height: 225)] {
                let paper = AtelierStudio.viewport(size, scale: 3, limit: width)
                XCTAssertLessThanOrEqual(paper.width * paper.height, width * (width * 4 / 3))
                XCTAssertLessThanOrEqual(paper.width, 960)
                XCTAssertGreaterThanOrEqual(paper.width, width)
                XCTAssertEqual(Double(paper.height) / Double(paper.width), size.height / size.width, accuracy: 0.003)
            }
        }
    }

    func testStemmedAndNarrowGlasswareRetainTheirOwnContacts() {
        for glass in [Glassware.martini, .nickAndNora, .shot, .flute] {
            let frame = AtelierFrame(
                glass: glass, ice: .crushed, fill: 0.18, garnishes: [.berries, .lemonWedge, .limeTwist],
                action: .swirl(turns: -0.38))
            let scene = AtelierUniforms(frame)
            let record = scene.packed(width: 720, height: 698, samples: 1, iceBook: nil)
            XCTAssertEqual(record[1], 698)
            XCTAssertEqual(scene.ice, .none)
            XCTAssertEqual(record[43], 6)  // Yellow wedge and green twist.
            XCTAssertEqual(record[20], 2051)
            let rig = scene.vessel.rig
            XCTAssertGreaterThan(record[41], rig.bottom + 0.23)
            XCTAssertLessThan(hypot(record[40], record[42]), rig.outer - 0.05)
            XCTAssertTrue(record.allSatisfy(\.isFinite))
        }
    }

    func testEachGarnishKeepsItsColourAndOnlyTheLastOneMoves() {
        var frame = AtelierFrame(
            glass: .shot, garnishes: [.sugarRim, .grapefruitSlice, .lemonTwist],
            action: .garnish(progress: 0.33))
        var scene = AtelierUniforms(frame)
        XCTAssertEqual(scene.activeDecoration, Garnish.lemonTwist.atelierBit)
        XCTAssertEqual(scene.salt, 1)
        XCTAssertEqual(scene.zest, 41)
        frame.garnishes = [.orangeWheel, .grapefruitTwist, .lemonWedge]
        scene = AtelierUniforms(frame)
        XCTAssertEqual(scene.activeDecoration, Garnish.lemonWedge.atelierBit)
        XCTAssertEqual(scene.zest, 23)
        XCTAssertEqual(scene.salt, 0)
    }

    func testLipProjectionAndHandoffAgreeAcrossVessels() throws {
        for glass in CoastCup.glasses {
            let point = CGPoint(x: -0.82, y: -0.45)
            let frame = AtelierFrame(
                glass: glass, fill: 0.77, garnishes: [.limeWheel],
                action: .garnish(progress: 0), garnishSides: ["limeWheel": -1], garnishOrigin: point)
            let pose = AtelierUniforms(frame)
            let first = try XCTUnwrap(pose.handoff)
            let packed = pose.packed(width: 720, samples: 1, iceBook: nil)
            let slope = CGFloat(packed[331])
            let dy = CGFloat(first.y - packed[330])
            let depth = 14 * (1 + slope * slope) - slope * dy
            for width in [360.0, 688] {
                let bounds = CGRect(x: -14, y: 42, width: width, height: 480)
                let lip = AtelierFrame.rim(for: glass, in: bounds)
                XCTAssertEqual(lip.midX, bounds.midX, accuracy: 0.001)
                XCTAssertGreaterThan(lip.height, 8)
                XCTAssertGreaterThan(lip.width, 60)
                let scale = min(width, 360) * 14 / CGFloat(packed[329]) / depth
                let x = CGFloat(first.x) * sqrt(1 + slope * slope) * scale
                let y = bounds.midY - dy * scale
                XCTAssertEqual(x, point.x * lip.width * 0.5, accuracy: 0.01)
                XCTAssertEqual(y, lip.midY + point.y * lip.width * 0.5, accuracy: 0.01)
            }
        }
        XCTAssertTrue(AtelierFrame.rim(for: .coupe, in: .zero).isEmpty)
    }

    func testPlacedGarnishKeepsItsSideThroughServiceAndPrint() throws {
        let catalog = Catalog.shared
        var cup = CoastCup(glass: .highball)
        try cup.apply(.pour("soda_water", 200), in: catalog)
        try cup.place(.limeWheel, side: -1, in: catalog)
        let before = cup
        let side = AtelierFrame.placementSide(
            for: .mint, preferred: -1, garnishes: cup.garnishes, sides: cup.garnishSides)
        XCTAssertEqual(side, 1)
        try cup.place(.mint, side: side, in: catalog)
        let motion = CoastMotion(
            before: before, after: cup, move: .garnish(.mint), start: 0,
            garnishOrigin: CGPoint(x: 0.49, y: -0.35))
        let first = AtelierUniforms(motion.frame(at: 0, catalog: catalog))
        XCTAssertNotNil(first.handoff)
        XCTAssertEqual(first.activeDecoration, Garnish.mint.atelierBit)
        let served = CoastMotion.still(cup, catalog: catalog, bloom: 2.5)
        let scene = AtelierUniforms(served)
        XCTAssertEqual(scene.placement, first.placement)
        XCTAssertNil(scene.handoff)
        XCTAssertEqual(scene.placement.left, Garnish.limeWheel.atelierBit)
        XCTAssertEqual(scene.placement.right, Garnish.mint.atelierBit)
        XCTAssertEqual(served.garnishSides, cup.garnishSides)
        try cup.place(.cherry, side: 1, in: catalog)
        let third = AtelierUniforms(CoastMotion.still(cup, catalog: catalog))
        XCTAssertEqual(third.placement.rear, Garnish.cherry.atelierBit)
        var automatic = served
        automatic.garnishSides = nil
        XCTAssertEqual(AtelierUniforms(automatic).placement, AtelierPlacement())
    }

    func testThirdGarnishUsesTheOpenArcWithoutMovingAnEarlierSprig() {
        for glass in [Glassware.martini, .highball] {
            let lime = Garnish.limeWheel.atelierBit
            let mint = Garnish.mint.atelierBit
            let orange = Garnish.orangeSlice.atelierBit
            var frame = AtelierFrame(glass: glass, fill: 1, garnishes: [.limeWheel, .mint])
            XCTAssertEqual(AtelierUniforms(frame).placement, AtelierPlacement())
            frame.garnishes.append(.orangeSlice)
            for progress in [0.0, 0.5, 1.0] {
                frame.action = .garnish(progress: progress)
                let position = AtelierUniforms(frame).placement
                XCTAssertEqual(position.rear, orange)
                XCTAssertEqual(position.left, 0)
                XCTAssertEqual(position.right, orange)
            }
            frame.garnishSides = ["orangeSlice": -1]
            XCTAssertEqual(AtelierUniforms(frame).placement.left, orange)
            frame.garnishSides = ["mint": 1, "limeWheel": -1]
            let mirrored = AtelierUniforms(frame).placement
            XCTAssertEqual(mirrored.left, lime | orange)
            XCTAssertEqual(mirrored.right, mint)
            XCTAssertEqual(mirrored.rear, orange)
        }
    }

    func testVioletWashStopsOnReleaseAndResumesFromTheCurrentTea() throws {
        let catalog = Catalog.shared
        var start = CoastCup(glass: .highball, ice: .cubes)
        try start.apply(.pour("pea_tea", 90), in: catalog)
        var half = start
        try half.apply(.pour("lemon_juice", 7), in: catalog)
        var first = CoastMotion(before: start, after: half, move: .pour("lemon_juice", 7), start: 0)
        XCTAssertNil(first.frame(at: 0.1, catalog: catalog).infusion)
        let initial = CoastPigment(start, catalog: catalog).upper
        let settling = CoastPigment(half, catalog: catalog).upper
        let active = try XCTUnwrap(first.frame(at: 0.56, catalog: catalog).infusion)
        XCTAssertEqual(active.initial, initial)
        XCTAssertGreaterThan(active.dose, 0)
        first.phase = .released(at: 0.86)
        let fading = first.frame(at: 1.0, catalog: catalog)
        XCTAssertEqual(fading.color, settling)
        XCTAssertGreaterThan(try XCTUnwrap(fading.infusion).settling, 0)
        XCTAssertNil(first.frame(at: first.duration, catalog: catalog).infusion)
        var final = half
        try final.apply(.pour("lime_juice", 8), in: catalog)
        var resume = CoastMotion(before: half, after: final, move: .pour("lime_juice", 8), start: 0, phase: .holding)
        XCTAssertEqual(resume.frame(at: 0.58, catalog: catalog).infusion?.initial, settling)
        resume.reduced = true
        XCTAssertNil(resume.frame(at: 0.58, catalog: catalog).infusion)
        let empty = CoastCup(glass: .highball)
        var plain = empty
        try plain.apply(.pour("lime_juice", 15), in: catalog)
        let other = CoastMotion(before: empty, after: plain, move: .pour("lime_juice", 15), start: 0)
        XCTAssertNil(other.frame(at: 0.5, catalog: catalog).infusion)
        XCTAssertNil(CoastMotion.still(final, catalog: catalog, bloom: 2.5).infusion)
    }

    func testHandShakeRestsAndCountsOnlyDeliberateReversals() throws {
        let catalog = Catalog.shared
        var before = CoastCup(glass: .coupe)
        try before.apply(.pour("lime_juice", 35), in: catalog)
        var after = before
        try after.apply(.mix(.shake), in: catalog)
        var motion = CoastMotion(before: before, after: after, move: .mix(.shake), start: 10, phase: .shaking)
        XCTAssertTrue(motion.shakeTransfer.isInfinite)
        motion.trackShake(x: 0.8, y: 0, at: 10.1)
        motion.trackShake(x: 0.74, y: -0.04, at: 10.2)
        XCTAssertEqual(motion.shakeReversals, 0)
        let closing = try XCTUnwrap(motion.frame(at: 10.26, catalog: catalog).handShake)
        XCTAssertGreaterThan(closing.pivot.x, 0)
        XCTAssertEqual(closing.tilt, 0)
        let right = motion.frame(at: 11, catalog: catalog)
        motion.trackShake(x: -0.8, y: -0.5, at: 11)
        motion.trackShake(x: .nan, y: .infinity, at: 11.1)
        let moving = motion.frame(at: 11.032, catalog: catalog)
        XCTAssertLessThan(try XCTUnwrap(moving.handShake).speed.x, -0.2)
        XCTAssertEqual(motion.shakeReversals, 1)
        XCTAssertGreaterThan(motion.shakeTravel, 1.6)
        let resting = motion.frame(at: 12, catalog: catalog)
        XCTAssertEqual(resting, motion.frame(at: 20, catalog: catalog))
        let hand = try XCTUnwrap(resting.handShake)
        XCTAssertEqual(hand.speed, .zero)
        XCTAssertLessThan(hand.pivot.x, try XCTUnwrap(right.handShake).pivot.x)
        XCTAssertGreaterThan(hand.pivot.y, try XCTUnwrap(right.handShake).pivot.y)
        XCTAssertEqual(AtelierUniforms(resting).cue, .shake)
    }

    func testHandShakeCanReleaseBeforeSealingOrMidStrokeWithoutJumping() throws {
        let catalog = Catalog.shared
        var before = CoastCup(glass: .coupe)
        try before.apply(.pour("white_rum", 50), in: catalog)
        var after = before
        try after.apply(.mix(.shake), in: catalog)
        let tap = CoastMotion(before: before, after: after, move: .mix(.shake), start: 0)
        XCTAssertEqual(tap.duration, 2.55)
        XCTAssertNil(tap.frame(at: 1, catalog: catalog).handShake)
        for release in [0.063, 0.18, 0.29, 0.41, 0.61, 1.14, 72.0] {
            var motion = tap
            motion.phase = .shaking
            motion.trackShake(x: -1.3, y: 0.09, at: 0)
            if release > 0.5 { motion.trackShake(x: 1.12, y: -0.6, at: 0.565) }
            let original = motion.frame(at: release, catalog: catalog)
            motion.phase = .decanting(at: release)
            let same = motion.frame(at: release, catalog: catalog)
            XCTAssertEqual(original.action, same.action)
            XCTAssertEqual(original.handShake, same.handShake)
            XCTAssertEqual(original.time, same.time, accuracy: 0.0001)
            XCTAssertLessThan(motion.duration - release, 2)
            XCTAssertEqual(AtelierUniforms(motion.frame(at: motion.shakeTransfer - 0.1, catalog: catalog)).cue, .open)
            let serving = AtelierUniforms(motion.frame(at: motion.duration, catalog: catalog))
            XCTAssertEqual(serving.cue, .strain)
            XCTAssertNil(serving.handShake)
            XCTAssertEqual(serving.vessel, .coupe)
            XCTAssertEqual(serving.volume, Float(after.volume / after.capacity), accuracy: 0.001)
        }
    }

    func testLiftClearsTheCounterEvenDuringADownwardReversal() {
        // The tin's base is 1.378 below the pivot, with a radius of 0.468.
        // Its outer edge is the first point to touch on an inclined lift.
        for i in 0...40 {
            for dx in [-1.0, 1.0] {
                let hand = AtelierFrame.HandShake(
                    point: .init(-1, 1), speed: .init(dx, 1), lift: Double(i) / 40, slide: 0)
                let base = hand.pivot.y - 1.378 * cos(hand.tilt) - 0.468 * abs(sin(hand.tilt))
                XCTAssertGreaterThan(base, 0)
            }
        }
    }

    func testPineappleKeepsItsOwnShapeAlongsideLime() throws {
        let bit = Garnish.pineapple.atelierBit
        XCTAssertNotEqual(bit, 0)
        for id in ["jungle_bird", "bay_breeze", "east_8_hold_up"] {
            let board = try storyboard(id)
            let film = try XCTUnwrap(AtelierSequence(board), id)
            let result = film.frame(at: board.duration)
            let lime = id == "east_8_hold_up" ? Garnish.limeWedge.atelierBit : 0
            XCTAssertEqual(result.decoration, bit | lime, id)
        }
        let held = AtelierFrame(
            glass: .flute, fill: 0.9, garnishes: [.limeWedge, .candiedGinger, .pineapple],
            action: .garnish(progress: 0), garnishSides: ["pineapple": -1],
            garnishOrigin: CGPoint(x: -0.84, y: -0.41))
        let pose = AtelierUniforms(held)
        XCTAssertEqual(pose.activeDecoration, bit)
        XCTAssertEqual(pose.placement.left, bit)
        XCTAssertNotNil(pose.handoff)
    }

    func testBittersLandBeforeStainingSugarAndAddingLiquid() throws {
        for id in ["old_fashioned", "champagne_cocktail", "bitter_giuseppe"] {
            let board = try storyboard(id)
            let film = try XCTUnwrap(AtelierSequence(board), id)
            for (i, beat) in board.beats.enumerated() {
                guard case .dose(let item, let count) = beat.action else { continue }
                let start = board.start(of: i)
                let first = film.frame(at: start)
                let last = film.frame(at: start + 0.999 * beat.duration)
                for k in 0..<count {
                    let arrival = 0.37 + Double(k) * 0.48 / Double(count)
                    let touch = film.frame(at: start + arrival * beat.duration)
                    let absorbed = film.frame(at: start + (arrival + 0.05) * beat.duration)
                    XCTAssertEqual(touch.droplets[k % 3], 1, accuracy: 0.0001, id)
                    let share = (last.volume - first.volume) / Float(count)
                    XCTAssertEqual(touch.volume, first.volume + Float(k) * share, accuracy: 0.0001, id)
                    XCTAssertEqual(absorbed.volume, touch.volume + share, accuracy: 0.0001, id)
                    if board.ingredients[item].identity == "grand_marnier" {
                        // Champagne Cocktail adds this after soaking the cube
                        // with Angostura. The clean dose must preserve the tint.
                        XCTAssertGreaterThan(first.sugar, 0)
                        XCTAssertEqual(first.stained, 1, accuracy: 0.0001)
                        XCTAssertEqual(touch.stained, first.stained, accuracy: 0.0001)
                        XCTAssertEqual(absorbed.stained, first.stained, accuracy: 0.0001)
                    } else if first.sugar > 0 {
                        XCTAssertEqual(touch.stained, Float(k) / Float(count), accuracy: 0.0001, id)
                        XCTAssertGreaterThan(absorbed.stained, touch.stained, id)
                    }
                }
                XCTAssertEqual(last.droplets.w, 0, accuracy: 0.0001, id)
            }
        }
    }

    func testSugarIsSolidAndBreaksOnlyUnderPressure() throws {
        let catalog = Catalog.shared
        for item: Amount in [Amount(1, .cube), Amount(1, .tsp), Amount(2, .tsp)] {
            var cup = CoastCup(glass: .rocks)
            try cup.apply(.sugar(item), in: catalog)
            let dry = AtelierUniforms(CoastMotion.still(cup, catalog: catalog))
            XCTAssertEqual(dry.volume, 0)
            XCTAssertEqual(dry.sugar, 1)
            XCTAssertEqual(dry.sweetener?.damp, 0)
            try cup.apply(.pour("angostura_bitters", 1.6), in: catalog)
            var crushed = cup
            try crushed.apply(.muddle, in: catalog)
            var stroke = CoastMotion(before: cup, after: crushed, move: .muddle, start: 0, phase: .pressing)
            stroke.depth = 0.74
            let pending = AtelierUniforms(stroke.frame(at: 1, catalog: catalog))
            XCTAssertEqual(pending.cue, .muddle)
            XCTAssertEqual(pending.sweetener?.pressure, 0)
            XCTAssertEqual(pending.stained, 1, accuracy: 0.0001)
            stroke.depth = 0.96
            stroke.pressed = true
            stroke.depth = 0.48
            let lifted = AtelierUniforms(stroke.frame(at: 2, catalog: catalog))
            XCTAssertEqual(lifted.sweetener?.pressure, 1)
            XCTAssertGreaterThan(lifted.sugar, 0.5)
            try crushed.apply(.pour("bourbon", 55), in: catalog)
            let dissolved = AtelierUniforms(CoastMotion.still(crushed, catalog: catalog))
            XCTAssertEqual(dissolved.sugar, 0, accuracy: 0.0001)
            XCTAssertEqual(crushed.volume, 56.6, accuracy: 0.0001)
        }
    }

    func testBittersGestureStopsAtSixAndTracksDetachmentSeparatelyFromLanding() throws {
        let catalog = Catalog.shared
        var base = CoastCup(glass: .rocks)
        try base.apply(.sugar(Amount(1, .cube)), in: catalog)
        var cup = base
        try cup.apply(.pour("angostura_bitters", 0.8), in: catalog)
        var motion = CoastMotion(before: base, after: cup, move: .pour("angostura_bitters", 0.8), start: 0)
        XCTAssertEqual(motion.pipetteTouches.count, 1)
        motion.phase = .holding
        XCTAssertEqual(motion.pipetteTouches.count, 6)
        let detach = motion.pourTime(to: 0.8)
        let touch = try XCTUnwrap(motion.pipetteTouches.first)
        XCTAssertEqual(motion.amount(at: detach - 0.001), 0)
        XCTAssertEqual(motion.amount(at: detach), 0.8, accuracy: 0.0001)
        XCTAssertEqual(motion.amount(at: 40), 4.8, accuracy: 0.0001)
        let start = AtelierUniforms(motion.frame(at: detach, catalog: catalog))
        XCTAssertEqual(start.volume, 0)
        XCTAssertEqual(start.stained, 0)
        motion.phase = .released(at: detach)
        XCTAssertEqual(motion.pipetteTouches.count, 1)
        let impact = AtelierUniforms(motion.frame(at: touch, catalog: catalog))
        XCTAssertEqual(impact.droplets.x, 1, accuracy: 0.0001)
        let done = AtelierUniforms(motion.frame(at: motion.duration, catalog: catalog))
        XCTAssertEqual(done.stained, 0.5, accuracy: 0.0001)
        XCTAssertEqual(done.volume, Float(0.8 / cup.capacity), accuracy: 0.0001)

        var long = CoastMotion(before: base, after: cup, move: .pour("angostura_bitters", 45), start: 0, phase: .holding)
        XCTAssertFalse(long.usesPipette)
        long.move = .pour("angostura_bitters", 1)
        long.phase = .released(at: 0.36)
        XCTAssertFalse(long.usesPipette)
        XCTAssertTrue(long.pipetteTouches.isEmpty)
    }

    func testFluteIntegratesItsBowlAndAccountsForTheSubmergedCube() throws {
        let rig = AtelierVessel.flute.rig
        var empty = AtelierUniforms(AtelierFrame(glass: .flute))
        var submerged = empty
        submerged.sweetener = AtelierSugar(Amount(1, .cube))
        var previous = rig.bottom
        for i in 0...180 {
            empty.volume = Float(i) / 180
            submerged.volume = empty.volume
            let y = submerged.fluteSurface
            XCTAssertGreaterThanOrEqual(y, previous)
            if i == 0 { XCTAssertEqual(y, rig.bottom) }
            if i == 102 {
                XCTAssertGreaterThan(y, empty.fluteSurface)
                XCTAssertEqual((y - rig.bottom) / (rig.rim - rig.bottom), 0.593, accuracy: 0.005)
            }
            if i == 180 {
                XCTAssertEqual(y, rig.bottom + (rig.rim - rig.bottom) * submerged.fill, accuracy: 0.0001)
            }
            previous = y
        }
    }

    func testLowOldFashionedKeepsThePeelAndCherryAboveTheIce() throws {
        let catalog = Catalog.shared
        let recipe = try XCTUnwrap(catalog.recipe("old_fashioned"))
        let practice = try XCTUnwrap(CoastPractice(recipe, catalog: catalog))
        let cup = practice.target
        let book = try XCTUnwrap(AtelierIce.load())
        let scene = AtelierUniforms(CoastMotion.still(cup, catalog: catalog))
        let data = scene.packed(width: 540, samples: 1, iceBook: book)
        XCTAssertEqual(cup.ice, .bigCube)
        XCTAssertGreaterThan(data[321], data[47] + 0.1)
        XCTAssertGreaterThan(data[357], data[321])
        XCTAssertGreaterThan(data[358], 0)
        XCTAssertLessThan(hypot(data[356], data[358]) + 0.174, scene.vessel.rig.outer)
        let board = try storyboard("old_fashioned")
        let film = try XCTUnwrap(AtelierSequence(board))
        let print = film.frame(at: board.duration).packed(width: 540, samples: 1, iceBook: book)
        XCTAssertEqual(print[356], data[356], accuracy: 0.001)
        XCTAssertEqual(print[358], data[358], accuracy: 0.001)
        XCTAssertGreaterThan(print[357], print[47])
        let plain = AtelierUniforms(AtelierFrame(glass: .rocks, ice: .bigCube, fill: 0.6, garnishes: [.orangeSlice]))
        let other = plain.packed(width: 540, samples: 1, iceBook: book)
        XCTAssertEqual(other[321], 0)
        XCTAssertEqual(other[357], 0)
    }

    func testSparklingIngredientsMatchThePracticeGlass() throws {
        let catalog = Catalog.shared
        for id in ["mimosa", "champagne_cocktail", "seelbach", "green_tea_shot", "whiskey_ginger", "negroni"] {
            let recipe = try XCTUnwrap(catalog.recipe(id))
            let practice = try XCTUnwrap(CoastPractice(recipe, catalog: catalog), id)
            let board = try storyboard(id)
            let film = try XCTUnwrap(AtelierSequence(board), id)
            let final = film.frame(at: board.duration)
            let live = CoastPigment(practice.target, catalog: catalog)
            XCTAssertEqual(final.fizz, Float(live.fizz), accuracy: 0.001, id)
            if id == "negroni" { XCTAssertEqual(final.fizz, 0) }
            else { XCTAssertGreaterThan(final.fizz, 0, id) }
        }
    }

    func testMosquitoUsesItsOwnCandiedGingerPick() throws {
        let board = try storyboard("mosquito")
        let film = try XCTUnwrap(AtelierSequence(board))
        let final = film.frame(at: board.duration)
        XCTAssertEqual(final.decoration, Garnish.candiedGinger.atelierBit)
        XCTAssertNotEqual(final.decoration, 0)
        XCTAssertNotEqual(final.decoration, Garnish.olive.atelierBit)
    }

    func testDropAndHandPressLeaveDryMintAtTheBase() {
        for glass in [Glassware.highball, .rocks, .collins] {
            var frame = AtelierFrame(glass: glass, action: .dropMint(progress: 0.42), mintLeaves: 1)
            frame.mintCount = 48
            let falling = AtelierUniforms(frame)
            XCTAssertEqual(falling.mintCount, 16)
            XCTAssertEqual(falling.cue, .add)
            XCTAssertEqual(falling.mint, 0.42, accuracy: 0.001)
            XCTAssertEqual(falling.volume, 0)
            frame.action = .pressMint(depth: 0.91)
            let pressing = AtelierUniforms(frame)
            XCTAssertEqual(pressing.cue, .muddle)
            XCTAssertEqual(pressing.handMint, 0.91, accuracy: 0.001)
            XCTAssertEqual(pressing.volume, 0)
            frame.action = .muddle(progress: 0.5)
            XCTAssertEqual(AtelierUniforms(frame).localTime, 2.3, accuracy: 0.001)
            frame.mintPressure = 1
            frame.ice = .cubes
            frame.garnishes = [.mint]
            let finished = AtelierUniforms(frame)
            // The muddler cannot pass through ice. The leaves and sprig are independent.
            XCTAssertEqual(finished.cue, .still)
            XCTAssertEqual(finished.mint, 1)
            XCTAssertEqual(finished.mintPressure, 1)
            XCTAssertEqual(finished.decoration, Garnish.mint.atelierBit)
        }
    }

    func testOnlyGuidedPoursUseTheBarSpoon() throws {
        for name in ["gin_tonic", "white_peach_fizz", "spritz"] {
            let board = try storyboard(name)
            let film = try XCTUnwrap(AtelierSequence(board))
            var count = 0
            for (index, beat) in board.beats.enumerated() {
                let scene = film.frame(at: board.start(of: index) + 0.5 * beat.duration)
                if scene.alongSpoon {
                    count += 1
                    XCTAssertEqual(scene.cue, .bottle)
                }
            }
            XCTAssertEqual(count, name == "spritz" ? 0 : 1, name)
        }
        let frame = AtelierFrame(
            glass: .highball, action: .pour(id: "tonic_water", color: "#F4F5EF", strength: 1, x: 0))
        XCTAssertFalse(AtelierUniforms(frame).alongSpoon)
    }

    func testCrushedMintAndCitrusArriveIndependently() throws {
        let board = try storyboard("mojito")
        let film = try XCTUnwrap(AtelierSequence(board))
        let add = try XCTUnwrap(board.beats.firstIndex { if case .add = $0.action { true } else { false } })
        let drop = film.frame(at: board.start(of: add) + 0.5 * board.beats[add].duration)
        XCTAssertEqual(drop.volume, 0)
        XCTAssertEqual(drop.mint, 0.5, accuracy: 0.001)
        let last = try XCTUnwrap(board.beats.firstIndex { $0.action == .garnish })
        let title = board.start(of: last)
        XCTAssertEqual(film.frame(at: title + board.beats[last].duration * 0.25).cue, .garnish)
        XCTAssertEqual(film.frame(at: title + board.beats[last].duration * 0.75).cue, .sprig)
    }

    func testLiveFizzFillsTheSameGlassThenBuildsTheDome() throws {
        let rig = AtelierVessel.highball.rig
        var top: Float = 0
        for ml in 0...30 {
            let frame = AtelierFrame(
                glass: .highball, fill: Double(198 + ml) / 360, foam: 0.72,
                action: .pour(id: "soda_water", color: "#E6F0F3", strength: 1, x: 0),
                crown: Double(ml) / 30)
            let scene = AtelierUniforms(frame)
            let head = try XCTUnwrap(scene.head)
            let values = scene.packed(width: 540, samples: 1, iceBook: nil)
            XCTAssertEqual(values[316], rig.outer)
            XCTAssertEqual(values[317], rig.rim)
            XCTAssertEqual(scene.pigment, .fizz)
            XCTAssertGreaterThan(head.surface + head.rise, top)
            top = head.surface + head.rise
            if head.rise > 0 { XCTAssertEqual(head.surface, rig.rim - 0.003, accuracy: 0.001) }
            if ml == 0 {
                XCTAssertEqual(head.rise, 0)
                XCTAssertEqual(head.line, 0.867, accuracy: 0.003)
            }
            XCTAssertFalse(scene.straw)
        }
        XCTAssertGreaterThan(top, rig.rim + 0.95)
        var frame = AtelierFrame(glass: .highball, fill: 228.0 / 360, foam: 0.72, crown: 1)
        for depth in [0.0, 0.25, 0.625, 1] {
            frame.time = 1.2 * depth
            frame.strawDepth = depth
            let scene = AtelierUniforms(frame)
            let head = try XCTUnwrap(scene.head)
            XCTAssertEqual(head.surface + head.rise, top, accuracy: 0.001)
            XCTAssertEqual(head.depth, Float(depth))
            XCTAssertEqual(scene.straw, depth > 0)
        }
    }

    func testAHeadRequiresTheStrainedBaseAndNoIce() throws {
        var frame = AtelierFrame(glass: .highball, fill: 198.0 / 360, foam: 0.72)
        XCTAssertNil(AtelierUniforms(frame).head)
        frame.crown = 0
        frame.action = .shake(progress: 0.03)
        XCTAssertNil(AtelierUniforms(frame).head)
        frame.action = .shake(progress: 0.4)
        XCTAssertNil(AtelierUniforms(frame).head)
        frame.action = .shake(progress: 1)
        let decanted = try XCTUnwrap(AtelierUniforms(frame).head)
        frame.action = .idle
        XCTAssertEqual(AtelierUniforms(frame).head, decanted)
        frame.ice = .cubes
        XCTAssertNil(AtelierUniforms(frame).head)
        frame.ice = .none
        frame.glass = .flute
        XCTAssertNil(AtelierUniforms(frame).head)
    }

    func testFilterAndRimAreRealOperations() throws {
        let ramos = try storyboard("ramos_gin_fizz")
        let film = try XCTUnwrap(AtelierSequence(ramos))
        let strain = try XCTUnwrap(ramos.beats.firstIndex { $0.action == .strain })
        XCTAssertTrue(film.frame(at: ramos.start(of: strain)).fineStrainer)
        XCTAssertEqual(film.frame(at: ramos.duration).cue, .straw)
        let salt = AtelierUniforms(.init(glass: .margarita, garnishes: [.saltRim], action: .garnish(progress: 0.5)))
        XCTAssertEqual(salt.cue, .rim)
        XCTAssertEqual(salt.salt, 0.5, accuracy: 0.001)
    }

    func testInvalidAmountsAndReferencesAreRejectedBeforeSolving() throws {
        let sample = try storyboard("negroni")
        for action in [
            MixingStoryboard.Action.dose(0, count: 13), .add(-1),
            .pour(0, portion: .nan, measured: false),
        ] {
            let board = MixingStoryboard(
                ingredients: sample.ingredients,
                beats: [
                    .init(action, duration: 1, step: nil, caption: ""),
                    .init(.serve, duration: 1, step: nil, caption: ""),
                ],
                drink: sample.drink, shaken: false)
            XCTAssertNil(AtelierSequence(board))
        }
    }

    func testGlassPickerReusesSmallPrints() async throws {
        guard MTLCreateSystemDefaultDevice() != nil, ProcessInfo.processInfo.thermalState != .critical else {
            throw XCTSkip("GPU unavailable")
        }
        for glass in CoastCup.glasses {
            let first = await AtelierGlass.swatch(glass)
            let second = await AtelierGlass.swatch(glass)
            let print = try XCTUnwrap(first?.cgImage)
            XCTAssertEqual(print.width, 252)
            XCTAssertEqual(print.height, 336)
            XCTAssertTrue(print === second?.cgImage)
        }
        for ice in [Ice.cubes, .bigCube, .sphere, .crushed] {
            let first = await AtelierGlass.swatch(.rocks, ice: ice)
            let second = await AtelierGlass.swatch(.rocks, ice: ice)
            let print = try XCTUnwrap(first?.cgImage)
            XCTAssertEqual(print.width, 156)
            XCTAssertEqual(print.height, 208)
            XCTAssertTrue(print === second?.cgImage)
        }
    }

    func testRecipeProofUsesTheMeasuredCupAndFinishingTouches() throws {
        var draft = RecipeDraft()
        draft.glass = .highball
        draft.ice = .none
        XCTAssertEqual(try XCTUnwrap(AtelierUniforms(proof: draft.spec(catalog: .shared))).volume, 0)
        draft.items = [EditableMeasure(RecipeItem("lemon_juice", Amount(15, .ml)))]
        let poured = try XCTUnwrap(AtelierUniforms(proof: draft.spec(catalog: .shared)))
        XCTAssertEqual(poured.volume, 15.0 / 360, accuracy: 0.001)
        draft.ice = .cubes
        draft.garnish = [.limeWheel]
        let finished = try XCTUnwrap(AtelierUniforms(proof: draft.spec(catalog: .shared)))
        XCTAssertEqual(finished.volume, 15.0 / 245, accuracy: 0.001)
        XCTAssertEqual(finished.ice, .cubes)
        XCTAssertEqual(finished.garnish, 1)
        XCTAssertNotEqual(finished.decoration, 0)
        XCTAssertEqual(finished.pigment, .mixture)
    }

    func testNativePlateExportsTransparentInk() async throws {
        guard MTLCreateSystemDefaultDevice() != nil, ProcessInfo.processInfo.thermalState != .critical else {
            throw XCTSkip("GPU unavailable")
        }
        let frame = AtelierFrame(
            glass: .highball, ice: .cubes, fill: 0.66, color: "#643AA3",
            fizz: 0.7, garnishes: [.mint], bloom: 2.5)
        let print = await AtelierGlass.snapshot(frame)
        let image = try XCTUnwrap(print?.cgImage)
        XCTAssertEqual(image.width, 960)
        XCTAssertEqual(image.height, 1280)
        XCTAssertEqual(image.alphaInfo, .premultipliedFirst)
        let bytes = try XCTUnwrap(image.dataProvider?.data)
        let pixels = try XCTUnwrap(CFDataGetBytePtr(bytes))
        func alpha(_ x: Int, _ y: Int) -> UInt8 { pixels[y * image.bytesPerRow + x * 4 + 3] }
        XCTAssertLessThan(alpha(0, 0), 5)
        XCTAssertGreaterThan(alpha(480, 860), 180)
    }
}

extension AtelierTests {
    func testTheBatchGuideUsesTheServingIceAndTheActualPourInsteadOfAFullGlass() throws {
        let ice = try XCTUnwrap(AtelierFrame(guide: .highball, ice: .cubes, drink: nil, tool: .ice(.cubes)))
        XCTAssertEqual(ice.fill, 0)
        XCTAssertEqual(ice.ice, .cubes)
        let partial = DrinkSpec(glass: .highball, look: DrinkLook(colors: ["#DCE8E4"], fill: 0.27),
                                ice: .cubes, garnish: [], seed: 42)
        let frame = try XCTUnwrap(AtelierFrame(guide: .highball, ice: .cubes, drink: partial, tool: .barSpoon))
        XCTAssertEqual(frame.fill, partial.look.fill)
        XCTAssertEqual(frame.color, "#DCE8E4")
        XCTAssertEqual(AtelierUniforms(frame).cue, .stir)
        XCTAssertEqual(AtelierUniforms(frame).handStir, 1)
        let scene = AtelierUniforms(frame)
        XCTAssertGreaterThan(abs(cos(scene.spoonAngle)), 0.7)
        let rig = scene.vessel.rig
        let pack = scene.packed(width: 540, samples: 1, iceBook: try XCTUnwrap(AtelierIce.load()))
        XCTAssertEqual((pack[47] - rig.bottom) / (rig.rim - rig.bottom), 0.27, accuracy: 0.0001)
        XCTAssertGreaterThan(pack[41] + pack[359], rig.rim + 0.5)
        XCTAssertLessThan(pack[41] + pack[359], 4.9)
        XCTAssertEqual(pack[47], scene.packed(width: 540, samples: 1, iceBook: nil)[47], accuracy: 0.0001)
        let live = AtelierUniforms(.init(glass: .highball, ice: .cubes, fill: 0.27, action: .swirl(turns: 0.3)))
        XCTAssertNil(live.illustratedLevel)
        XCTAssertEqual(live.packed(width: 540, samples: 1, iceBook: nil)[359], 0)
        XCTAssertNil(AtelierFrame(guide: .martini, ice: .none, drink: nil, tool: .ice(.cubes)))
        XCTAssertNil(AtelierFrame(guide: .teacup, ice: .hot, drink: nil, tool: .glass(.teacup)))
        for tool in [BarTool.mixingGlass, .blender, .shaker] {
            let setup = try XCTUnwrap(AtelierFrame(guide: .highball, ice: .none, drink: nil, tool: tool))
            XCTAssertEqual(setup.fill, 0)
            XCTAssertGreaterThan(tool.vignetteSize, BarTool.jigger.vignetteSize)
        }
    }

    func testStrainingShowsTheEditedGlassAlongsideTheHawthorne() throws {
        var drink = DrinkSpec(try XCTUnwrap(Catalog.shared.recipe("daiquiri")))
        drink.look = DrinkLook(colors: drink.look.colors, fill: 0.73)
        let filtered = try XCTUnwrap(AtelierFrame(guide: .coupe, ice: .none, drink: drink, tool: .strainer))
        XCTAssertEqual(filtered.glass, .coupe)
        XCTAssertEqual(filtered.ice, .none)
        XCTAssertEqual(filtered.fill, 0.73)
        XCTAssertEqual(filtered.color, drink.look.colors.last)
        XCTAssertTrue(filtered.garnishes.isEmpty)
        XCTAssertGreaterThan(BarTool.strainer.vignetteSize, 0)
    }
}
