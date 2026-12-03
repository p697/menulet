import SwiftUI

/// The fixed bar in the illustration's own hand: the back-bar shelf on its brackets with the tool hooks under it, the
/// wooden counter, and the garnish dish. Its outlines never move, so they are inked once.
struct MixingStagePainter {
    let theme: InkTheme

    private static let plank = Path(roundedRect: CGRect(x: MixingStage.bounds.minX - 2, y: MixingStage.shelf, width: MixingStage.bounds.width + 4, height: 7), cornerRadius: 1.5)
    private static let brackets = [-4.0, 364.0].map { x -> Path in
        let toward: CGFloat = x < 180 ? 1 : -1
        let top = MixingStage.shelf + 7
        return Path { p in
            p.move(to: CGPoint(x: x, y: top))
            p.addLine(to: CGPoint(x: x, y: top + 18))
            p.addQuadCurve(to: CGPoint(x: x + toward * 17, y: top), control: CGPoint(x: x + toward * 4, y: top + 3))
            p.closeSubpath()
        }
    }
    private static let hooks: Path = {
        var hooks = Path()
        for x in [MixingStage.hooks.strainer, MixingStage.hooks.spoon, MixingStage.hooks.muddler] {
            hooks.move(to: CGPoint(x: x, y: MixingStage.shelf + 7))
            hooks.addLine(to: CGPoint(x: x, y: MixingStage.hookY - 1.5))
            hooks.addQuadCurve(to: CGPoint(x: x + 4, y: MixingStage.hookY - 3),
                               control: CGPoint(x: x + 2, y: MixingStage.hookY + 1.5))
        }
        return hooks
    }()
    private static let dish = Path(ellipseIn: MixingGarnishDish.rim)
    private static let well = Path(ellipseIn: MixingGarnishDish.well)
    private static let foot = Path(roundedRect: CGRect(x: MixingGarnishDish.center.x - 14,
        y: MixingStage.counter - 3.5, width: 28, height: 3.5), cornerRadius: 1.7)
    private static let dishSide = Path { p in
        let r = MixingGarnishDish.rim, c = MixingGarnishDish.center
        p.move(to: CGPoint(x: r.minX, y: c.y))
        p.addCurve(to: CGPoint(x: r.maxX, y: c.y),
                   control1: CGPoint(x: c.x - 22, y: c.y + 12), control2: CGPoint(x: c.x + 22, y: c.y + 12))
        p.addCurve(to: CGPoint(x: r.minX, y: c.y),
                   control1: CGPoint(x: c.x + 27, y: c.y + 9.3), control2: CGPoint(x: c.x - 27, y: c.y + 9.3))
        p.closeSubpath()
    }
    private static let frontLip = Path { p in
        let c = MixingGarnishDish.center
        p.move(to: CGPoint(x: c.x - 27, y: c.y))
        p.addCurve(to: CGPoint(x: c.x + 27, y: c.y),
                   control1: CGPoint(x: c.x - 27, y: c.y + 9.3), control2: CGPoint(x: c.x + 27, y: c.y + 9.3))
        p.addLine(to: CGPoint(x: c.x + 22, y: c.y))
        p.addCurve(to: CGPoint(x: c.x - 22, y: c.y),
                   control1: CGPoint(x: c.x + 22, y: c.y + 5.3), control2: CGPoint(x: c.x - 22, y: c.y + 5.3))
        p.closeSubpath()
    }
    private static func ink(_ path: Path, pen: Pen, seed: UInt64) -> Path {
        var random = InkRandom(seed: seed)
        var output = Path()
        for part in InkGeometry.polylines(of: path) {
            output.addPath(InkGeometry.stroke(part.points, closed: part.closed, pen: pen, seed: random.next()))
        }
        return output
    }
    private static let outlines = makeOutlines(pen: .regular)
    private static let watercolorOutlines = makeOutlines(pen: .nib)
    private static func makeOutlines(pen: Pen) -> Path {
        var all = ink(plank, pen: pen.scaled(0.95), seed: 3000)
        for (i, bracket) in brackets.enumerated() { all.addPath(ink(bracket, pen: pen.scaled(0.95), seed: 3001 + UInt64(i))) }
        all.addPath(ink(hooks, pen: pen.scaled(0.8), seed: 3004))
        var top = Path()
        top.move(to: CGPoint(x: MixingStage.bounds.minX - 2, y: MixingStage.counter))
        top.addLine(to: CGPoint(x: MixingStage.bounds.maxX + 2, y: MixingStage.counter + 0.4))
        all.addPath(ink(top, pen: pen, seed: 3010))
        return all
    }
    private static let details = makeDetails(pen: .fine)
    private static let watercolorDetails = makeDetails(pen: .hairline)
    private static func makeDetails(pen: Pen) -> Path {
        var grain = Path()
        grain.move(to: CGPoint(x: 40, y: MixingStage.shelf + 3.6))
        grain.addLine(to: CGPoint(x: 150, y: MixingStage.shelf + 3.3))
        grain.move(to: CGPoint(x: 210, y: MixingStage.shelf + 3.8))
        grain.addLine(to: CGPoint(x: 318, y: MixingStage.shelf + 3.5))
        grain.move(to: CGPoint(x: MixingStage.bounds.minX - 2, y: MixingStage.counter + 6))
        grain.addLine(to: CGPoint(x: MixingStage.bounds.maxX + 2, y: MixingStage.counter + 6.4))
        return ink(grain, pen: pen, seed: 3005)
    }
    private static let dishOutline = ink(dish, pen: .fine, seed: 3020)
    private static let watercolorDishOutline = ink(dish, pen: .hairline.scaled(1), seed: 3020)
    private static let wellOutline = ink(well, pen: .fine.scaled(0.65), seed: 3021)
    private static let watercolorWellOutline = ink(well, pen: .hairline.scaled(0.65), seed: 3021)
    private static let frontOutline = ink(frontLip, pen: .fine.scaled(0.75), seed: 3024)
    private static let watercolorFrontOutline = ink(frontLip, pen: .hairline.scaled(0.75), seed: 3024)
    private static let sideOutline = ink(dishSide, pen: .fine.scaled(0.8), seed: 3022)
    private static let watercolorSideOutline = ink(dishSide, pen: .hairline.scaled(0.8), seed: 3022)
    private static let footOutline = ink(foot, pen: .fine.scaled(0.7), seed: 3023)
    private static let watercolorFootOutline = ink(foot, pen: .hairline.scaled(0.7), seed: 3023)

