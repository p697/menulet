import Catalog
import SwiftUI
import Testing
@testable import Ink

/// Illustrations are drawn live in lists; keep a single drink well under a frame budget.
@MainActor
@Suite struct RenderPerformanceTests {
    @Test func drinkIllustrationDrawsQuickly() throws {
        let recipes = Catalog.shared.recipes
        let clock = ContinuousClock()
        // Warm up fonts, grain and the catalog so the first sample does not dominate.
        _ = ImageRenderer(content: DrinkIllustration(recipes[0]).frame(width: 48, height: 66)).cgImage
        var worst = Duration.zero
        var total = Duration.zero
        for recipe in recipes {
            let renderer = ImageRenderer(content: DrinkIllustration(recipe).frame(width: 48, height: 66))
            renderer.scale = 3
            let elapsed = clock.measure { _ = renderer.cgImage }
            worst = max(worst, elapsed)
            total += elapsed
        }
        let average = total / recipes.count
        print("drink thumbnails: average \(average), worst \(worst) over \(recipes.count)")
        #if DEBUG
        let budget = Duration.milliseconds(20)
        #else
        let budget = Duration.milliseconds(2)
        #endif
        #expect(average < budget)
    }
}
