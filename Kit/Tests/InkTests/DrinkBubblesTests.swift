import Catalog
import SwiftUI
import Testing
@testable import Ink

@MainActor @Suite struct DrinkBubblesTests {
    private func sparkling() throws -> DrinkSpec {
        DrinkSpec(try #require(Catalog.shared.recipe("gin_tonic")))
    }

    @Test func distributionStaysFixedAcrossPreviewAndExportSizes() throws {
        let spec = try sparkling()
        let small = DrinkLayout(spec: spec, size: CGSize(width: 100, height: 140)).bubbles
        let large = DrinkLayout(spec: spec, size: CGSize(width: 400, height: 560)).bubbles
        #expect(!small.isEmpty && small.count == large.count)
        for (a, b) in zip(small, large) {
            #expect(a.center == b.center && a.radius == b.radius && a.filled == b.filled)
        }
        #expect(small.contains { $0.filled } && small.contains { !$0.filled })
        #expect(Set(small.map { $0.radius }).count > 3)
        #expect(Set(small.map { Int($0.center.x / 2) }).count > 4,
                "气泡横向分布应错落，不能退回两条整齐的直列")
    }

    @Test func bubblesRequireSparklingLiquidAndAVisibleInterior() throws {
        var spec = try sparkling()
        let size = CGSize(width: 100, height: 140)
        let sparklingLook = spec.look
        spec.look = DrinkLook(colors: sparklingLook.colors, bubbles: false)
        #expect(DrinkLayout(spec: spec, size: size).bubbles.isEmpty)
        spec.look = sparklingLook
        for pour in [0.0, 0.1, 0.6] {
            spec.pour = pour
            #expect(DrinkLayout(spec: spec, size: size).bubbles.isEmpty)
        }
        spec.pour = 1
        spec.glass = .julep
        #expect(DrinkLayout(spec: spec, size: size).bubbles.isEmpty)
    }

    @Test func bubblesRemainBelowTheSurfaceThroughThePour() throws {
        var spec = try sparkling()
        for glass in [Glassware.highball, .collins, .flute, .rocks] {
            spec.glass = glass
            for pour in stride(from: 0.65, through: 1.0, by: 0.05) {
                spec.pour = pour
                let layout = DrinkLayout(spec: spec, size: CGSize(width: 100, height: 140))
                let surface = try #require(layout.surface)
                #expect(layout.bubbles.count < 100)
                for bubble in layout.bubbles {
                    #expect(bubble.radius > 0 && bubble.radius.isFinite)
                    #expect(bubble.center.y - bubble.radius > surface.center.y)
                    #expect(bubble.center.y + bubble.radius < layout.geometry.liquidBottom)
                }
            }
        }
    }
}
