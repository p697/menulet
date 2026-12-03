import SwiftUI

/// Small prepared ingredients drawn in the same ink as the glass: pieces stay identifiable while
/// travelling, instead of disguising every non-liquid ingredient as a mint leaf or a bottle.
struct MixingIngredientPainter {
    let theme: InkTheme
    func draw(_ ingredient: MixingStoryboard.Ingredient, size: Double, in c: inout GraphicsContext) {
        let id = ingredient.identity
        let fill = theme.illustrationPaper.mix(RGB(hex: ingredient.color), 0.78).color
        let shape: Path
        if ["vanilla_ice_cream", "ice_cream", "lemon_sorbet"].contains(id) {
            let scoop = Path { p in
                p.move(to: CGPoint(x: -size, y: 3))
                p.addCurve(
                    to: CGPoint(x: size, y: 3), control1: CGPoint(x: -size * 1.2, y: -size * 1.4),
                    control2: CGPoint(x: size * 1.2, y: -size * 1.4))
                p.addQuadCurve(to: CGPoint(x: -size, y: 3), control: CGPoint(x: 0, y: size * 0.8))
                p.closeSubpath()
            }
            c.fill(scoop, with: .color(theme.illustrationPaper.mix(RGB(hex: "#EFE0B8"), 0.55).color))
            c.ink(scoop, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2340)
            for i in 0..<5 {
                c.fill(
                    Path(
                        ellipseIn: CGRect(x: Double((i * 7) % 13) - 6, y: Double((i * 3) % 9) - 5, width: 1, height: 1)),
                    with: .color(theme.inkFaint.opacity(0.6)))
            }
            return
        }
        if ["cinnamon", "clove", "star_anise", "allspice", "cardamom", "black_pepper", "nutmeg"].contains(id) {
            let spice: Path
            switch id {
            case "cinnamon":
                spice = Path(
                    roundedRect: CGRect(x: -size * 0.27, y: -size, width: size * 0.54, height: size * 2),
                    cornerRadius: 2)
                c.fill(spice, with: .color(fill))
                c.ink(spice, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2320)
                var seam = Path()
                seam.move(to: CGPoint(x: 0, y: -size + 2))
                seam.addLine(to: CGPoint(x: 1, y: size - 1))
                c.stroke(seam, with: .color(theme.inkSoft.opacity(0.5)), lineWidth: 0.6)
                return
            case "clove":
                spice = Path { p in
                    p.move(to: CGPoint(x: -3, y: -size * 0.4))
                    p.addLine(to: CGPoint(x: 0, y: size))
                    p.addLine(to: CGPoint(x: 3, y: -size * 0.4))
                    p.closeSubpath()
                }
                c.fill(spice, with: .color(fill))
                c.fill(Path(ellipseIn: CGRect(x: -4, y: -size * 0.7, width: 8, height: 6)), with: .color(fill))
                return
            case "star_anise":
                spice = Path { p in
                    for i in 0..<16 {
                        let angle = Double(i) * .pi / 8
                        let radius = size * (i % 2 == 0 ? 1 : 0.32)
                        let point = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
                        if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
                    }
                    p.closeSubpath()
                }
            default: spice = Path(ellipseIn: CGRect(x: -size * 0.45, y: -size * 0.5, width: size * 0.9, height: size))
            }
            c.fill(spice, with: .color(fill))
            c.ink(spice, pen: Pen(width: 0.6, wobble: 0.2), color: theme.inkSoft, seed: 2322)
            return
        }
        if ingredient.vessel == .leaf {
            shape = Path { p in
                p.move(to: CGPoint(x: 0, y: size))
                p.addCurve(to: CGPoint(x: 0, y: -size), control1: CGPoint(x: -size * 0.95, y: size * 0.25), control2: CGPoint(x: -size * 0.62, y: -size * 0.55))
                p.addCurve(to: CGPoint(x: 0, y: size), control1: CGPoint(x: size * 0.86, y: -size * 0.4), control2: CGPoint(x: size * 0.65, y: size * 0.5))
            }
        } else if ["sugar", "salt", "vanilla_sugar", "brown_sugar"].contains(id) {
            for i in 0..<8 {
                let x = (Double((i * 7) % 13) / 13 - 0.5) * size * 1.8
                let y = (Double((i * 11) % 17) / 17 - 0.5) * size
                let speck = Path(roundedRect: CGRect(x: x, y: y, width: 1.6, height: 1.4), cornerRadius: 0.5)
                c.fill(speck, with: .color(theme.shine.opacity(0.9)))
                c.stroke(speck, with: .color(theme.inkSoft.opacity(0.4)), lineWidth: 0.4)
            }
            return
        } else if ["lemon", "lime", "orange"].contains(id) {
            let wedge = Path { p in
                p.move(to: CGPoint(x: -size, y: -size * 0.25))
                p.addQuadCurve(to: CGPoint(x: size, y: -size * 0.25), control: CGPoint(x: 0, y: size * 1.3))
                p.addLine(to: CGPoint(x: size * 0.05, y: -size * 0.6))
                p.closeSubpath()
            }
            c.fill(wedge, with: .color(fill))
            c.ink(wedge, pen: Pen(width: 0.65, wobble: 0.15), color: theme.inkSoft, seed: 2310)
            let flesh = wedge.applying(CGAffineTransform(scaleX: 0.77, y: 0.72))
            c.fill(flesh, with: .color(theme.illustrationPaper.mix(RGB(hex: ingredient.color), 0.30).color))
            for x in [-0.48, 0.1, 0.55] {
                var segment = Path(); segment.move(to: CGPoint(x: 0, y: -size * 0.35))
                segment.addLine(to: CGPoint(x: x * size, y: size * 0.25))
                c.stroke(segment, with: .color(theme.shine.opacity(0.9)), lineWidth: 0.6)
            }
            return
        } else if id == "cucumber" {
            shape = Path(ellipseIn: CGRect(x: -size, y: -size * 0.68, width: size * 2, height: size * 1.36))
            c.fill(shape, with: .color(fill))
            c.ink(shape, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2310)
            let inner = Path(
                ellipseIn: CGRect(x: -size * 0.77, y: -size * 0.48, width: size * 1.54, height: size * 0.96))
            c.fill(inner, with: .color(theme.illustrationPaper.mix(RGB(hex: ingredient.color), 0.32).color))
            for i in 0..<6 {
                let a = Double(i) * .pi / 3
                var line = Path()
                line.move(to: .zero)
                line.addLine(to: CGPoint(x: cos(a) * size * 0.72, y: sin(a) * size * 0.45))
                c.stroke(line, with: .color(theme.inkSoft.opacity(0.45)), lineWidth: 0.5)
            }
            return
        } else if ingredient.vessel == .egg || id.contains("egg") {
            let white = Path(ellipseIn: CGRect(x: -size * 1.4, y: -size * 0.8, width: size * 2.8, height: size * 1.6))
            c.fill(white, with: .color(theme.shine.opacity(0.35)))
            c.ink(white, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkFaint, seed: 2350)
            if !id.contains("white") {
                let yolk = Path(
                    ellipseIn: CGRect(x: -size * 0.62, y: -size * 0.55, width: size * 1.24, height: size * 1.1))
                c.fill(yolk, with: .color(theme.illustrationPaper.mix(RGB(hex: "#E9B850"), 0.9).color))
                c.ink(yolk, pen: theme.artStyle == .watercolor ? .hairline : .fine, color: theme.inkSoft, seed: 2351)
            }
            return
        } else {
            shape = Path(
                roundedRect: CGRect(x: -size * 0.75, y: -size * 0.65, width: size * 1.5, height: size * 1.3),
                cornerRadius: size * 0.4)
        }
        c.fill(shape, with: .color(fill))
        c.ink(shape, pen: Pen(width: 0.6, wobble: 0.3), color: theme.inkSoft, seed: 2301)
        if ingredient.vessel == .leaf {
            var vein = Path()
            vein.move(to: CGPoint(x: 0, y: size * 0.8))
            vein.addLine(to: CGPoint(x: 0, y: -size * 0.75))
            c.stroke(vein, with: .color(theme.shine.opacity(0.45)), lineWidth: 0.6)
        }
    }
}
