import SwiftUI

/// A painter of small hand-drawn things in a design space that `toView` maps to the view. The garnish on a rim and the
/// fresh things set round a recipe card are the same citrus and the same mint, so they share these pieces.
protocol InkPainting {
    var context: GraphicsContext { get set }
    var theme: InkTheme { get }
    var toView: CGAffineTransform { get }
    var scale: CGFloat { get }
    var random: InkRandom { get set }
}

extension InkPainting {
    var pen: Pen { (theme.artStyle == .watercolor ? Pen.nib : Pen.regular).scaled(scale) }
    var fine: Pen { (theme.artStyle == .watercolor ? Pen.hairline : Pen.fine).scaled(scale, minimumWidth: theme.artStyle == .watercolor ? 0.35 : 0.6) }
    /// Fills print a hair off their outlines.
    var offset: CGAffineTransform { CGAffineTransform(translationX: 0.32 * scale, y: 0.28 * scale) }
    /// How much small detail shows at this drawing size: none in list thumbnails, some on cards, all of it in hero art.
    var detail: Int { scale >= 1.4 ? 2 : scale >= 0.8 ? 1 : 0 }

    static var pith: String { "#F3E7BC" }

    /// A stem or twig colour: drawn as a bare line on the ground, at night it is lifted off the dark board.
    func stalk(_ hex: String) -> Color {
        theme.isNight ? RGB(hex: hex).mix(RGB(r: 1, g: 1, b: 1), 0.45).color : Color(hex: hex)
    }

    /// Paint printed slightly off-register like the outlined pieces, without an outline of its own.
    func tint(_ path: Path, _ color: Color) {
        context.fill(path.applying(toView).applying(offset), with: .color(color))
    }

    mutating func fillAndInk(_ path: Path, color: String, pen: Pen? = nil) {
        fillAndInk(path, paint: Color(hex: color), pen: pen)
    }

    mutating func fillAndInk(_ path: Path, paint: Color, pen: Pen? = nil) {
        let shape = path.applying(toView)
        context.fill(shape.applying(offset), with: .color(paint))
        if theme.artStyle == .watercolor {
            var pigment = context
            pigment.clip(to: shape)
            pigment.blendMode = theme.isNight ? .screen : .multiply
            pigment.opacity = 0.45
            pigment.tile(theme.isNight ? Watercolor.granulationDark : Watercolor.granulation, scale: 1, over: shape.boundingRect)
        } else {
            context.grain(in: shape.applying(offset), bounds: shape.boundingRect.insetBy(dx: -4, dy: -4), strength: 0.25, night: theme.isNight)
        }
        context.ink(shape, pen: pen ?? self.pen, color: theme.ink, seed: random.next())
    }

    /// The side of a round thing away from the light: `path` darkened toward its lower right.
    func shade(_ path: Path, toward rect: CGRect, color: Color) {
        var layer = context
        layer.clip(to: path.applying(toView).applying(offset))
        layer.fill(Path(ellipseIn: rect).applying(toView), with: .color(color))
    }

    mutating func line(_ path: Path, color: Color? = nil, pen: Pen? = nil) {
        context.ink(path.applying(toView), pen: pen ?? fine, color: color ?? theme.ink, seed: random.next())
    }

