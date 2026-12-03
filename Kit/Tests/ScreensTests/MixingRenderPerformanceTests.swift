import Catalog
import Engine
import Ink
import Screens
import SwiftUI
import Testing

/// Sample complete scenes, including the transparent vessel, liquid, bottles and captions' Canvas symbols.
/// This is a macOS drawing guard; the phone remains the authority for perceived smoothness and battery use.
@MainActor @Suite struct MixingRenderPerformanceTests {
    @Test(arguments: ArtStyle.allCases) func threeScenesHaveAFrameBudget(_ style: ArtStyle) throws {
        InkFonts.register()
        var theme = InkTheme.day; theme.artStyle = style
        let catalog = Catalog.shared
        let clock = ContinuousClock()
        for id in ["daiquiri", "negroni", "mojito"] {
            let recipe = try #require(catalog.recipe(id))
            let lines = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
            let plan = try #require(MixingPlan(recipe: recipe, lines: lines, catalog: catalog))
            func frame(_ time: Double) -> CGImage? {
                let renderer = ImageRenderer(content: MixingScene(storyboard: plan.storyboard, time: time)
                    .frame(width: 360, height: 400).environment(\.inkTheme, theme))
                renderer.scale = 2
                return renderer.cgImage
            }
            _ = frame(0)
            var total = Duration.zero
            for i in 0..<30 {
                let elapsed = clock.measure { _ = frame(plan.storyboard.duration * Double(i) / 29) }
                total += elapsed
            }
            let average = total / 30
            print("mixing \(style.rawValue) \(id): average scene drawing \(average)")
            #expect(average < .milliseconds(16))
        }
    }
}
