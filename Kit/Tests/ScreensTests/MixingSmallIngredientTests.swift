import Catalog
import Engine
import SwiftUI
import Testing
@testable import Ink
@testable import Screens

struct MixingSmallIngredientTests {
    private func board(_ id: String) throws -> MixingStoryboard {
        let catalog = Catalog.shared
        let recipe = try #require(catalog.recipe(id))
        return try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines,
            catalog: catalog)).storyboard
    }
    private func local(_ point: CGPoint, parent: MixingMotion.Pose) -> CGPoint {
        let x = (point.x - parent.x) / parent.scale, y = (point.y - parent.y) / parent.scale
        let angle = -parent.rotation * .pi / 180
        return CGPoint(x: x * cos(angle) - y * sin(angle), y: x * sin(angle) + y * cos(angle))
    }
    @Test func opaqueArtworkDoesNotFlattenPreparationVolume() {
        for glass in [Glassware.julep, .copperMug, .tiki, .teacup] {
            let art = GlassGeometry.make(glass), physical = art.preparation
            #expect(physical.liquidBottom - physical.liquidTop > 25)
            #expect(physical.bowl.contains(CGPoint(x: 50, y: physical.liquidBottom - 12)))
            #expect(art.rim.center == physical.rim.center)
            #expect(art.opaqueBody != nil && physical.opaqueBody != nil)
        }
    }
    @Test func additionsSettleBelowTheRimInsideTheirVessel() throws {
        for id in ["mint_julep", "mojito", "caipirinha", "gin_basil_smash"] {
            let board = try board(id)
            let geometry = GlassGeometry.make(board.drink.glass).preparation
            for (event, beat) in board.beats.enumerated() {
                guard case .add = beat.action else { continue }
                let snapshot = MixingMotion.sample(board, at: board.start(of: event) + beat.duration)
                let particles = snapshot.solids.filter { $0.introducedAt == event }
                #expect(!particles.isEmpty)
                for particle in particles {
                    let parent = try #require(snapshot.poses[particle.target])
                    let point = local(CGPoint(x: particle.pose.x, y: particle.pose.y), parent: parent)
                    #expect(particle.landed)
                    if particle.target == "glass" {
                        #expect(point.y + 134 > geometry.rim.center.y + 25)
                        #expect(geometry.bowl.contains(CGPoint(x: point.x + 50, y: point.y + 134)))
                    } else { #expect(point.y > 0) }
                }
            }
        }
    }
    @Test func syrupStandInPoursInsteadOfFallingAsSugar() throws {
        let catalog = Catalog.shared
        let recipe = try #require(catalog.recipe("mint_julep"))
        let pantry = Pantry(owned: ["simple_syrup", "mint", "bourbon"])
        let board = try #require(MixingPlan(recipe: recipe,
            lines: Matcher(catalog: catalog).match(recipe, pantry: pantry).lines, catalog: catalog)).storyboard
        let syrup = try #require(board.ingredients.firstIndex { $0.identity == "simple_syrup" })
        #expect(!board.ingredients[syrup].isSolid)
        #expect(board.beats.contains { if case .pour(syrup, _, _) = $0.action { true } else { false } })
        #expect(!board.beats.contains { $0.action == .add(syrup) })
    }

    @Test func looseLeavesMoveWithStirringAndRemainInsideTheGlass() throws {
        for id in ["mint_julep", "mojito"] {
            let board = try board(id)
            let event = try #require(board.beats.firstIndex { $0.action == .stir })
            let start = board.start(of: event), duration = board.beats[event].duration
            let a = MixingMotion.sample(board, at: start + duration * 0.34)
            let b = MixingMotion.sample(board, at: start + duration * 0.51)
            let leaves = a.solids.indices.filter { board.ingredients[a.solids[$0].ingredient!].vessel == .leaf }
            #expect(!leaves.isEmpty)
            #expect(leaves.contains { hypot(a.solids[$0].pose.x - b.solids[$0].pose.x,
                                            a.solids[$0].pose.y - b.solids[$0].pose.y) > 1 })
        }
    }
}
