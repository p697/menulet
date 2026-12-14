import Catalog
import Engine
import Ink
import Screens
import SwiftUI

extension View {
    func atelierFilms() -> some View {
        environment(\.atelierFilm) { board in
            guard let sequence = AtelierSequence(board) else { return nil }
            return AtelierFilm { seconds in
                AnyView(
                    AtelierSurface(scene: sequence.frame(at: seconds)) {
                        MixingScene(storyboard: board, time: seconds)
                    }
                )
            }
        }
        .environment(\.atelierCounter) { glass, ice, drink, picture in
            let tool: BarTool
            let reveal: Bool
            switch picture {
            case .step(let utensil): (tool, reveal) = (utensil, false)
            case .served(let visible): (tool, reveal) = (.glass(glass), visible)
            }
            guard let frame = AtelierFrame(guide: glass, ice: ice, drink: drink, tool: tool) else { return nil }
            return AnyView(AtelierGuide(frame: frame, tool: tool, age: reveal ? 2.5 : 0)
                .animation(reveal ? .linear(duration: 2.1) : nil, value: reveal))
        }
        .task {
            // A single off-main warmup lets the very first touch use real
            // glass. Static screens, rows and widgets never submit frames.
            _ = await AtelierStudio.loading.value
        }
    }
}

/// A batch gets one drawing at the end of each step. Keep the level from
/// the guide, including ice before the first pour and the current liquid tint.
extension AtelierFrame {
    init?(guide glass: Glassware, ice: Ice, drink: DrinkSpec?, tool: BarTool) {
        guard CoastCup.glasses.contains(glass), ice != .hot,
              ice == .none || CoastCup.acceptsIce(glass) else { return nil }
        self.init(glass: glass, ice: ice, usesIllustratedLevel: true, time: 9)
        if let drink {
            let look = drink.look
            guard drink.glass == glass, !look.straw, !look.layered, look.foamRise == 0,
                  drink.garnish.count <= CoastCup.garnishLimit,
                  drink.garnish.allSatisfy({ $0.atelierBit != 0 }),
                  let ink = look.colors.last else { return nil }
            fill = look.fill
            color = ink
            fizz = look.bubbles ? 0.85 : 0
            foam = look.foam ? 1 : 0
            garnishes = drink.garnish
            garnishSides = look.garnishSides
        }
        switch tool {
        case .barSpoon:
            guard drink != nil else { return nil }
            // Stop the still on the far side of the stir so the lean reads in profile.
            action = .swirl(turns: 0.30)
        case .ice(let expected):
            guard ice == expected else { return nil } // working ice goes in the other vessel
        case .glass(let expected):
            guard glass == expected else { return nil }
        case .jigger, .shaker, .muddler, .mixingGlass, .blender, .strainer:
            // The working tool stands beside the actual serving glass. A
            // strainer never controls its fill, tint, ice or garnish.
            break
        }
    }
}

private struct AtelierGuide: View, Animatable {
    let frame: AtelierFrame
    let tool: BarTool
    var age: Double

    // Only pigment moves. Bubbles, ice and the camera stay where the
    // reader left them. SwiftUI stops requesting frames at the last age.
    nonisolated var animatableData: Double {
        get { age }
        set { age = newValue }
    }

    private var printFrame: AtelierFrame {
        var result = frame
        if age > 0 { result.bloom = age }
        return result
    }

    private var toolSize: CGFloat {
        // Stirring and ice are already drawn in the glass by the shader.
        switch tool {
        case .barSpoon, .ice: 0
        default: tool.vignetteSize
        }
    }

    var body: some View {
        GeometryReader { box in
            let h = min(box.size.height, box.size.width / (0.77 + toolSize))
            HStack(alignment: .bottom, spacing: 0) {
                if toolSize > 0 {
                    BarToolIllustration(tool)
                        .frame(width: h * toolSize, height: h * toolSize)
                        .offset(y: -h * 0.113)
                }
                AtelierGlass(frame: printFrame)
                    .frame(width: toolSize > 0 ? h * 0.75 : min(box.size.width, h), height: h)
            }
            .scaleEffect(tool == .barSpoon ? 1.02 : 1.13)
            .offset(y: -h * (tool == .barSpoon ? 0.02 : 0.08))
            .frame(width: box.size.width, height: box.size.height)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}
