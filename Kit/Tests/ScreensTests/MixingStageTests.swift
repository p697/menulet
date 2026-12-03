import Catalog
import Engine
import SwiftUI
import Testing

@testable import Ink
@testable import Screens

struct MixingStageTests {
    private func board(_ id: String) throws -> MixingStoryboard {
        let catalog = Catalog.shared
        let recipe = try #require(catalog.recipe(id))
        return try #require(
            MixingPlan(
                recipe: recipe,
                lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines,
                catalog: catalog)
        ).storyboard
    }

    @Test func bucketDoesNotCollideWithAnyRestingServingGlass() throws {
        for recipe in Catalog.shared.recipes {
            let board = try board(recipe.id)
            let snapshot = MixingMotion.sample(board, at: 0)
            let glass = try #require(snapshot.poses["glass"])
            let geometry = GlassGeometry.make(recipe.glass)
            let bowl = geometry.bowl.boundingRect
            let glassRect = CGRect(
                x: glass.x + (bowl.minX - 50) * glass.scale,
                y: glass.y + (bowl.minY - 134) * glass.scale,
                width: bowl.width * glass.scale, height: bowl.height * glass.scale)
            let bucket = MixingStage.bucket
            let bucketRect = CGRect(
                x: bucket.x - 34 * bucket.scale, y: bucket.y - 32 * bucket.scale,
                width: 68 * bucket.scale, height: 70 * bucket.scale)
            #expect(
                !glassRect.insetBy(dx: -8, dy: -8).intersects(bucketRect),
                "\(recipe.id): keep space between back bar and serving rim")
        }
    }

    private func placed(_ path: Path, at pose: MixingMotion.Pose) -> Path {
        path.applying(CGAffineTransform(translationX: pose.x, y: pose.y)
            .rotated(by: pose.rotation * .pi / 180).scaledBy(x: pose.scale, y: pose.scale))
    }

    @Test func parkedToolsStayInsideTheBarAndClearOfEachOther() throws {
        let safe = MixingStage.bounds.insetBy(dx: 4, dy: 4)
        let scoop = MixingToolPainter.scoopSketch
        for pose in [MixingStage.scoopRest, MixingStage.scoopDipped, MixingStage.scoopCleared] {
            for path in scoop.strokes {
                #expect(safe.contains(placed(path, at: pose).boundingRect.insetBy(dx: -1.5, dy: -1.5)))
            }
        }
        let strainer = BarToolRenderer.strainer
        let strainerBounds = (strainer.strokes + strainer.details).reduce(CGRect.null) {
            $0.union(placed($1.applying(MixingToolPainter.strainerTransform), at: MixingStage.strainer).boundingRect)
        }
        #expect(safe.contains(strainerBounds.insetBy(dx: -2, dy: -2)))
        #expect(strainerBounds.maxX + 10 < MixingStage.hooks.spoon)
        // Include the bucket handles, not just the tapered body that missed the original clipping.
        let bucketBounds = placed(Path(CGRect(x: -40, y: -34, width: 80, height: 68)), at: MixingStage.bucket).boundingRect
        #expect(safe.contains(bucketBounds))
        #expect(strainerBounds.maxY + 16 < bucketBounds.minY)
        let jigger = BarToolRenderer.jigger.fills.reduce(into: Path()) { $0.addPath($1.path) }
            .applying(CGAffineTransform(translationX: -50, y: -98).concatenating(CGAffineTransform(scaleX: 0.62, y: 0.62)))
        for recipe in Catalog.shared.recipes {
            let board = try board(recipe.id)
            let state = MixingMotion.sample(board, at: 0)
            let glass = try #require(state.poses["glass"])
            let cup = placed(GlassGeometry.make(recipe.glass).preparation.bowl.offsetBy(dx: -50, dy: -134), at: glass)
            let measure = placed(jigger, at: try #require(state.poses["jigger"]))
            #expect(cup.intersection(measure).cgPath.isEmpty, "\(recipe.id): glass and measure must not overlap")
            if board.usesMixingVessel {
                let vessel = placed(MixingVesselGeometry(vessel: board.vessel).body, at: try #require(state.poses["shaker"]))
                #expect(vessel.intersection(measure).cgPath.isEmpty, "\(recipe.id): mixing vessel and measure must not overlap")
                #expect(vessel.intersection(cup).cgPath.isEmpty, "\(recipe.id): vessels must not overlap")
            }
        }
    }

    @Test func hawthorneGrowsSmoothlyFromTheHookThenFitsTheGlass() throws {
        let plate = try #require(BarToolRenderer.strainer.fills.last).path.applying(MixingToolPainter.strainerTransform)
        #expect(plate.boundingRect.width >= 60)
        for openness in [0.0, 0.25, 0.5, 0.75, 1] {
            let projected = plate.applying(MixingStrainerGeometry(openness: openness, mouthRadius: 39, mouthDepth: 5.7).faceTransform)
            #expect(projected.boundingRect.width == plate.boundingRect.width)
        }
        for id in ["gibson", "daiquiri", "manhattan"] {
            let board = try board(id)
            for time in stride(from: 0, through: board.duration, by: 0.05) {
                let scale = try #require(MixingMotion.sample(board, at: time).poses["strainer"]).scale
                #expect(scale >= MixingStage.strainerRestScale && scale <= 1)
            }
            let hanging = try #require(MixingMotion.sample(board, at: 0).poses["strainer"])
            #expect(hanging.scale < 0.9)
            let slot = hanging.point(CGPoint(x: 0, y: -MixingToolPainter.strainerHang))
            #expect(abs(slot.y - MixingStage.hookY) < 0.001)
            for index in board.beats.indices where board.beats[index].action == .strain {
                let time = board.start(of: index) + board.beats[index].duration * 0.6
                let state = MixingMotion.sample(board, at: time)
                #expect(try #require(state.poses["strainer"]).scale == state.poses["shaker"]?.scale)
            }
        }
    }

    @Test func seatedSpringCompressesInsideTheMouthAndTheFrontRimOccludesIt() throws {
        let reference = try #require(BarToolRenderer.strainer.fills.last).path
            .applying(MixingToolPainter.strainerTransform)
        for kind in [PreparationProgram.Vessel.mixingGlass, .shaker, .pitcher] {
            let vessel = MixingVesselGeometry(vessel: kind)
            let shape = MixingStrainerGeometry(openness: 0, mouthRadius: vessel.halfWidth, mouthDepth: vessel.rim.ry)
            let plate = reference.applying(shape.faceTransform)
            #expect(shape.radius < MixingStrainerGeometry.freeSpringRadius)
            #expect(shape.radius < vessel.halfWidth - 1)
            #expect(shape.plateEdge.boundingRect.maxY > plate.boundingRect.maxY + 1)
            #expect(shape.springWall.boundingRect.maxY > vessel.rim.ry + 5,
                    "The spring extends into the glass instead of sitting above its mouth")
            let frontLip = vessel.frontRimBand(height: 1.5).offsetBy(dx: 0, dy: 1 - vessel.mouthY)
            #expect(!shape.springWall.intersection(frontLip).cgPath.isEmpty,
                    "The near glass rim must cross and hide part of the inserted spring")
            #expect(shape.springWall.boundingRect.maxY > frontLip.boundingRect.maxY + 2,
                    "Lower turns remain visible through the glass")
            #expect(!shape.coils.cgPath.isEmpty)
            let hanging = MixingStrainerGeometry(openness: 1, mouthRadius: vessel.halfWidth, mouthDepth: vessel.rim.ry)
            #expect(hanging.faceTransform == .identity)
            #expect(hanging.springWall.isEmpty && hanging.plateEdge.isEmpty)
        }
    }

    @Test func hangingSpoonClearsEveryServingBowl() throws {
        let sketch = BarToolRenderer.barSpoon
        let spoon = (sketch.strokes + sketch.details).reduce(into: Path()) { $0.addPath($1) }
            .applying(MixingToolPainter.spoonTransform)
        for recipe in Catalog.shared.recipes {
            let state = MixingMotion.sample(try board(recipe.id), at: 0)
            let cup = placed(GlassGeometry.make(recipe.glass).preparation.bowl.offsetBy(dx: -50, dy: -134),
                             at: try #require(state.poses["glass"]))
            let tool = Path(placed(spoon, at: try #require(state.poses["spoon"])).cgPath
                .copy(strokingWithWidth: 8, lineCap: .round, lineJoin: .round, miterLimit: 10))
            #expect(tool.intersection(cup).cgPath.isEmpty, "\(recipe.id): leave breathing room at the hanging spoon")
        }
    }

    @Test func jiggerMouthHasAnOvalRimWithoutACrossbar() {
        let sketch = BarToolRenderer.jigger
        let ink = sketch.strokes.reduce(into: Path()) { all, stroke in
            all.addPath(Path(stroke.cgPath.copy(strokingWithWidth: 1, lineCap: .round, lineJoin: .round, miterLimit: 10)))
        }
        let centreOfMouth = Path(CGRect(x: 40, y: 57.5, width: 20, height: 1))
        #expect(ink.intersection(centreOfMouth).cgPath.isEmpty,
                "Only the ellipse borders the opening; the steel wall must not close across it")
        #expect(sketch.fills[0].path.contains(CGPoint(x: 50, y: 70)), "Keep the opaque steel fill")
    }

    @Test func jiggerFinishesInvertedAndClearsTheShelfAndReceiver() throws {
        let art = BarToolRenderer.jigger.fills.reduce(into: Path()) { $0.addPath($1.path) }
            .applying(CGAffineTransform(translationX: -50, y: -98)
                .concatenating(CGAffineTransform(scaleX: 0.62, y: 0.62)))
        for id in ["gibson", "daiquiri", "mojito", "cosmopolitan", "b52"] {
            let board = try board(id)
            for (i, beat) in board.beats.enumerated() {
                guard case .pour(_, _, true) = beat.action else { continue }
                let start = board.start(of: i)
                for p in [0.76, 0.78, 0.80, 0.82] {
                    let state = MixingMotion.sample(board, at: start + beat.duration * p)
                    let measure = try #require(state.poses["jigger"])
                    #expect(measure.rotation > 165 && measure.rotation < 180,
                            "\(id): finish nearly vertical, opening down")
                    if p >= 0.80 {
                        #expect(!state.streams.contains { $0.source == "jigger" }, "The drain pause must not create extra liquid")
                    }
                }
                for p in stride(from: MixingJigger.approach.upperBound, through: 0.99, by: 0.01) {
                    let state = MixingMotion.sample(board, at: start + beat.duration * p)
                    let measure = try #require(state.poses["jigger"])
                    let tool = placed(art, at: measure)
                    #expect(tool.cgPath.boundingBoxOfPath.minY > MixingStage.shelf + 9, "\(id): inverted foot clears shelf")
                    let target = board.target(for: beat)
                    if target == .mixing && board.usesMixingVessel {
                        let receiver = placed(MixingVesselGeometry(vessel: board.vessel).body,
                                              at: try #require(state.poses["shaker"]))
                        #expect(tool.intersection(receiver).cgPath.isEmpty, "\(id): no tool through mixing vessel")
                    } else if target == .serving {
                        let receiver = placed(GlassGeometry.make(board.drink.glass).preparation.bowl.offsetBy(dx: -50, dy: -134),
                                              at: try #require(state.poses["glass"]))
                        #expect(tool.intersection(receiver).cgPath.isEmpty, "\(id): no tool through serving glass")
                    }
                }
            }
        }
    }

    @Test func jiggerHighlightsStayInsideTheMetal() {
        let sketch = BarToolRenderer.jigger
        for shine in sketch.shines {
            for line in InkGeometry.polylines(of: shine, spacing: 1) {
                for point in line.points {
                    #expect(sketch.fills.contains { $0.path.contains(point) }, "Highlight escapes the cup at \(point)")
                }
            }
        }
    }

    @Test func transparentVesselsHaveOpenMouthContoursAndCurvedHeels() {
        for vessel in [PreparationProgram.Vessel.shaker, .mixingGlass, .pitcher, .blender] {
            let geometry = MixingVesselGeometry(vessel: vessel)
            var closed = false
            var curved = false
            geometry.outline.forEach { element in
                if case .closeSubpath = element { closed = true }
                if case .quadCurve = element { curved = true }
            }
            #expect(!closed && curved)
            #expect(geometry.body.contains(CGPoint(x: 0, y: geometry.heelY + 2)))
            #expect(!geometry.body.contains(CGPoint(x: geometry.halfWidth + 1, y: 0)))
            #expect(
                !geometry.interior.contains(CGPoint(x: 0, y: geometry.heelY + 2)),
                "Liquid must not fill the glass heel")
            #expect(geometry.interior.contains(CGPoint(x: 0, y: geometry.heelY - 6)))
        }
    }

    @Test func dryServingIceUsesSupportedRestingPositionsAfterTheScoopReturns() throws {
        for id in ["oolong_hai", "gin_tonic", "john_collins", "white_peach_fizz"] {
            let board = try board(id)
            let event = try #require(board.beats.firstIndex {
                $0.action == .ice && board.target(for: $0) == .serving
            })
            let time = board.start(of: event) + board.beats[event].duration * 0.99
            #expect(board.frame(at: time).liquids.reduce(0) { $0 + $1.serving } == 0)
            let snapshot = MixingMotion.sample(board, at: time)
            let glass = try #require(snapshot.poses["glass"])
            let cubes = snapshot.ice.filter { $0.target == "glass" && $0.landed }
            let crystals = MixingServingIce.crystals(for: board.drink)
            #expect(cubes.count == crystals.count)
            for cube in cubes {
                let crystal = crystals[cube.id - 100]
                #expect(cube.size == crystal.size)
                let expected = glass.point(crystal.position(fill: 0))
                #expect(hypot(cube.pose.x - expected.x, cube.pose.y - expected.y) < 0.01)
            }
        }
    }

    @Test func stirredIceCirculatesTogetherInsideTheWorkingVessel() throws {
        for id in ["dry_martini", "manhattan", "negroni", "mojito", "gin_tonic", "john_collins", "white_peach_fizz"] {
            let board = try board(id)
            let event = try #require(board.beats.firstIndex { $0.action == .stir })
            let beat = board.beats[event]
            let a = MixingMotion.sample(board, at: board.start(of: event) + beat.duration * 0.34)
            let b = MixingMotion.sample(board, at: board.start(of: event) + beat.duration * 0.51)
            let destination = board.target(for: beat) == .mixing ? "shaker" : "glass"
            let indices = a.ice.indices.filter { a.ice[$0].landed && a.ice[$0].target == destination }
            #expect(!indices.isEmpty)
            if ["gin_tonic", "john_collins", "white_peach_fizz"].contains(id) {
                #expect(indices.count == MixingServingIce.crystals(for: board.drink).count)
                #expect(indices.allSatisfy { a.ice[$0].size == b.ice[$0].size })
            }
            for i in indices {
                let first = a.ice[i].pose
                let second = b.ice[i].pose
                #expect(
                    hypot(first.x - second.x, first.y - second.y) > 1.0, "\(id) ice \(i) must follow stirring"
                )
                #expect(
                    abs(first.rotation - second.rotation) > 0.5, "\(id) ice \(i) should turn with the current"
                )
            }
        }
    }

    @Test func servedIceMatchesDetailGeometryWithoutReplacingParticles() throws {
        for id in ["oolong_hai", "gin_tonic", "john_collins", "negroni", "godfather", "mojito"] {
            let board = try board(id)
            let geometry = GlassGeometry.make(board.drink.glass).preparation
            let surface = try #require(DrinkIce.restingSurface(spec: board.drink, geometry: geometry))
            let detail = DrinkIce.layout(spec: board.drink, geometry: geometry, surface: surface)
            let end = MixingMotion.sample(board, at: board.duration)
            let glass = try #require(end.poses["glass"])
            let particles = end.ice.filter { $0.target == "glass" && $0.id >= 100 }
            #expect(particles.count == detail.count, "\(id) must use the detail illustration's ice count")
            for (particle, piece) in zip(particles, detail) {
                let expected = glass.point(CGPoint(x: piece.center.x - 50, y: piece.center.y - 134))
                #expect(hypot(particle.pose.x - expected.x, particle.pose.y - expected.y) < 0.01, "\(id)")
                #expect(abs(particle.size - piece.side) < 0.001)
                #expect(abs(particle.pose.rotation - glass.rotation - piece.angle * 180 / .pi) < 0.001)
                #expect(abs(particle.pose.scale - glass.scale) < 0.001)
            }
            for fraction in [0.0, 0.25, 0.5, 0.75] {
                let earlier = MixingMotion.sample(board, at: board.duration * fraction).ice.filter { $0.id >= 100 }
                #expect(earlier.map(\.id) == particles.map(\.id))
                #expect(earlier.map(\.size) == particles.map(\.size), "Ice must not grow or be exchanged at serving")
            }
        }
    }

    @Test func sidecarDoesNotShareTheTinsPlaceOnTheCounter() throws {
        let state = MixingMotion.sample(try board("porn_star_martini"), at: 0)
        let sidecar = try #require(state.poses["sidecar"])
        let tin = try #require(state.poses["lid"])
        let shot = GlassGeometry.make(.shot).rim.rx * sidecar.scale
        #expect(sidecar.x + shot + 4 < tin.x - 37 * tin.scale, "The champagne sidecar stands clear of the parked tin")
    }

    /// Bottles stand on the shelf, glasses and tools on the counter, and the hanging tools on their hooks.
    @Test func nothingRestsInMidAir() throws {
        for recipe in Catalog.shared.recipes {
            let board = try board(recipe.id)
            let opening = MixingMotion.sample(board, at: 0)
            for (i, item) in board.ingredients.enumerated() where !item.isSolid {
                let bottle = try #require(opening.poses["bottle.\(i)"])
                let outlet = MixingMotion.bottleOutlet(item.vessel)
                #expect(abs(bottle.y + (98 - outlet.y) * bottle.scale - MixingStage.shelf) < 0.001, "\(recipe.id) bottle \(i)")
                #expect(bottle.rotation == 0)
            }
            #expect(opening.poses["glass"]?.y == MixingStage.standing, "\(recipe.id) glass")
            let jigger = try #require(opening.poses["jigger"])
            #expect(abs(jigger.y + MixingJigger.foot * jigger.scale - MixingStage.standing) < 0.001, "\(recipe.id) jigger")
            let bucket = try #require(opening.poses["ice.bucket"])
            #expect(abs(bucket.y + 33 * bucket.scale - MixingStage.standing) < 1, "\(recipe.id) bucket")
            if board.shaken {
                let tin = try #require(opening.poses["lid"])
                #expect(abs(tin.y + MixingToolPainter.tinBase * tin.scale - MixingStage.standing) < 0.001 && tin.rotation == 180,
                        "\(recipe.id): the tin stands mouth up")
            }
            if [PreparationProgram.Vessel.shaker, .mixingGlass, .pitcher].contains(board.vessel) {
                #expect(opening.poses["strainer"] == MixingStage.strainer, "\(recipe.id) strainer")
                let vessel = try #require(opening.poses["shaker"])
                let bottom = MixingVesselGeometry(vessel: board.vessel).bottomY
                #expect(abs(vessel.y + bottom * vessel.scale - MixingStage.standing) < 0.001, "\(recipe.id) vessel")
            }
            for (key, length, hook) in [("spoon", MixingToolPainter.spoonLength, MixingStage.hooks.spoon),
                                        ("muddler", MixingToolPainter.muddlerLength, MixingStage.hooks.muddler)] {
                let tool = try #require(opening.poses[key])
                #expect(tool.x == hook && abs(tool.y - length * tool.scale - MixingStage.hookY) < 0.001,
                        "\(recipe.id) \(key) hangs from its hook")
            }
        }
    }

    @Test func mixingGlassPoursFromItsVisibleRim() throws {
        let board = try board("dry_martini")
        let event = try #require(board.beats.firstIndex { $0.action == .strain })
        let state = MixingMotion.sample(
            board, at: board.start(of: event) + board.beats[event].duration * 0.6)
        let vessel = try #require(state.poses["shaker"])
        let stream = try #require(state.streams.first { $0.source == "shaker" })
        let lip = vessel.point(MixingVesselGeometry(vessel: .mixingGlass).outlet)
        #expect(hypot(stream.from.x - lip.x, stream.from.y - lip.y) < 0.00001)
    }

    @Test func levelSurfaceHasWidthAndFallsMonotonicallyAsAVesselEmpties() {
        for vessel in [PreparationProgram.Vessel.shaker, .mixingGlass, .pitcher, .bowl, .blender] {
            let geometry = MixingVesselGeometry(vessel: vessel)
            for angle in [0.0, -45, -95, -115] {
                let full = MixingLiquidSurface(polygon: geometry.polygon, angle: angle, fraction: 0.7)
                let low = MixingLiquidSurface(polygon: geometry.polygon, angle: angle, fraction: 0.15)
                #expect(full.level.isFinite && low.level.isFinite)
                #expect(full.right > full.left && low.right > low.left)
                #expect(low.level > full.level)
            }
        }
    }
}
