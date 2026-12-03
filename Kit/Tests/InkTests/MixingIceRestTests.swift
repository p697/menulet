import Catalog
import SwiftUI
import Testing
@testable import Ink

@MainActor @Suite struct MixingIceRestTests {
    private func outline(_ path: Path) -> [CGPoint] {
        InkGeometry.polylines(of: path, spacing: 0.25).flatMap(\.points)
    }

    @Test func emptyGlassIceTouchesTheFloorOrEarlierIce() {
        for glass in [Glassware.highball, .collins, .rocks] {
            let geometry = GlassGeometry.make(glass).preparation
            let spec = DrinkSpec(glass: glass, look: DrinkLook(colors: ["#C08A3E"], fill: 0.88),
                                 ice: .cubes, garnish: [], seed: 18)
            let crystals = MixingServingIce.crystals(for: spec)
            let floor = outline(geometry.bowl).filter { $0.y > geometry.liquidBottom - 5 }
            let layers = geometry.liquidBottom - geometry.liquidTop > geometry.rim.rx * 2.4 ? 2 : crystals.count
            var deposited: [Path] = []
            for (i, crystal) in crystals.enumerated() {
                let at = crystal.position(fill: 0)
                let path = DrinkIce.piece(center: CGPoint(x: at.x + 50, y: at.y + 134),
                    side: crystal.size, angle: crystal.angle * .pi / 180).shape
                let points = outline(path)
                let supports = floor + deposited.flatMap { outline($0) }
                let gap = points.map { p in supports.map { hypot(p.x - $0.x, p.y - $0.y) }.min()! }.min()!
                #expect(gap < 0.7, "\(glass) cube \(i) needs visible support; gap \(gap)")
                for (j, previous) in deposited.enumerated() where j % layers == i % layers {
                    let penetration = points.filter { previous.contains($0) }.count
                    #expect(penetration < 5, "\(glass) cube \(i) must not intersect its support")
                }
                deposited.append(path)
            }
        }
    }

    @Test func everyRecipeKeepsIceAtItsDryContactsWithoutLiquid() {
        for recipe in Catalog.shared.recipes {
            for crystal in MixingServingIce.crystals(for: DrinkSpec(recipe)) {
                #expect(crystal.position(fill: 0) == crystal.dry, "\(recipe.id): no buoyancy in an empty glass")
                let filled = crystal.position(fill: 1)
                #expect(hypot(filled.x - crystal.center.x, filled.y - crystal.center.y) < 0.000001)
            }
        }
    }

    @Test func liquidOnlyLoosensSubmergedLayersWithoutJumps() {
        let spec = DrinkSpec(glass: .highball, look: DrinkLook(colors: ["#C08A3E"], fill: 0.88),
                             ice: .cubes, garnish: [], seed: 18)
        for crystal in MixingServingIce.crystals(for: spec) {
            let dry = crystal.position(fill: 0)
            #expect(dry == crystal.position(fill: 0.04))
            var previous = dry
            for step in 1...1000 {
                let current = crystal.position(fill: Double(step) / 1000)
                #expect(hypot(current.x - previous.x, current.y - previous.y) < 0.4)
                #expect(current.y <= dry.y + 0.01)
                previous = current
            }
            #expect(previous == crystal.center)
        }
    }
}
