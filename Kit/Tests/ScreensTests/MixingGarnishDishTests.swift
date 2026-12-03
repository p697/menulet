import Catalog
import Engine
import SwiftUI
import Testing

@testable import Ink
@testable import Screens

struct MixingGarnishDishTests {
    private func board(_ recipe: Recipe) throws -> MixingStoryboard {
        let catalog = Catalog.shared
        return try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines,
            catalog: catalog)).storyboard
    }

    @Test func allCatalogGarnishesRestInTheWellWithoutSharingSlots() throws {
        for recipe in Catalog.shared.recipes {
            let board = try board(recipe)
            let state = MixingMotion.sample(board, at: 0)
            let geometry = GlassGeometry.make(recipe.glass)
            var footprints: [CGRect] = []
            for (i, garnish) in board.drink.garnish.enumerated() where MixingGarnishDish.holds(garnish) {
                let pose = try #require(state.poses["garnish.\(i)"])
                let destination = MixingGarnishGeometry.placement(garnish, index: i, garnishes: board.drink.garnish,
                    geometry: geometry, surface: geometry.rim.center.y)
                let local = MixingGarnishDish.footprint(garnish, geometry: geometry, onLeft: destination.x < geometry.rim.center.x)
                let bounds = local.applying(CGAffineTransform(translationX: pose.x, y: pose.y).scaledBy(x: pose.scale, y: pose.scale))
                #expect(bounds.minX >= MixingGarnishDish.well.minX, "\(recipe.id): left plate edge")
                #expect(bounds.maxX <= MixingGarnishDish.well.maxX, "\(recipe.id): right plate edge")
                #expect(Path(ellipseIn: MixingGarnishDish.well).contains(CGPoint(x: bounds.midX, y: bounds.maxY)),
                        "\(recipe.id): the food must touch the well")
                for other in footprints { #expect(!bounds.intersects(other), "\(recipe.id): separate garnish slots") }
                footprints.append(bounds)
            }
            // The enlarged ceramic dish must still clear the serving glass and the ice bucket.
            let dish = Path(MixingGarnishDish.rim)
            let glass = try #require(state.poses["glass"])
            let bowl = geometry.preparation.bowl.offsetBy(dx: -50, dy: -134)
                .applying(CGAffineTransform(translationX: glass.x, y: glass.y).scaledBy(x: glass.scale, y: glass.scale))
            #expect(dish.intersection(bowl).cgPath.isEmpty, "\(recipe.id): dish must clear glass")
            for stroke in geometry.preparation.strokes {
                let ink = Path(stroke.cgPath.copy(strokingWithWidth: 1.5, lineCap: .round, lineJoin: .round, miterLimit: 10))
                    .offsetBy(dx: -50, dy: -134)
                    .applying(CGAffineTransform(translationX: glass.x, y: glass.y).scaledBy(x: glass.scale, y: glass.scale))
                #expect(Path(ellipseIn: MixingGarnishDish.rim).intersection(ink).cgPath.isEmpty,
                        "\(recipe.id): dish must clear the glass stem and foot too")
            }
            #expect(MixingGarnishDish.rim.minX > MixingStage.bucket.x + 34 * MixingStage.bucket.scale)
        }
    }

    @Test func onionFruitAndLimeSkinActuallyMeetThePlate() throws {
        let gibson = try #require(Catalog.shared.recipe("gibson"))
        let geometry = GlassGeometry.make(gibson.glass)
        let board = try board(gibson)
        let onion = try #require(MixingMotion.sample(board, at: 0).poses["garnish.0"])
        // Last onion on the inclined pick, using the fruit's lower curve, not the shaft.
        let radius = min(4.0, geometry.rim.rx * 0.17) * 0.93
        let onionBottom = onion.point(CGPoint(x: MixingGarnishDish.pickHalfWidth(geometry, progress: 0) * 0.34, y: 1.02 + radius * 0.91))
        #expect(onion.scale >= 0.8, "Keep pearl onions legible instead of shrinking the whole pick")
        #expect(abs(onionBottom.y - (MixingGarnishDish.center.y + 1.5)) < 0.8)

        let lime = MixingGarnishDish.home(.limeWheel, index: 0, garnishes: [.limeWheel], geometry: geometry)
        let r = min(max(geometry.rim.rx * 0.4, 7.2), 12.5)
        let skin = Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
            .applying(CGAffineTransform(scaleX: 0.82, y: 1)
                .concatenating(CGAffineTransform(rotationAngle: -0.2))
                .concatenating(CGAffineTransform(translationX: 1, y: -r * 0.57)))
            .applying(MixingGarnishDish.presentation(.limeWheel, progress: 0))
        let skinBottom = lime.point(CGPoint(x: skin.cgPath.boundingBoxOfPath.midX, y: skin.cgPath.boundingBoxOfPath.maxY))
        #expect(abs(skinBottom.y - (MixingGarnishDish.center.y + 1.5)) < 0.3)
    }

    @Test func garnishPlateDoesNotReserveSpaceForARimCoating() {
        let geometry = GlassGeometry.make(.martini)
        let single = MixingGarnishDish.home(.limeWheel, index: 0, garnishes: [.limeWheel], geometry: geometry)
        let rimmed = MixingGarnishDish.home(.limeWheel, index: 1, garnishes: [.saltRim, .limeWheel], geometry: geometry)
        #expect(single == rimmed)
        #expect(!MixingGarnishDish.holds(.saltRim))
        #expect(!MixingGarnishDish.holds(.sugarRim))
    }

    @Test func pickupUnfoldsContinuouslyAndPreservesFinishedGlassArtwork() throws {
        for garnish in Garnish.allCases where MixingGarnishDish.holds(garnish) {
            #expect(MixingGarnishDish.presentation(garnish, progress: 1) == .identity)
            var last = MixingGarnishDish.presentation(garnish, progress: 0)
            for p in stride(from: 0.001, through: 1, by: 0.001) {
                let next = MixingGarnishDish.presentation(garnish, progress: p)
                #expect(abs(next.a - last.a) < 0.02 && abs(next.b - last.b) < 0.02)
                #expect(abs(next.c - last.c) < 0.02 && abs(next.d - last.d) < 0.02)
                last = next
            }
        }
        for id in ["gibson", "mojito", "mai_tai"] {
            let recipe = try #require(Catalog.shared.recipe(id)), board = try board(recipe)
            let beat = try #require(board.beats.firstIndex { $0.action == .garnish })
            let before = MixingMotion.sample(board, at: board.start(of: beat) - 0.01)
            let initial = MixingMotion.sample(board, at: 0)
            for i in board.drink.garnish.indices {
                #expect(initial.poses["garnish.\(i)"]?.x == before.poses["garnish.\(i)"]?.x)
                #expect(initial.poses["garnish.\(i)"]?.y == before.poses["garnish.\(i)"]?.y)
            }
        }
    }
}
