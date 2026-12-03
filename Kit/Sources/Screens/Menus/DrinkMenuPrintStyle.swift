import Catalog
import Ink
import SwiftUI

extension DrinkMenu.Paper {
    /// Printed artwork owns its palette; surrounding app controls continue using the reader's theme.
    public var theme: InkTheme {
        var theme = self == .chalkboard ? InkTheme.night : .day
        switch self {
        case .ivory:
            theme.paper = Color(hex: "#FAF6EE"); theme.paperShade = Color(hex: "#EFE7D8")
        case .kraft:
            theme.paper = Color(hex: "#E3CDA2"); theme.paperShade = Color(hex: "#D3B888")
            theme.ink = Color(hex: "#2C2218"); theme.inkSoft = Color(hex: "#5C4631")
            theme.inkFaint = Color(hex: "#A88C63"); theme.accent = Color(hex: "#9E3F27")
        case .chalkboard: break
        }
        return theme
    }

    /// Leaf, the frame and flourishes of the gilded template: warm gold on paper, pale champagne on the board.
    var gold: Color { Color(hex: self == .chalkboard ? "#D6BA7E" : "#B08A45") }
}

/// The sheet a menu page is printed on: flat colour, the shared paper grain, and on kraft a scatter of darker fibres.
struct MenuPaper: View {
    let paper: DrinkMenu.Paper

    var body: some View {
        PaperBackground()
            .overlay {
                if paper == .kraft {
                    Canvas { context, size in
                        var random = InkRandom(seed: 41)
                        var fibres = Path()
                        for _ in 0..<Int(size.width * size.height / 900) {
                            let x = random.value(0...size.width), y = random.value(0...size.height)
                            let angle = random.value(0...(2 * .pi)), length = random.value(3...9)
                            fibres.move(to: CGPoint(x: x, y: y))
                            fibres.addLine(to: CGPoint(x: x + cos(angle) * length, y: y + sin(angle) * length))
                        }
                        context.stroke(fibres, with: .color(Color(hex: "#8E6F45").opacity(0.18)), lineWidth: 0.5)
                    }
                }
            }
            .accessibilityHidden(true)
    }
}
