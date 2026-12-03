import Catalog
import SwiftUI

/// Draws garnishes relative to a glass rim, in the same design space as the glass.
struct GarnishPainter: InkPainting {
    var context: GraphicsContext
    let theme: InkTheme
    let rim: Ellipse
    let surfaceY: CGFloat
    let toView: CGAffineTransform
    let scale: CGFloat
    var random: InkRandom
    var pickHalfWidth: CGFloat?

    init(context: GraphicsContext, theme: InkTheme, rim: Ellipse, surfaceY: CGFloat, toView: CGAffineTransform, scale: CGFloat, random: InkRandom) {
        self.context = context
        self.theme = theme
        self.rim = rim
        self.surfaceY = surfaceY
        self.toView = toView
        self.scale = scale
        self.random = random
    }

    /// Canonical right-hand drawing anchor; layout translates it to a free rim slot.
    private func perch() -> (point: CGPoint, side: CGFloat) {
        (CGPoint(x: rim.center.x + rim.rx * 0.8, y: rim.center.y), 1)
    }

    private var size: CGFloat { min(max(rim.rx * 0.40, 7.2), 12.5) }

    private var pickSupports: (start: CGPoint, end: CGPoint) {
        (CGPoint(x: rim.center.x - (pickHalfWidth ?? rim.rx * 1.08), y: rim.center.y - 3),
         CGPoint(x: rim.center.x + (pickHalfWidth ?? rim.rx * 1.08), y: rim.center.y + 3))
    }

    /// `onLeft` says the garnish ends up on the left of the rim; it defaults to where `placement` is.
    mutating func draw(_ garnish: Garnish, geometry: GlassGeometry, placement: CGPoint? = nil, onLeft: Bool? = nil,
                       occludeInVessel: Bool = true) {
        let previous = context
        if occludeInVessel, MixingGarnishGeometry.isInserted(garnish), let wall = MixingGarnishGeometry.frontWall(geometry) {
            context.clip(to: wall.applying(toView), options: .inverse)
        }
        let contact = MixingGarnishGeometry.contact(garnish, geometry: geometry, surface: surfaceY)
        if let placement {
            context.translateBy(x: (placement.x - contact.x) * scale, y: (placement.y - contact.y) * scale)
        }
        // A hooked wedge hangs down outside the glass, so on the left of the rim it leans the other way.
        if Self.hooked.contains(garnish), onLeft ?? placement.map({ $0.x < rim.center.x }) ?? false {
            let pivot = contact.applying(toView)
            context.translateBy(x: pivot.x, y: pivot.y)
            context.scaleBy(x: -1, y: 1)
            context.translateBy(x: -pivot.x, y: -pivot.y)
        }
        drawShape(garnish, geometry: geometry)
        context = previous
    }

    private static let hooked: Set<Garnish> = [.lemonWedge, .limeWedge, .pineapple]

    private mutating func drawShape(_ garnish: Garnish, geometry: GlassGeometry) {
        switch garnish {
        case .lemonWheel: wheel(rind: "#E9B92F", flesh: "#F6DD72")
        case .limeWheel: wheel(rind: "#5F9A2E", flesh: "#B8D46A")
        case .orangeWheel: wheel(rind: "#E07B12", flesh: "#F6AE45")
        case .grapefruitSlice: wheel(rind: "#E0644A", flesh: "#F49A84")
        case .lemonWedge: wedge(rind: "#E9B92F", flesh: "#F6DD72")
        case .limeWedge: wedge(rind: "#5F9A2E", flesh: "#B8D46A")
        case .orangeSlice: halfWheel(rind: "#E07B12", flesh: "#F6AE45")
        case .lemonTwist: twist(color: "#EDC23A")
        case .limeTwist: twist(color: "#7FAE3E")
        case .candiedGinger: gingerPick()
        case .orangeTwist: twist(color: "#E8862A")
        case .cherry: cherry()
        case .olive: fruitPick(.olive)
        case .mint: mintSprig()
        case .rosemary: needles()
        case .cucumber: cucumber()
        case .pineapple: pineapple()
        case .strawberry: berryOnRim(color: "#D23A3A")
        case .berries: fruitPick(.berries)
        case .lychee: fruitPick(.lychee)
        case .coffeeBeans: beans()
        case .nutmeg: specks(color: "#8A5A35")
        case .saltRim: crust(color: "#FFFFFF")
        case .sugarRim: crust(color: "#FFF7E6")
        case .umbrella: umbrella()
        case .cinnamon: stick(color: "#9A5B2E", lean: 0.35)
        case .celery: celery()
        case .appleSlice: appleSlice()
        case .flower: flower(color: "#E58BA7", petals: 5, radius: size * 0.55)
        case .jasmine: jasmine()
        case .basil: sprig(color:"#508250",leaves:3)
        case .coriander: sprig(color:"#73A85E",leaves:5)
        case .grapefruitTwist: twist(color:"#E6B567")
        case .chili: chili()
        case .onion: fruitPick(.onion)
        case .grapes: fruitPick(.grapes)
        case .passionFruit: passionFruit(geometry: geometry)
        }
    }

