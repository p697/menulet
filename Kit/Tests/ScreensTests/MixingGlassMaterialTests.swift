import Catalog
import SwiftUI
import Testing
@testable import Ink

struct MixingGlassMaterialTests {
    private func layout(_ glass: Glassware, pour: Double) -> DrinkLayout {
        var spec = DrinkSpec(glass: glass, look: DrinkLook(colors: ["#EEF2EC"], fill: 0.76),
                             ice: .none, garnish: [], seed: 824)
        spec.pour = pour
        return DrinkLayout(spec: spec, size: CGSize(width: 100, height: 140))
    }

    @Test(arguments: Glassware.allCases)
    func firstDropStartsAtTheFloorWithoutTheFormerTwoPercentJump(_ glass: Glassware) {
        let empty = layout(glass, pour: 0), first = layout(glass, pour: 0.000001)
        #expect(empty.liquid == nil && empty.surface == nil)
        #expect(empty.surfaceY == empty.geometry.liquidBottom)
        #expect(abs(first.surfaceY - empty.surfaceY) < 0.001)
        #expect(first.liquidVisibility < 0.001)
        #expect(first.bowl.cgPath == empty.bowl.cgPath)
        #expect(first.footprint.ground == empty.footprint.ground)
    }

    @Test(arguments: [Glassware.martini, .rocks, .shot])
    func firstDropsBuildGraduallyAndDrainingReturnsToAnEmptyGlass(_ glass: Glassware) {
        var lastHeight = layout(glass, pour: 0).surfaceY
        var lastVisibility = 0.0
        for p in stride(from: 0.0, through: 0.03, by: 0.0001) {
            let current = layout(glass, pour: p)
            #expect(current.surfaceY <= lastHeight)
            #expect(current.liquidVisibility >= lastVisibility)
            #expect(current.liquidVisibility - lastVisibility < 0.006)
            lastHeight = current.surfaceY; lastVisibility = current.liquidVisibility
        }
        #expect(lastVisibility == 1)
        #expect(layout(glass, pour: -0.000001).liquidVisibility == 0)
        #expect(layout(glass, pour: 0).liquidVisibility == 0)
    }
}
