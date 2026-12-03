import SwiftUI
import Testing
@testable import Ink

@MainActor @Suite struct MixingIceArtworkTests {
    @Test func tutorialCrystalsUseFinishedDrinkFacetsWithinTheirExistingSize() {
        for (size, id, sphere) in [(23.0, 0, false), (22, 100, false), (35, 100, false),
                                   (35, 100, true), (13, 100, false), (11, 101, false)] {
            let art = MixingIcePainter.artwork(size: size, id: id, sphere: sphere)
            let expected = DrinkIce.piece(center: .zero, side: size, angle: 0,
                sphere: sphere, crushed: size <= 14, variant: id)
            #expect(art.crystal.shape == expected.shape)
            #expect(art.crystal.top == expected.top)
            #expect(art.crystal.sideFace == expected.sideFace)
            #expect(art.crystal.highlight == expected.highlight)
            #expect(CGRect(x: -size / 2, y: -size / 2, width: size, height: size)
                .contains(art.crystal.shape.boundingRect))
            #expect(!art.outline.isEmpty)
            #expect(art.crystal.sphere == sphere)
            if size > 14 {
                #expect(!art.frosted, "Whole ice keeps a clear center rather than an opaque core")
                #expect(!art.highlight.isEmpty)
            }
        }
    }

    @Test func renderingTheSameParticleKeepsItsEdgesStable() {
        let first = MixingIcePainter.artwork(size: 23, id: 2)
        let second = MixingIcePainter.artwork(size: 23, id: 2)
        #expect(first.outline == second.outline)
        #expect(first.highlight == second.highlight)
        let cube = MixingIcePainter.artwork(size: 35, id: 100)
        let sphere = MixingIcePainter.artwork(size: 35, id: 100, sphere: true)
        #expect(cube.crystal.shape != sphere.crystal.shape)
        #expect(sphere.crystal.top.isEmpty && sphere.crystal.sideFace.isEmpty)
    }
}
