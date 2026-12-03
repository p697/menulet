import Catalog
import SwiftUI
import Testing
@testable import Ink

@MainActor @Suite struct DrinkIceArrivalTests {
    @Test func fallingIceAcceleratesThroughTheMouthWithoutScaling() {
        let bounds = CGRect(x: 38, y: 92, width: 24, height: 24)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        func sample(_ p: Double) -> DrinkIceArrival.Pose {
            DrinkIceArrival.pose(bounds: bounds, index: 0, count: 6, rimY: 22,
                                 progress: p, lift: 0, crushed: false)
        }
        let a = center.applying(sample(0.06).transform)
        let b = center.applying(sample(0.12).transform)
        let c = center.applying(sample(0.18).transform)
        #expect(a.y < 22 && a.y < b.y && b.y < c.y)
        #expect(c.y - b.y > b.y - a.y, "Gravity accelerates the fall")
        #expect(center.applying(sample(0.32).transform).y > 22)
        for p in stride(from: 0.0, through: 1.0, by: 0.01) {
            let pose = sample(p), t = pose.transform
            #expect(abs(t.a * t.d - t.b * t.c - 1) < 0.000001, "Rigid ice never grows with the liquid")
            #expect(center.applying(t).y <= center.y + 0.000001, "Contact must not penetrate the resting support")
            #expect(pose.opacity >= 0 && pose.opacity <= 1)
        }
        #expect(sample(1).transform == .identity && sample(1).opacity == 1)
        #expect(sample(0).opacity == 0)
    }

    @Test func cubesArriveInSequenceAndLiquidDoesNotLeadTheFirstIce() {
        let bounds = CGRect(x: 38, y: 92, width: 24, height: 24)
        let first = DrinkIceArrival.pose(bounds: bounds, index: 0, count: 6, rimY: 22,
                                        progress: 0.08, lift: 0, crushed: false)
        let last = DrinkIceArrival.pose(bounds: bounds, index: 5, count: 6, rimY: 22,
                                       progress: 0.08, lift: 0, crushed: false)
        #expect(first.opacity > 0.9 && last.opacity == 0)
        #expect(DrinkIceArrival.liquid(0.08) == 0)
        var previous = 0.0
        for p in stride(from: 0.0, through: 1.0, by: 0.01) {
            let liquid = DrinkIceArrival.liquid(p)
            #expect(liquid >= previous && liquid <= 1)
            previous = liquid
        }
        #expect(DrinkIceArrival.liquid(1) == 1)
    }

    @Test func allEntranceFramesUseTheSameFinishedIceShapes() throws {
        for id in ["gin_tonic", "negroni", "godfather", "mojito"] {
            let recipe = try #require(Catalog.shared.recipe(id))
            let finished = DrinkLayout(spec: DrinkSpec(recipe), size: CGSize(width: 100, height: 140)).ice
            #expect(!finished.isEmpty)
            for p in [0.0, 0.08, 0.25, 0.5, 0.8, 1] {
                var spec = DrinkSpec(recipe)
                spec.pour = DrinkIceArrival.liquid(p); spec.iceArrival = p
                let current = DrinkLayout(spec: spec, size: CGSize(width: 100, height: 140)).ice
                #expect(current.count == finished.count)
                for (a, b) in zip(current, finished) {
                    #expect(a.side == b.side && a.shape == b.shape,
                            "\(id): fill level must not resize or rearrange ice")
                }
            }
        }
    }

    @Test func denseCrushedIceFinishesBeforeGarnishAndNeverOvershootsItsSupport() {
        for i in 0..<80 {
            let bounds = CGRect(x: 30 + i % 5 * 7, y: 26 + i / 5 * 5, width: 9, height: 9)
            for p in [0.0, 0.2, 0.5, 0.8, 0.99, 1] {
                let motion = DrinkIceArrival.pose(bounds: bounds, index: i, count: 80, rimY: 22,
                                                  progress: p, lift: 0, crushed: true)
                let center = CGPoint(x: bounds.midX, y: bounds.midY).applying(motion.transform)
                #expect(center.x.isFinite && center.y.isFinite && center.y <= bounds.midY + 0.000001)
                if p >= 0.99 { #expect(motion.transform == .identity && motion.opacity == 1) }
            }
        }
    }
}
