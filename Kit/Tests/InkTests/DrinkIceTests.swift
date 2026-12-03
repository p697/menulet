import Catalog
import SwiftUI
import Testing
@testable import Ink

@MainActor @Suite struct DrinkIceTests {
    private func layout(_ id: String) throws -> DrinkLayout {
        let recipe = try #require(Catalog.shared.recipe(id))
        return DrinkLayout(spec: DrinkSpec(recipe), size: CGSize(width: 100, height: 140))
    }

    @Test func finishedIceFitsInsideAllBundledClearGlasses() {
        for recipe in Catalog.shared.recipes where recipe.ice != .none && recipe.ice != .hot {
            let layout = DrinkLayout(spec: DrinkSpec(recipe), size: CGSize(width: 100, height: 140))
            guard !layout.opaque else { continue }
            #expect(!layout.ice.isEmpty, "\(recipe.id)")
            for piece in layout.ice {
                #expect(piece.side.isFinite && piece.side > 1)
                let points = InkGeometry.polylines(of: piece.shape, spacing: 1).flatMap(\.points)
                #expect(points.allSatisfy { layout.geometry.bowl.contains($0) },
                        "\(recipe.id): fit the complete ice silhouette before clipping")
            }
        }
    }

    @Test func highballsHaveSubstantialIceAcrossTheLiquidColumn() throws {
        for id in ["gin_tonic", "john_collins", "white_peach_fizz"] {
            let layout = try layout(id), surface = try #require(layout.surface)
            let bounds = layout.ice.reduce(CGRect.null) { $0.union($1.shape.boundingRect) }
            #expect((4...6).contains(layout.ice.count))
            #expect(layout.ice.allSatisfy { $0.side > surface.rx * 0.95 })
            #expect(bounds.width > surface.rx * 1.5)
            #expect(bounds.height > (layout.geometry.liquidBottom - surface.center.y) * 0.80)
            #expect(layout.geometry.liquidBottom - bounds.maxY < 7)
            #expect(layout.ice.allSatisfy { !$0.top.isEmpty && !$0.sideFace.isEmpty })
        }
    }

    @Test func sphericalAndCubicalLargeIceStayDistinct() throws {
        for id in ["godfather", "rusty_nail"] {
            let layout = try layout(id), piece = try #require(layout.ice.first)
            #expect(layout.ice.count == 1 && piece.sphere)
            #expect(piece.top.isEmpty && piece.sideFace.isEmpty)
            #expect(abs(piece.shape.boundingRect.width / piece.shape.boundingRect.height - 1) < 0.05)
            #expect(piece.side > layout.geometry.rim.rx * 1.2)
        }
        for id in ["old_fashioned", "negroni"] {
            let layout = try layout(id), piece = try #require(layout.ice.first)
            #expect(layout.ice.count == 1 && !piece.sphere)
            #expect(!piece.top.isEmpty && !piece.sideFace.isEmpty)
        }
    }

    @Test func crushedIceOccupiesTheDrinkInsteadOfFloatingAsSparseDots() throws {
        let layout = try layout("mojito")
        let surface = try #require(layout.surface)
        #expect(layout.ice.count >= 24)
        let bounds = layout.ice.reduce(CGRect.null) { $0.union($1.shape.boundingRect) }
        #expect(bounds.height > (layout.geometry.liquidBottom - surface.center.y) * 0.85)
        #expect(bounds.width > surface.rx * 1.6)
        #expect(layout.ice.map(\.side).max()! > layout.ice.map(\.side).min()! * 1.2)
    }
}