    private var ceramic: Color {
        theme.illustrationPaper.mix(RGB(hex: "#FFFCED"), theme.isNight ? 0.2 : 0.82).color
    }

    /// The near lip overlaps food resting in the well, completing the shallow bowl's depth.
    func dishFront(in context: inout GraphicsContext) {
        context.fill(Self.frontLip, with: .color(ceramic))
        context.fill(theme.artStyle == .watercolor ? Self.watercolorFrontOutline : Self.frontOutline, with: .color(theme.ink.opacity(0.5)))
    }

    func draw(garnishDish: Bool, in context: inout GraphicsContext) {
        let paper = theme.illustrationPaper
        let wood = paper.mix(RGB(hex: "#B98552"), theme.isNight ? 0.7 : 0.85).color
        for shape in [Self.plank] + Self.brackets {
            let printed = shape.offsetBy(dx: 1.1, dy: 0.9)
            context.fill(printed, with: .color(wood))
            context.grain(in: printed, bounds: printed.boundingRect.insetBy(dx: -3, dy: -3), strength: 0.5,
                          night: theme.isNight)
        }
        let front = Path(CGRect(x: MixingStage.bounds.minX - 2, y: MixingStage.counter, width: MixingStage.bounds.width + 4, height: MixingStage.bounds.maxY - MixingStage.counter + 6))
        context.fill(front, with: .color(paper.mix(RGB(hex: "#B98552"), theme.isNight ? 0.26 : 0.27).color))
        context.grain(in: front, bounds: front.boundingRect, strength: 0.55, night: theme.isNight)
        context.fill(theme.artStyle == .watercolor ? Self.watercolorDetails : Self.details, with: .color(theme.ink.opacity(0.4)))
        context.fill(theme.artStyle == .watercolor ? Self.watercolorOutlines : Self.outlines, with: .color(theme.ink))
        guard garnishDish else { return }
        let shadow = Path(ellipseIn: CGRect(x: MixingGarnishDish.center.x - 22,
            y: MixingStage.counter - 2, width: 44, height: 3))
        context.fill(shadow, with: .color(theme.ink.opacity(0.12)))
        context.fill(Self.foot, with: .color(ceramic))
        context.fill(theme.artStyle == .watercolor ? Self.watercolorFootOutline : Self.footOutline, with: .color(theme.ink.opacity(0.5)))
        context.fill(Self.dishSide, with: .color(paper.mix(RGB(hex: "#BEB8A7"), 0.45).color))
        context.fill(theme.artStyle == .watercolor ? Self.watercolorSideOutline : Self.sideOutline, with: .color(theme.ink.opacity(0.65)))
        context.fill(Self.dish, with: .color(ceramic))
        context.fill(Self.well, with: .color(paper.mix(RGB(hex: "#D7D1BD"), theme.isNight ? 0.13 : 0.24).color))
        context.fill(theme.artStyle == .watercolor ? Self.watercolorDishOutline : Self.dishOutline, with: .color(theme.ink.opacity(0.8)))
        context.fill(theme.artStyle == .watercolor ? Self.watercolorWellOutline : Self.wellOutline, with: .color(theme.ink.opacity(0.38)))
    }
}