    /// Points along a circle of `radius` round the origin, from angle `start` to `end` (y down, so increasing angles turn
    /// clockwise on screen).
    func arc(radius: CGFloat, from start: CGFloat, to end: CGFloat, steps: Int = 16) -> Path {
        Path { p in
            for k in 0...steps {
                let angle = start + (end - start) * CGFloat(k) / CGFloat(steps)
                let point = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
                if k == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
        }
    }

    /// Citrus flesh as segments of pulp, the pale membranes showing between them and round a pith core. In hero art each
    /// segment carries a stroke of juice vesicles.
    mutating func segments(from start: CGFloat, to end: CGFloat, count: Int, radius r: CGFloat, flesh: String,
                           transform: CGAffineTransform) {
        let pulp = Color(hex: flesh)
        let juice = RGB(hex: flesh).mix(RGB(r: 1, g: 1, b: 1), 0.3).color
        let step = (end - start) / CGFloat(count)
        // Membranes keep one width from the core to the rind, so their angle narrows outward.
        let membrane = max(0.24, r * 0.024), inner = r * 0.12, outer = r * 0.8
        for i in 0..<count {
            let a0 = start + CGFloat(i) * step, a1 = a0 + step
            var segment = Path()
            segment.move(to: CGPoint(x: cos(a0 + membrane / inner) * inner, y: sin(a0 + membrane / inner) * inner))
            let (from, to) = (a0 + membrane / outer, a1 - membrane / outer)
            for k in 0...6 {
                let angle = from + (to - from) * CGFloat(k) / 6
                segment.addLine(to: CGPoint(x: cos(angle) * outer, y: sin(angle) * outer))
            }
            segment.addLine(to: CGPoint(x: cos(a1 - membrane / inner) * inner, y: sin(a1 - membrane / inner) * inner))
            segment.closeSubpath()
            tint(segment.applying(transform), pulp)
            guard detail >= 2 else { continue }
            let angle = (a0 + a1) / 2 + step * random.value(-0.12...0.12)
            var vesicle = Path()
            vesicle.move(to: CGPoint(x: cos(angle) * r * 0.38, y: sin(angle) * r * 0.38))
            vesicle.addLine(to: CGPoint(x: cos(angle + step * 0.06) * r * 0.66, y: sin(angle + step * 0.06) * r * 0.66))
            line(vesicle.applying(transform), color: juice, pen: Pen(width: 0.34 * scale, wobble: 0.06 * scale, taper: 1.2 * scale))
        }
    }

    /// Oil pores dotted round the rind, for hero art.
    mutating func zest(radius r: CGFloat, from start: CGFloat, to end: CGFloat, rind: String, transform: CGAffineTransform) {
        let count = max(Int(16 * (end - start) / (2 * .pi)), 4)
        var pores = Path()
        for i in 0..<count {
            let angle = start + (end - start) * (CGFloat(i) + random.value(0.25...0.75)) / CGFloat(count)
            let point = CGPoint(x: cos(angle) * r * 0.93, y: sin(angle) * r * 0.93)
            pores.addEllipse(in: CGRect(x: point.x - 0.36, y: point.y - 0.36, width: 0.72, height: 0.72))
        }
        tint(pores.applying(transform), RGB(hex: rind).mix(RGB(hex: "#4A3420"), 0.3).color.opacity(0.6))
    }

    /// The wet glint on a cut face, high on the side toward the light.
    mutating func wetShine(radius r: CGFloat, transform: CGAffineTransform) {
        guard detail >= 1 else { return }
        line(arc(radius: r * 0.56, from: 3.6, to: 4.2, steps: 6).applying(transform), color: theme.shine.opacity(0.85),
             pen: Pen(width: 0.8 * scale, wobble: 0.1 * scale, taper: 1.6 * scale))
    }

    /// A citrus cut face of `radius` round the origin, placed by `transform`: rind, pith, segments, and in hero art the
    /// rind's pores, with the wet glint.
    mutating func citrusFace(radius r: CGFloat, rind: String, flesh: String, segments count: Int,
                             from start: CGFloat = 0.15, to end: CGFloat? = nil, transform: CGAffineTransform) {
        let end = end ?? start + 2 * .pi
        let whole = end - start >= 2 * .pi - 0.001
        func disc(_ radius: CGFloat) -> Path {
            if whole { return Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)) }
            var p = arc(radius: radius, from: start, to: end)
            p.closeSubpath()
            return p
        }
        fillAndInk(disc(r).applying(transform), color: rind, pen: Pen(width: 0.7 * scale, wobble: 0.15 * scale))
        tint(disc(r * 0.86).applying(transform), Color(hex: Self.pith))
        segments(from: start, to: end, count: count, radius: r, flesh: flesh, transform: transform)
        if detail >= 2 { zest(radius: r, from: start, to: end, rind: rind, transform: transform) }
        wetShine(radius: r, transform: transform)
    }

    /// A plain pointed leaf along `angle` from `point`, with a darker midrib.
    mutating func leaf(at point: CGPoint, angle: CGFloat, length: CGFloat, color: String) {
        var shape = Path()
        shape.move(to: .zero)
        shape.addQuadCurve(to: CGPoint(x: length, y: 0), control: CGPoint(x: length * 0.5, y: -length * 0.42))
        shape.addQuadCurve(to: .zero, control: CGPoint(x: length * 0.5, y: length * 0.42))
        shape.closeSubpath()
        let transform = CGAffineTransform(rotationAngle: angle).concatenating(CGAffineTransform(translationX: point.x, y: point.y))
        fillAndInk(shape.applying(transform), color: color, pen: fine)
        var vein = Path()
        vein.move(to: .zero)
        vein.addLine(to: CGPoint(x: length * 0.8, y: 0))
        line(vein.applying(transform), color: theme.ink.opacity(0.5))
    }

    /// A pineapple wedge: core at `tip`, the skin a band along the curve from `top` to `end` bowing through `bow`.
    mutating func pineappleWedge(tip: CGPoint, top: CGPoint, end: CGPoint, bow: CGPoint) {
        func skin(_ t: CGFloat) -> CGPoint {
            CGPoint(x: (1 - t) * (1 - t) * top.x + 2 * t * (1 - t) * bow.x + t * t * end.x,
                    y: (1 - t) * (1 - t) * top.y + 2 * t * (1 - t) * bow.y + t * t * end.y)
        }
        let piece = Path { p in
            p.move(to: tip); p.addLine(to: top); p.addQuadCurve(to: end, control: bow); p.closeSubpath()
        }
        fillAndInk(piece, color: "#F0C85A", pen: fine)
        if detail >= 1 {
            // Fibres run out from the core toward the skin.
            var fibres = Path()
            for t in [0.22, 0.42, 0.62, 0.8] as [CGFloat] {
                fibres.move(to: lerp(tip, skin(t), 0.18)); fibres.addLine(to: lerp(tip, skin(t), 0.7))
            }
            line(fibres, color: Color(hex: "#F7DA88"), pen: Pen(width: 0.4 * scale, wobble: 0.08 * scale, taper: 1.4 * scale))
        }
        // The skin: a band inside the curve, olive with brown eyes.
        let inset = 0.84
        let band = Path { p in
            p.move(to: top); p.addQuadCurve(to: end, control: bow)
            p.addLine(to: lerp(tip, end, inset)); p.addQuadCurve(to: lerp(tip, top, inset), control: lerp(tip, bow, inset))
            p.closeSubpath()
        }
        fillAndInk(band, color: "#9A8F45", pen: fine)
        guard detail >= 1 else { return }
        // Eyes keep to the skin's scale, so a large wedge carries more and larger ones.
        let reach = hypot(top.x - tip.x, top.y - tip.y)
        let count = max(4, Int(reach / 9)), w = max(0.9, reach * 0.03), h = w * 0.78
        var eyes = Path()
        for i in 0..<count {
            let c = lerp(skin((CGFloat(i) + 0.5) / CGFloat(count)), tip, 0.08)
            eyes.move(to: CGPoint(x: c.x - w, y: c.y - h)); eyes.addLine(to: CGPoint(x: c.x + w, y: c.y + h))
            eyes.move(to: CGPoint(x: c.x - w, y: c.y + h)); eyes.addLine(to: CGPoint(x: c.x + w, y: c.y - h))
        }
        line(eyes, color: Color(hex: "#5E4A2A").opacity(0.75), pen: Pen(width: 0.45 * scale, wobble: 0.06 * scale, taper: 0.8 * scale))
    }

    /// A cherry round `c`: a little wider than tall, dimpled where the stem goes in, shaded away from the light.
    mutating func cherryFruit(at c: CGPoint, radius r: CGFloat) {
        let fruit = Path { p in
            p.move(to: CGPoint(x: c.x, y: c.y - r * 0.74))
            p.addCurve(to: CGPoint(x: c.x + r, y: c.y - r * 0.04),
                       control1: CGPoint(x: c.x + r * 0.36, y: c.y - r * 1.1), control2: CGPoint(x: c.x + r * 1.02, y: c.y - r * 0.8))
            p.addCurve(to: CGPoint(x: c.x, y: c.y + r * 0.98),
                       control1: CGPoint(x: c.x + r * 0.98, y: c.y + r * 0.6), control2: CGPoint(x: c.x + r * 0.56, y: c.y + r * 0.98))
            p.addCurve(to: CGPoint(x: c.x - r, y: c.y - r * 0.04),
                       control1: CGPoint(x: c.x - r * 0.56, y: c.y + r * 0.98), control2: CGPoint(x: c.x - r * 0.98, y: c.y + r * 0.6))
            p.addCurve(to: CGPoint(x: c.x, y: c.y - r * 0.74),
                       control1: CGPoint(x: c.x - r * 1.02, y: c.y - r * 0.8), control2: CGPoint(x: c.x - r * 0.36, y: c.y - r * 1.1))
            p.closeSubpath()
        }
        fillAndInk(fruit, color: "#A8132B")
        if detail >= 1 {
            shade(fruit, toward: CGRect(x: c.x - r * 0.35, y: c.y - r * 0.4, width: r * 2.1, height: r * 2.1),
                  color: Color(hex: "#6E0A1C").opacity(0.55))
        }
        let glint = Path(ellipseIn: CGRect(x: -r * 0.2, y: -r * 0.12, width: r * 0.4, height: r * 0.24))
            .applying(CGAffineTransform(rotationAngle: -0.55).concatenating(CGAffineTransform(translationX: c.x - r * 0.42, y: c.y - r * 0.22)))
        tint(glint, theme.shine.opacity(0.92))
    }

    /// The cherry's stem from its dimple at `c` to `tip`, bending through `bend`.
    mutating func cherryStem(from c: CGPoint, radius r: CGFloat, to tip: CGPoint, bend: CGPoint) {
        var stem = Path()
        stem.move(to: CGPoint(x: c.x, y: c.y - r * 0.7))
        stem.addQuadCurve(to: tip, control: bend)
        line(stem, color: stalk("#5E4026"), pen: detail >= 1 ? Pen(width: 0.95 * scale, wobble: 0.14 * scale, taper: 2.4 * scale) : pen)
    }
}