    private mutating func chili() {
        let (anchor,side)=perch()
        var pepper=Path();pepper.move(to:CGPoint(x:anchor.x,y:anchor.y-20))
        pepper.addCurve(to:CGPoint(x:anchor.x+side*10,y:anchor.y+4),control1:CGPoint(x:anchor.x+side*12,y:anchor.y-18),control2:CGPoint(x:anchor.x+side*16,y:anchor.y-2))
        pepper.addCurve(to:CGPoint(x:anchor.x,y:anchor.y-20),control1:CGPoint(x:anchor.x+side*3,y:anchor.y+2),control2:CGPoint(x:anchor.x-side*4,y:anchor.y-11));pepper.closeSubpath()
        fillAndInk(pepper,color:"#C95136")
        var stem=Path();stem.move(to:CGPoint(x:anchor.x,y:anchor.y-19));stem.addQuadCurve(to:CGPoint(x:anchor.x+side*3,y:anchor.y-28),control:CGPoint(x:anchor.x-side*4,y:anchor.y-26))
        line(stem,color:Color(hex:"#587D48"))
    }
    private mutating func passionFruit(geometry: GlassGeometry) {
        let width = geometry.width(at: surfaceY)
        let available = width.map { ($0.maxX - $0.minX) * 0.40 } ?? rim.rx * 0.75
        let r = min(size * 1.18, max(3, available), 12.5)
        let c = CGPoint(x: rim.center.x, y: surfaceY - r * 0.28)
        // A shallow bowl seen from above: purple shell below a pale pith lip.
        let shell = Path { p in
            p.move(to: CGPoint(x: c.x - r, y: c.y))
            p.addCurve(to: CGPoint(x: c.x + r, y: c.y),
                       control1: CGPoint(x: c.x - r * 0.9, y: c.y + r * 1.18),
                       control2: CGPoint(x: c.x + r * 0.9, y: c.y + r * 1.18))
            p.closeSubpath()
        }
        fillAndInk(shell, color: "#785063", pen: fine)
        let lip = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.48, width: r * 2, height: r * 0.96))
        fillAndInk(lip, color: "#E9D8B8", pen: fine)
        let pulp = Path(ellipseIn: CGRect(x: c.x - r * 0.81, y: c.y - r * 0.35, width: r * 1.62, height: r * 0.70))
        fillAndInk(pulp, color: "#DCAE4B", pen: Pen(width: 0.45 * scale, wobble: 0.12 * scale))
        for i in 0..<13 {
            let angle = Double(i) * 2.4, radius = r * sqrt(Double(i + 1) / 14) * 0.72
            let x = c.x + cos(angle) * radius, y = c.y + sin(angle) * radius * 0.36
            let sac = Path(ellipseIn: CGRect(x: x - 1.35, y: y - 0.8, width: 2.7, height: 1.6))
            context.fill(sac.applying(toView), with: .color(Color(hex: "#EEC868")))
            let seed = Path(ellipseIn: CGRect(x: x - 0.65, y: y - 0.4, width: 1.3, height: 0.8))
            context.fill(seed.applying(toView), with: .color(Color(hex: "#514538")))
        }
        var waterline = Path()
        waterline.move(to: CGPoint(x: c.x - r * 0.8, y: c.y + r * 0.25))
        waterline.addQuadCurve(to: CGPoint(x: c.x + r * 0.8, y: c.y + r * 0.25), control: CGPoint(x: c.x, y: c.y + r * 0.72))
        line(waterline, color: theme.shine.opacity(0.7), pen: fine)
    }

    // MARK: Pieces

    private mutating func wheel(rind: String, flesh: String) {
        let (anchor, _) = perch()
        let r = size
        let center = CGPoint(x: anchor.x + 1, y: anchor.y - r * 0.57)
        let transform = CGAffineTransform(scaleX: 0.82, y: 1)
            .concatenating(CGAffineTransform(rotationAngle: -0.20))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
        let previous = context
        // A slit allows the lip to enter the fruit. It is a gap, not a line drawn on the slice.
        let slit = Path { p in
            p.move(to: CGPoint(x: anchor.x - 0.65, y: anchor.y - 1))
            p.addLine(to: CGPoint(x: anchor.x + 0.9, y: anchor.y - 1))
            p.addLine(to: CGPoint(x: anchor.x + 1.4, y: anchor.y + r))
            p.addLine(to: CGPoint(x: anchor.x - 0.2, y: anchor.y + r));p.closeSubpath()
        }
        context.clip(to: slit.applying(toView), options: .inverse)
        citrusFace(radius: r, rind: rind, flesh: flesh, segments: 9, transform: transform)
        context = previous
    }

    private mutating func halfWheel(rind: String, flesh: String) {
        let (anchor, side) = perch()
        let r = size * 1.05
        let center = CGPoint(x: anchor.x + side * r * 0.1, y: anchor.y + 1)
        citrusFace(radius: r, rind: rind, flesh: flesh, segments: 5, from: .pi, to: 2 * .pi,
                   transform: CGAffineTransform(translationX: center.x, y: center.y))
    }

    /// A wedge as it reads on the glass: a slice of the fruit cut not quite in half, notched in the middle of the cut edge
    /// and hooked on the lip, tipped about 45° so its arc of peel faces up and out. Behind the arc the slice's depth shows
    /// as a crescent of peel, thick in the middle and narrowing to the ends.
    private mutating func wedge(rind: String, flesh: String) {
        let (anchor, _) = perch()
        let r = size * 1.25, cut = -r * 0.22, notch = r * 0.3
        // Slice space, y down: the slice's centre at the origin and the piece above the cut at y = `cut`. The lip sits at
        // the top of the notch.
        let place = CGAffineTransform(translationX: 0, y: notch - cut)
            .concatenating(CGAffineTransform(rotationAngle: .pi / 4))
            .concatenating(CGAffineTransform(translationX: anchor.x, y: anchor.y + rim.ry * 0.55))
        let end = asin(-cut / r)
        var piece = arc(radius: r, from: .pi + end, to: 2 * .pi - end, steps: 24)
        piece.closeSubpath()
        let pen = Pen(width: 0.65 * scale, wobble: 0.12 * scale)
        let previous = context
        let slit = Path(CGRect(x: -0.6, y: cut - notch, width: 1.2, height: notch + 1.5))
        context.clip(to: slit.applying(place).applying(toView), options: .inverse)
        fillAndInk(piece.applying(CGAffineTransform(translationX: 0, y: -r * 0.13)).applying(place),
                   paint: RGB(hex: rind).mix(RGB(hex: "#4A3420"), 0.2).color, pen: pen)
        let notched = context
        // Cut along the chord only, so the rind keeps its whole outline.
        context.clip(to: Path(CGRect(x: -r * 1.3, y: -r * 1.3, width: r * 2.6, height: r * 1.3 + cut)).applying(place).applying(toView))
        citrusFace(radius: r, rind: rind, flesh: flesh, segments: 10, transform: place)
        context = notched
        var edge = Path()
        edge.move(to: CGPoint(x: -cos(end) * r, y: cut)); edge.addLine(to: CGPoint(x: cos(end) * r, y: cut))
        line(edge.applying(place), pen: pen)
        context = previous
    }

    /// Shared silhouette: the plate and rim use the very same peel, with different orientation.
    static func twistOutline(at a: CGPoint) -> Path {
        Path { p in
            p.move(to: CGPoint(x: a.x - 4, y: a.y - 2))
            p.addCurve(to: CGPoint(x: a.x + 9, y: a.y + 5), control1: CGPoint(x: a.x + 9, y: a.y - 11), control2: CGPoint(x: a.x + 17, y: a.y - 1))
            p.addCurve(to: CGPoint(x: a.x + 8, y: a.y + 20), control1: CGPoint(x: a.x + 1, y: a.y + 12), control2: CGPoint(x: a.x + 3, y: a.y + 12))
            p.addLine(to: CGPoint(x: a.x + 6, y: a.y + 23))
            p.addCurve(to: CGPoint(x: a.x + 5, y: a.y + 4), control1: CGPoint(x: a.x - 1, y: a.y + 13), control2: CGPoint(x: a.x - 2, y: a.y + 10))
            p.addCurve(to: CGPoint(x: a.x - 4, y: a.y - 2), control1: CGPoint(x: a.x + 12, y: a.y - 2), control2: CGPoint(x: a.x + 6, y: a.y - 6))
            p.closeSubpath()
        }
    }

    private mutating func twist(color: String) {
        let (a, _) = perch()
        let ribbon = Self.twistOutline(at: a)
        fillAndInk(ribbon, color: color, pen: Pen(width: 0.6 * scale, wobble: 0.16 * scale))
        // The pale pith side shows where the peel turns over the lip.
        var pith = Path();pith.move(to: CGPoint(x: a.x - 1, y: a.y - 3))
        pith.addCurve(to: CGPoint(x: a.x + 7, y: a.y + 5), control1: CGPoint(x: a.x + 10, y: a.y - 6), control2: CGPoint(x: a.x + 13, y: a.y))
        line(pith, color: Color(hex: "#F8E9BD"), pen: detail >= 1 ? Pen(width: 1.4 * scale, wobble: 0.18 * scale, taper: 3 * scale) : fine)
        guard detail >= 1 else { return }
        let deep = RGB(hex: color).mix(RGB(hex: "#4A3420"), 0.35)
        // The hanging end turns away from the light.
        var shade = Path(); shade.move(to: CGPoint(x: a.x + 5.4, y: a.y + 6.5))
        shade.addCurve(to: CGPoint(x: a.x + 6.6, y: a.y + 21), control1: CGPoint(x: a.x + 1.6, y: a.y + 12), control2: CGPoint(x: a.x + 2.6, y: a.y + 16))
        line(shade, color: deep.color.opacity(0.5), pen: Pen(width: 0.9 * scale, wobble: 0.12 * scale, taper: 2 * scale))
        guard detail >= 2 else { return }
        var pores = Path()
        for t in [0.12, 0.3, 0.48, 0.66, 0.84] as [CGFloat] {
            let point = CGPoint(x: a.x + 8.3 - t * 2.2 + random.value(-0.4...0.4), y: a.y + 7 + t * 12.5)
            pores.addEllipse(in: CGRect(x: point.x - 0.33, y: point.y - 0.33, width: 0.66, height: 0.66))
        }
        tint(pores, deep.color.opacity(0.6))
    }

    private mutating func cherry() {
        let (anchor, side) = perch()
        let r = max(size * 0.46, 3.6)
        let c = CGPoint(x: anchor.x - side * r * 0.4, y: anchor.y - r * 0.5)
        cherryFruit(at: c, radius: r)
        cherryStem(from: c, radius: r, to: CGPoint(x: c.x + side * r * 1.5, y: c.y - r * 3.3),
                   bend: CGPoint(x: c.x - side * r * 0.35, y: c.y - r * 2.5))
    }

    private mutating func fruitPick(_ kind: Garnish) {
        let (start, end) = pickSupports
        var shaft = Path(); shaft.move(to: start); shaft.addLine(to: end)
        line(shaft, color: theme.inkSoft, pen: Pen(width: 0.75 * scale, wobble: 0.12 * scale))
        // Two points of support on the lip; the fruit hides the skewer passing through it.
        for i in 0..<3 {
            let t = 0.37 + CGFloat(i) * 0.15
            let c = lerp(start, end, t)
            let r = min(4.0, rim.rx * 0.17) * (i == 1 ? 1.04 : 0.93)
            let color: String = switch kind {
            case .onion: "#F1EBD7"
            case .olive: "#98A450"
            case .lychee: "#F3E8DC"
            case .grapes: "#78546D"
            default: "#5C537D"
            }
            let fruit = Path { p in
                p.move(to: CGPoint(x: c.x, y: c.y - r * 1.04))
                p.addCurve(to: CGPoint(x: c.x + r, y: c.y + r * 0.16),
                           control1: CGPoint(x: c.x + r * 0.35, y: c.y - r), control2: CGPoint(x: c.x + r, y: c.y - r * 0.7))
                p.addCurve(to: CGPoint(x: c.x - r, y: c.y + r * 0.16),
                           control1: CGPoint(x: c.x + r * 0.93, y: c.y + r * 1.22), control2: CGPoint(x: c.x - r * 0.88, y: c.y + r * 1.1))
                p.addCurve(to: CGPoint(x: c.x, y: c.y - r * 1.04),
                           control1: CGPoint(x: c.x - r, y: c.y - r * 0.65), control2: CGPoint(x: c.x - r * 0.3, y: c.y - r))
                p.closeSubpath()
            }
            fillAndInk(fruit, color: color, pen: Pen(width: 0.65 * scale, wobble: 0.12 * scale))
            if kind == .onion {
                var layer = Path(); layer.move(to: CGPoint(x: c.x, y: c.y - r * 0.7))
                layer.addCurve(to: CGPoint(x: c.x + r * 0.2, y: c.y + r * 0.65),
                               control1: CGPoint(x: c.x - r * 0.8, y: c.y - r * 0.4), control2: CGPoint(x: c.x - r * 0.55, y: c.y + r * 0.5))
                line(layer, color: theme.inkFaint.opacity(0.7), pen: fine)
                var root = Path(); root.move(to: CGPoint(x: c.x - 0.7, y: c.y + r * 0.72));root.addLine(to: CGPoint(x: c.x + 0.6, y: c.y + r * 0.78))
                line(root, color: theme.inkSoft.opacity(0.65), pen: fine)
            } else if kind == .olive {
                context.fill(Path(ellipseIn: CGRect(x: c.x + r * 0.1, y: c.y - r * 0.2, width: r * 0.6, height: r * 0.5)).applying(toView), with: .color(Color(hex: "#B45B39")))
            }
            var shine = Path();shine.move(to: CGPoint(x: c.x - r * 0.5, y: c.y));shine.addQuadCurve(to: CGPoint(x: c.x - r * 0.1, y: c.y - r * 0.65), control: CGPoint(x: c.x - r * 0.6, y: c.y - r * 0.5))
            line(shine, color: theme.shine.opacity(0.85), pen: fine)
        }
    }

    private mutating func mintSprig() {
        let base = CGPoint(x: rim.center.x + rim.rx * 0.35, y: rim.center.y + 2)
        let tips: [(CGFloat, CGFloat, CGFloat)] = [(-9, -10, -2.5), (0, -16, -1.9),
                                                   (7, -15, -1.05), (10, -7, -0.3), (-4, -5, -2.85)]
        for (i, tip) in tips.enumerated() {
            let joint = CGPoint(x: base.x + tip.0 * 0.38, y: base.y + tip.1 * 0.55)
            var stem = Path(); stem.move(to: base)
            stem.addQuadCurve(to: joint, control: CGPoint(x: base.x + 1, y: joint.y + 3))
            line(stem, pen: fine)
            leaf(at: joint, angle: tip.2, length: i == 1 ? 12 : 10,
                 color: i % 2 == 0 ? "#649B50" : "#467E43")
        }
    }

    private mutating func sprig(color: String, leaves: Int) {
        let base = CGPoint(x: rim.center.x + rim.rx * 0.35, y: rim.center.y + 2)
        var stem = Path()
        stem.move(to: base)
        stem.addQuadCurve(to: CGPoint(x: base.x + 6, y: base.y - 16), control: CGPoint(x: base.x + 1, y: base.y - 9))
        line(stem, pen: fine)
        for i in 0..<leaves {
            let t = CGFloat(i) / CGFloat(max(leaves - 1, 1))
            let at = CGPoint(x: base.x + 1 + t * 5, y: base.y - 4 - t * 12)
            let angle = (i % 2 == 0 ? -1.0 : 1.0) * 0.9 - 0.4 + random.value(-0.2...0.2)
            leaf(at: at, angle: angle, length: 7.5 - t * 1.5, color: color)
        }
    }

    private mutating func needles() {
        let base = CGPoint(x: rim.center.x + rim.rx * 0.3, y: rim.center.y + 3)
        let tip = CGPoint(x: base.x + 9, y: base.y - 24)
        var stem = Path()
        stem.move(to: base)
        stem.addLine(to: tip)
        line(stem, pen: pen)
        for i in 1..<9 {
            let p = lerp(base, tip, CGFloat(i) / 9)
            for side in [-1.0, 1.0] as [CGFloat] {
                var needle = Path()
                needle.move(to: p)
                needle.addLine(to: CGPoint(x: p.x + side * 4, y: p.y - 2.5))
                line(needle, color: Color(hex: "#4C7A44"), pen: fine)
            }
        }
    }

    /// A wedge cut from a ring of pineapple, notched from its core end toward the skin and hooked on the lip: the core
    /// point down inside the glass, the skin tipped out away from it. The slice's thickness shows along the skin.
    private mutating func pineapple() {
        let (anchor, _) = perch(), s = size * 1.15
        // Wedge space, y down: the core point below the lip, the skin arcing over the top, the lip at the origin.
        let core = CGPoint(x: 0, y: s * 0.5), left = CGPoint(x: -s * 0.78, y: -s * 0.95), right = CGPoint(x: s * 0.78, y: -s * 0.95)
        let bow = CGPoint(x: 0, y: -s * 1.45)
        let place = CGAffineTransform(rotationAngle: 0.6).concatenating(CGAffineTransform(translationX: anchor.x, y: anchor.y + rim.ry * 0.55))
        let previous = context
        let notch = Path(CGRect(x: -0.6, y: 0, width: 1.2, height: core.y + 1.5)).applying(place)
        context.clip(to: notch.applying(toView), options: .inverse)
        // The far face, lifted a little, so the skin's depth shows above the near face.
        let far = Path { p in p.move(to: core); p.addLine(to: left); p.addQuadCurve(to: right, control: bow); p.closeSubpath() }
        fillAndInk(far.applying(CGAffineTransform(translationX: s * 0.04, y: -s * 0.13)).applying(place), color: "#8F8442", pen: fine)
        pineappleWedge(tip: core.applying(place), top: left.applying(place), end: right.applying(place), bow: bow.applying(place))
        context = previous
    }

    private mutating func cucumber() {
        let (a, _) = perch(), r = size
        let c = CGPoint(x: a.x + 1, y: a.y - r * 0.6)
        let outer = Path(ellipseIn: CGRect(x: c.x-r*0.8, y: c.y-r, width: r*1.6, height: r*2))
        fillAndInk(outer, color: "#6D9552", pen: fine)
        let flesh = Path(ellipseIn: CGRect(x: c.x-r*0.65, y: c.y-r*0.85, width: r*1.3, height: r*1.7))
        context.fill(flesh.applying(toView), with: .color(Color(hex: "#D6DFB0")))
        for i in 0..<6 {
            let angle = CGFloat(i) * .pi / 3
            let seed = Path(ellipseIn: CGRect(x: c.x + cos(angle)*r*0.31-0.6, y: c.y+sin(angle)*r*0.40-1.2, width: 1.2, height: 2.4))
            context.fill(seed.applying(toView), with: .color(Color(hex: "#F3ECD0")))
        }
    }

    private mutating func appleSlice() {
        let (a, _) = perch(), r = size
        let slice = Path { p in
            p.move(to: CGPoint(x: a.x - r*0.75, y: a.y - r*1.2))
            p.addQuadCurve(to: CGPoint(x: a.x + r, y: a.y + 2), control: CGPoint(x: a.x + r*1.3, y: a.y - r*1.4))
            p.addQuadCurve(to: CGPoint(x: a.x - r*0.75, y: a.y-r*1.2), control: CGPoint(x: a.x-r*0.25, y: a.y-r*0.15));p.closeSubpath()
        }
        fillAndInk(slice, color: "#F1E1B9", pen: fine)
        var peel = Path();peel.move(to: CGPoint(x: a.x-r*0.75, y: a.y-r*1.2))
        peel.addQuadCurve(to: CGPoint(x: a.x+r, y: a.y+2), control: CGPoint(x: a.x+r*1.3, y: a.y-r*1.4))
        line(peel, color: Color(hex: "#B95845"), pen: Pen(width: 1.25 * scale, wobble: 0.1 * scale))
        let seed = Path(ellipseIn: CGRect(x: a.x+0.5, y: a.y-r*0.5, width: 1.1, height: 2.1))
        context.fill(seed.applying(toView), with: .color(Color(hex: "#785747")))
    }

    private mutating func celery() {
        stick(color: "#ACC477", lean: -0.25)
        let tip = CGPoint(x: rim.center.x + rim.rx * 0.25 - 7.5, y: rim.center.y - 18)
        for i in 0..<3 {
            let a = CGPoint(x: tip.x + CGFloat(i)*1.4, y: tip.y + CGFloat(i)*3)
            leaf(at: a, angle: i % 2 == 0 ? -2.15 : -0.7, length: 7, color: "#789853")
        }
    }

    private mutating func berryOnRim(color: String) {
        let (anchor, side) = perch()
        let r = size * 0.6
        var berry = Path()
        let c = CGPoint(x: anchor.x + side * r * 0.2, y: anchor.y - r * 0.7)
        berry.move(to: CGPoint(x: c.x - r, y: c.y - r * 0.4))
        berry.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y - r * 0.4), control: CGPoint(x: c.x, y: c.y - r * 1.1))
        berry.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r * 1.1), control: CGPoint(x: c.x + r * 0.9, y: c.y + r * 0.6))
        berry.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y - r * 0.4), control: CGPoint(x: c.x - r * 0.9, y: c.y + r * 0.6))
        berry.closeSubpath()
        fillAndInk(berry, color: color)
        for _ in 0..<5 {
            let p = CGPoint(x: c.x + random.value(-r * 0.5...r * 0.5), y: c.y + random.value(-r * 0.2...r * 0.6))
            context.fill(Path(ellipseIn: CGRect(x: p.x - 0.5, y: p.y - 0.5, width: 1, height: 1)).applying(toView), with: .color(Color(hex: "#F4E3A1")))
        }
        leaf(at: CGPoint(x: c.x, y: c.y - r * 0.8), angle: -.pi / 2 - 0.5, length: r * 0.9, color: "#5E9B4C")
        leaf(at: CGPoint(x: c.x, y: c.y - r * 0.8), angle: -.pi / 2 + 0.5, length: r * 0.9, color: "#5E9B4C")
    }

    /// Two cubes of candied ginger on a pick, resting across the rim.
    private mutating func gingerPick() {
        let (start, end) = pickSupports
        var pick = Path()
        pick.move(to: start)
        pick.addLine(to: end)
        line(pick, pen: pen)
        for t in [0.38, 0.6] as [CGFloat] {
            let c = lerp(start, end, t)
            let side: CGFloat = 5.4
            let cube = Path(roundedRect: CGRect(x: c.x - side / 2, y: c.y - side / 2, width: side, height: side), cornerRadius: 1.2)
                .applying(CGAffineTransform(translationX: -c.x, y: -c.y).concatenating(CGAffineTransform(rotationAngle: random.value(-0.4...0.4)))
                    .concatenating(CGAffineTransform(translationX: c.x, y: c.y)))
            fillAndInk(cube, color: "#E3B868", pen: fine)
            for _ in 0..<3 {
                let p = CGPoint(x: c.x + random.value(-2...2), y: c.y + random.value(-2...2))
                context.fill(Path(ellipseIn: CGRect(x: p.x - 0.4, y: p.y - 0.4, width: 0.8, height: 0.8)).applying(toView), with: .color(theme.shine))
            }
        }
    }

    private mutating func beans() {
        for i in 0..<3 {
            let c = CGPoint(x: rim.center.x - 6 + CGFloat(i) * 6, y: surfaceY + random.value(-0.6...0.6))
            let bean = Path(ellipseIn: CGRect(x: -2.6, y: -1.7, width: 5.2, height: 3.4))
                .applying(CGAffineTransform(rotationAngle: random.value(-0.6...0.6)).concatenating(CGAffineTransform(translationX: c.x, y: c.y)))
            fillAndInk(bean, color: "#4A2C1A", pen: fine)
            var crease = Path()
            crease.move(to: CGPoint(x: c.x - 1.6, y: c.y))
            crease.addLine(to: CGPoint(x: c.x + 1.6, y: c.y))
            line(crease, color: Color(hex: "#C79A6B"))
        }
    }

    private mutating func specks(color: String) {
        for _ in 0..<14 {
            let p = CGPoint(x: rim.center.x + random.value(-rim.rx * 0.6...rim.rx * 0.6), y: surfaceY + random.value(-1.5...1.5))
            context.fill(Path(ellipseIn: CGRect(x: p.x - 0.55, y: p.y - 0.55, width: 1.1, height: 1.1)).applying(toView), with: .color(Color(hex: color)))
        }
    }

    private mutating func crust(color: String) {
        // Separate adhered crystals keep the glass lip visible. No painted white bracelet.
        let count = Int(rim.rx * 4)
        var salt = InkRandom(seed: color == "#FFFFFF" ? 910 : 911)
        for i in 0..<count {
            let angle = CGFloat(i) / CGFloat(count) * .pi * 2 + salt.value(-0.03...0.03)
            let point = rim.point(at: angle)
            let near = sin(angle) > 0
            let side = salt.value(0.65...1.35) * (near ? 1 : 0.65)
            let center = CGPoint(x: point.x + salt.value(-0.5...0.5), y: point.y + salt.value(-0.8...1.3) + (near ? 0.8 : 0))
            let crystal = Path { p in
                p.move(to: CGPoint(x: center.x - side * 0.6, y: center.y))
                p.addLine(to: CGPoint(x: center.x, y: center.y - side * 0.65))
                p.addLine(to: CGPoint(x: center.x + side * 0.6, y: center.y - side * 0.05))
                p.addLine(to: CGPoint(x: center.x + side * 0.22, y: center.y + side * 0.7))
                p.closeSubpath()
            }
            context.fill(crystal.applying(toView), with: .color(Color(hex: color).opacity(near ? 0.97 : 0.76)))
            context.stroke(crystal.applying(toView), with: .color(theme.inkSoft.opacity(0.36)), lineWidth: 0.22 * scale)
        }
    }

    private mutating func umbrella() {
        let base = CGPoint(x: rim.center.x - rim.rx * 0.38, y: min(surfaceY + 10, rim.center.y + 20))
        let top = CGPoint(x: base.x - 8, y: rim.center.y - 29)
        var shaft = Path(); shaft.move(to: CGPoint(x: top.x, y: top.y - 2)); shaft.addLine(to: base)
        line(shaft, color: theme.inkSoft, pen: Pen(width: 0.8 * scale, wobble: 0.1 * scale))
        let edge = [CGPoint(x: -17, y: 11), CGPoint(x: -11, y: 14), CGPoint(x: -3, y: 15),
                    CGPoint(x: 6, y: 14), CGPoint(x: 14, y: 11), CGPoint(x: 18, y: 8)]
        for i in 0..<edge.count-1 {
            let a = CGPoint(x: top.x + edge[i].x, y: top.y + edge[i].y)
            let b = CGPoint(x: top.x + edge[i+1].x, y: top.y + edge[i+1].y)
            let panel = Path { p in
                p.move(to: top);p.addQuadCurve(to: a, control: CGPoint(x: (top.x+a.x)*0.5, y: top.y+3))
                p.addQuadCurve(to: b, control: CGPoint(x: (a.x+b.x)*0.5, y: (a.y+b.y)*0.5-2))
                p.addQuadCurve(to: top, control: CGPoint(x: (top.x+b.x)*0.5, y: top.y+3));p.closeSubpath()
            }
            fillAndInk(panel, color: i % 2 == 0 ? "#D8826E" : "#EBA18B", pen: Pen(width: 0.55 * scale, wobble: 0.12 * scale))
        }
        let cap = Path(ellipseIn: CGRect(x: top.x-0.8, y: top.y-2.2, width: 1.6, height: 2.8))
        context.fill(cap.applying(toView), with: .color(theme.illustrationPaper.color))
        line(cap, color: theme.inkSoft, pen: fine)
    }

    private mutating func stick(color: String, lean: CGFloat) {
        let base = CGPoint(x: rim.center.x + rim.rx * 0.25, y: surfaceY + 6)
        let top = CGPoint(x: base.x + lean * 30, y: rim.center.y - 18)
        var shape = Path()
        shape.move(to: CGPoint(x: base.x - 2, y: base.y))
        shape.addLine(to: CGPoint(x: top.x - 2, y: top.y))
        shape.addLine(to: CGPoint(x: top.x + 2, y: top.y))
        shape.addLine(to: CGPoint(x: base.x + 2, y: base.y))
        shape.closeSubpath()
        fillAndInk(shape, color: color, pen: fine)
    }

    private mutating func flower(color: String, petals: Int, radius: CGFloat) {
        let c = CGPoint(x: rim.center.x + rim.rx * 0.2, y: surfaceY - 1)
        for i in 0..<petals {
            let angle = CGFloat(i) / CGFloat(petals) * 2 * .pi
            let p = CGPoint(x: c.x + cos(angle) * radius * 0.6, y: c.y + sin(angle) * radius * 0.35)
            fillAndInk(Path(ellipseIn: CGRect(x: p.x - radius * 0.45, y: p.y - radius * 0.3, width: radius * 0.9, height: radius * 0.6)), color: color, pen: fine)
        }
        context.fill(Path(ellipseIn: CGRect(x: c.x - 1.2, y: c.y - 0.9, width: 2.4, height: 1.8)).applying(toView), with: .color(Color(hex: "#F2C94C")))
    }

    private mutating func jasmine() {
        let spots = [CGPoint(x: rim.center.x - rim.rx * 0.2, y: surfaceY - 0.5), CGPoint(x: rim.center.x + rim.rx * 0.35, y: surfaceY + 0.8)]
        for c in spots {
            for i in 0..<5 {
                let angle = CGFloat(i) / 5 * 2 * .pi + 0.3
                var petal = Path()
                petal.move(to: c)
                petal.addQuadCurve(to: CGPoint(x: c.x + cos(angle) * 4.2, y: c.y + sin(angle) * 2.4),
                                   control: CGPoint(x: c.x + cos(angle - 0.5) * 3.2, y: c.y + sin(angle - 0.5) * 2))
                petal.addQuadCurve(to: c, control: CGPoint(x: c.x + cos(angle + 0.5) * 3.2, y: c.y + sin(angle + 0.5) * 2))
                fillAndInk(petal, color: "#FFFDF4", pen: fine)
            }
            context.fill(Path(ellipseIn: CGRect(x: c.x - 0.8, y: c.y - 0.6, width: 1.6, height: 1.2)).applying(toView), with: .color(Color(hex: "#E5C55A")))
        }
    }
}
