import Catalog
import SwiftUI

/// Fresh things and small table pieces drawn on their own, in the same ink as the glasses: what a recipe card sets
/// round a drink, and the decorations on a printed menu. Each rests on the ground of a 100 × 100 drawing with a
/// little shadow, so a row of them lines up.
public struct ProduceIllustration: View {
    /// Raw values match the decoration names saved in menu designs.
    public enum Kind: String, CaseIterable, Sendable {
        case lime, lemon, orange, grapefruit, pineapple, cherry, strawberry, berries, olive, cucumber
        case mint, basil, rosemary, egg, sugar, salt, ice, coffee, cinnamon, flower, candle, vase
    }

    let kind: Kind
    let seed: UInt64
    @Environment(\.inkTheme) private var theme

    public init(_ kind: Kind, seed: UInt64 = 1) {
        self.kind = kind
        self.seed = seed
    }

    public var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            let toView = CGAffineTransform(translationX: (size.width - 100 * scale) / 2, y: (size.height - 100 * scale) / 2)
                .scaledBy(x: scale, y: scale)
            var painter = ProducePainter(context: context, theme: theme, toView: toView, scale: scale,
                                         random: InkRandom(seed: seed &+ InkRandom.hash(kind.rawValue)))
            painter.draw(kind)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

extension ProduceIllustration.Kind {
    /// The fresh thing drawn for an ingredient: the fruit for its juice, beans for coffee. Nil for anything that comes
    /// in a bottle, a carton or a jar.
    public init?(ingredient: IngredientID) {
        guard let kind = Self.ingredients[ingredient.rawValue] else { return nil }
        self = kind
    }

    private static let ingredients: [String: Self] = [
        "lime": .lime, "lime_juice": .lime, "lemon": .lemon, "lemon_juice": .lemon, "orange": .orange, "orange_juice": .orange,
        "grapefruit": .grapefruit, "grapefruit_juice": .grapefruit, "pineapple": .pineapple, "pineapple_juice": .pineapple,
        "cocktail_cherry": .cherry, "strawberry": .strawberry, "blackberries": .berries, "olives": .olive, "cucumber": .cucumber,
        "mint": .mint, "basil": .basil, "rosemary": .rosemary, "egg": .egg, "egg_white": .egg,
        "sugar": .sugar, "vanilla_sugar": .sugar, "salt": .salt, "celery_salt": .salt, "black_salt": .salt,
        "coffee": .coffee, "espresso": .coffee, "instant_coffee": .coffee, "cinnamon": .cinnamon,
    ]

    /// Where the drawing and its shadow fall in the 100 × 100 frame, so pieces can be set close without touching.
    public var drawn: CGRect {
        let (minX, minY, maxX): (CGFloat, CGFloat, CGFloat) = switch self {
        case .lime: (16, 39, 87)
        case .lemon: (9, 39, 90)
        case .orange: (14, 35, 90)
        case .grapefruit: (12, 46, 92)
        case .pineapple: (20, 28, 84)
        case .cherry: (27, 16, 77)
        case .strawberry: (21, 51, 78)
        case .berries: (23, 44, 77)
        case .olive: (13, 45, 89)
        case .cucumber: (11, 62, 94)
        case .mint: (15, 29, 93)
        case .basil: (15, 27, 95)
        case .rosemary: (13, 43, 89)
        case .egg: (22, 43, 83)
        case .sugar: (18, 52, 82)
        case .salt: (19, 61, 90)
        case .ice: (18, 48, 82)
        case .coffee: (20, 67, 84)
        case .cinnamon: (13, 51, 89)
        case .flower: (11, 28, 90)
        case .candle: (26, 6, 74)
        case .vase: (30, 8, 70)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: 91 - minY)
    }
}

struct ProducePainter: InkPainting {
    var context: GraphicsContext
    let theme: InkTheme
    let toView: CGAffineTransform
    let scale: CGFloat
    var random: InkRandom

    /// Where everything rests.
    private static let ground: CGFloat = 88

    mutating func draw(_ kind: ProduceIllustration.Kind) {
        switch kind {
        case .lime: citrus(rind: "#5F9A2E", flesh: "#B8D46A", leafy: true, oval: false, size: 0.92)
        case .lemon: citrus(rind: "#E9B92F", flesh: "#F6DD72", leafy: true, oval: true, size: 1)
        case .orange: citrus(rind: "#E07B12", flesh: "#F6AE45", leafy: true, oval: false, size: 1)
        case .grapefruit: citrus(rind: "#E8955A", flesh: "#F49A84", leafy: false, oval: false, size: 1.06)
        case .pineapple: pineapple()
        case .cherry: cherries()
        case .strawberry: strawberry()
        case .berries: berries()
        case .olive: olives()
        case .cucumber: cucumber()
        case .mint: herb(leaf: .mint)
        case .basil: herb(leaf: .basil)
        case .rosemary: rosemary()
        case .egg: egg()
        case .sugar: sugar()
        case .salt: salt()
        case .ice: ice()
        case .coffee: coffee()
        case .cinnamon: cinnamon()
        case .flower: blossomSprig()
        case .candle: candle()
        case .vase: vase()
        }
    }

    // MARK: - Ground

    /// A soft shadow on the ground under something `width` wide centred at `x`.
    private func shadow(_ x: CGFloat, width: CGFloat) {
        let path = Path(ellipseIn: CGRect(x: x - width / 2, y: Self.ground - 2.4, width: width, height: 4.8))
        context.fill(path.applying(toView), with: .color(theme.ink.opacity(theme.isNight ? 0.24 : 0.08)))
    }

    private func turn(_ angle: CGFloat, at point: CGPoint) -> CGAffineTransform {
        CGAffineTransform(rotationAngle: angle).concatenating(CGAffineTransform(translationX: point.x, y: point.y))
    }

    private var shine: Color { theme.shine.opacity(0.85) }

    private func glint(at point: CGPoint, width: CGFloat, height: CGFloat, angle: CGFloat = -0.55) {
        tint(Path(ellipseIn: CGRect(x: -width / 2, y: -height / 2, width: width, height: height)).applying(turn(angle, at: point)), shine)
    }

    // MARK: - Fruit

    /// A whole fruit behind and a half in front, its cut face turned to us and tipped up a little.
    private mutating func citrus(rind: String, flesh: String, leafy: Bool, oval: Bool, size k: CGFloat) {
        shadow(52, width: 76 * k)
        let c = CGPoint(x: 36, y: Self.ground - (oval ? 17.5 : 19.5) * k)
        let (rx, ry) = (oval ? 23 * k : 20 * k, oval ? 17.5 * k : 19.5 * k)
        let whole: Path = oval
            ? Path { p in
                // A lemon, pointed at both ends.
                p.move(to: CGPoint(x: c.x - rx - 3, y: c.y))
                p.addCurve(to: CGPoint(x: c.x + rx + 3, y: c.y),
                           control1: CGPoint(x: c.x - rx * 0.7, y: c.y - ry * 1.38), control2: CGPoint(x: c.x + rx * 0.7, y: c.y - ry * 1.38))
                p.addCurve(to: CGPoint(x: c.x - rx - 3, y: c.y),
                           control1: CGPoint(x: c.x + rx * 0.7, y: c.y + ry * 1.38), control2: CGPoint(x: c.x - rx * 0.7, y: c.y + ry * 1.38))
                p.closeSubpath()
            }
            : Path(ellipseIn: CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2))
        if leafy {
            leaf(at: CGPoint(x: c.x + rx * 0.12, y: c.y - ry * 0.95), angle: -0.95, length: 18 * k, color: "#4E8A3E")
        }
        fillAndInk(whole, color: rind)
        let deep = RGB(hex: rind).mix(RGB(hex: "#3A2A18"), 0.35).color
        if detail >= 1 {
            shade(whole, toward: CGRect(x: c.x - rx * 0.45, y: c.y - ry * 0.3, width: rx * 2.2, height: ry * 2.1), color: deep.opacity(0.35))
        }
        if detail >= 2 {
            var pores = Path()
            for _ in 0..<18 {
                let angle = random.value(0...(2 * .pi)), reach = sqrt(random.value(0.05...0.85))
                let p = CGPoint(x: c.x + cos(angle) * rx * reach, y: c.y + sin(angle) * ry * reach)
                pores.addEllipse(in: CGRect(x: p.x - 0.4, y: p.y - 0.4, width: 0.8, height: 0.8))
            }
            tint(pores, deep.opacity(0.4))
        }
        glint(at: CGPoint(x: c.x - rx * 0.45, y: c.y - ry * 0.48), width: rx * 0.38, height: ry * 0.2)
        tint(Path(ellipseIn: CGRect(x: c.x + rx * 0.12 - 1.4, y: c.y - ry * 0.98 - 1, width: 2.8, height: 2)), Color(hex: "#5C4A2A"))

        // The half: its rind shows as a rim below and right of the face.
        let h = CGPoint(x: 64, y: Self.ground - 15.5 * k), r = 17 * k
        let face = CGAffineTransform(scaleX: 1, y: 0.84).concatenating(turn(-0.1, at: h))
        let back = Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
            .applying(face.concatenating(CGAffineTransform(translationX: 1.6 * k, y: 3.4 * k)))
        fillAndInk(back, paint: RGB(hex: rind).mix(RGB(hex: "#3A2A18"), 0.12).color)
        citrusFace(radius: r, rind: rind, flesh: flesh, segments: 10, transform: face)
    }

    /// A thick wedge cut from a pineapple ring, standing on one cut face, the slice's depth showing along its skin.
    private mutating func pineapple() {
        shadow(52, width: 64)
        let tip = CGPoint(x: 24, y: Self.ground - 1), top = CGPoint(x: 42, y: 34)
        let end = CGPoint(x: 80, y: Self.ground - 1), bow = CGPoint(x: 80, y: 47)
        let far = Path { p in p.move(to: tip); p.addLine(to: top); p.addQuadCurve(to: end, control: bow); p.closeSubpath() }
        fillAndInk(far.applying(CGAffineTransform(translationX: 2, y: -5.5)), color: "#8F8442", pen: fine)
        pineappleWedge(tip: tip, top: top, end: end, bow: bow)
    }

    /// Two cherries joined at the stem, a leaf where they meet.
    private mutating func cherries() {
        shadow(52, width: 50)
        let a = CGPoint(x: 40, y: Self.ground - 11), b = CGPoint(x: 63, y: Self.ground - 10)
        let joint = CGPoint(x: 57, y: 24)
        cherryStem(from: a, radius: 11, to: joint, bend: CGPoint(x: 38, y: 42))
        cherryStem(from: b, radius: 10, to: joint, bend: CGPoint(x: 67, y: 46))
        leaf(at: CGPoint(x: joint.x - 0.5, y: joint.y + 0.5), angle: -0.4, length: 17, color: "#4E8A3E")
        cherryFruit(at: a, radius: 11)
        cherryFruit(at: b, radius: 10)
    }

    /// A strawberry on its side, tip toward the front, seeds set in its skin and its calyx spread.
    private mutating func strawberry() {
        shadow(50, width: 56)
        let place = turn(0.3, at: CGPoint(x: 47, y: Self.ground - 17))
        let berry = Path { p in
            p.move(to: CGPoint(x: 21, y: 0))
            p.addCurve(to: CGPoint(x: -15, y: -15), control1: CGPoint(x: 15, y: -10), control2: CGPoint(x: -3, y: -17))
            p.addCurve(to: CGPoint(x: -15, y: 15), control1: CGPoint(x: -23, y: -10), control2: CGPoint(x: -23, y: 10))
            p.addCurve(to: CGPoint(x: 21, y: 0), control1: CGPoint(x: -3, y: 17), control2: CGPoint(x: 15, y: 10))
            p.closeSubpath()
        }.applying(place)
        fillAndInk(berry, color: "#D23A3A")
        if detail >= 1 {
            shade(berry, toward: CGRect(x: 30, y: 62, width: 50, height: 40), color: Color(hex: "#8E1A22").opacity(0.4))
            var seeds = Path()
            for (x, y) in [(-8, -8), (-8, 0), (-8, 8), (0, -11), (0, -4), (0, 4), (0, 11), (8, -7), (8, 0), (8, 7), (14, -3), (14, 3)]
                as [(CGFloat, CGFloat)] {
                let p = CGPoint(x: x, y: y).applying(place)
                seeds.addEllipse(in: CGRect(x: p.x - 0.7, y: p.y - 1, width: 1.4, height: 2))
            }
            tint(seeds, Color(hex: "#F4E3A1"))
        }
        let calyx = CGPoint(x: -17, y: 0).applying(place)
        for angle in [2.3, 2.75, 3.14, 3.53, 3.98] as [CGFloat] {
            leaf(at: calyx, angle: angle + 0.3, length: 9, color: "#4E8A3E")
        }
        var stem = Path(); stem.move(to: calyx); stem.addLine(to: CGPoint(x: calyx.x - 7, y: calyx.y - 6))
        line(stem, color: stalk("#4E7D3B"), pen: Pen(width: 1.2 * scale, wobble: 0.1 * scale, taper: 1.5 * scale))
        glint(at: CGPoint(x: -2, y: -9).applying(place), width: 7, height: 2.6, angle: -0.2)
    }

    /// A small heap of blueberries, each with its dusty bloom and the star at its end.
    private mutating func berries() {
        shadow(50, width: 54)
        let heap: [(CGFloat, CGFloat, CGFloat)] = [(50, 53, 7.6), (42, 66, 8), (58, 66.5, 8.2), (34, 80, 8), (50, 81, 8.5), (66, 79.5, 8)]
        for (x, y, r) in heap {
            let berry = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            fillAndInk(berry, color: "#4C5288")
            guard detail >= 1 else { continue }
            tint(Path(ellipseIn: CGRect(x: x - r * 0.85, y: y - r * 0.85, width: r * 1.2, height: r * 1.1)), Color(hex: "#9DA2CC").opacity(0.4))
            var star = Path()
            for i in 0..<5 {
                let angle = CGFloat(i) * 2 * .pi / 5 - .pi / 2
                star.move(to: CGPoint(x: x + r * 0.3, y: y - r * 0.45))
                star.addLine(to: CGPoint(x: x + r * 0.3 + cos(angle) * r * 0.24, y: y - r * 0.45 + sin(angle) * r * 0.24))
            }
            line(star, color: Color(hex: "#262A4F").opacity(0.8), pen: Pen(width: 0.5 * scale, wobble: 0.05 * scale, taper: 0.6 * scale))
        }
    }

    /// Three olives on a cocktail pick, each with its pimento.
    private mutating func olives() {
        shadow(52, width: 68)
        let start = CGPoint(x: 14, y: 78), end = CGPoint(x: 88, y: 46)
        var pick = Path(); pick.move(to: start); pick.addLine(to: end)
        line(pick, color: Color(hex: "#A98A5E"), pen: Pen(width: 1.5 * scale, wobble: 0.15 * scale, taper: 2 * scale))
        let angle = atan2(end.y - start.y, end.x - start.x)
        for t in [0.34, 0.53, 0.72] as [CGFloat] {
            let c = lerp(start, end, t), place = turn(angle, at: c)
            let olive = Path(ellipseIn: CGRect(x: -9.5, y: -7.6, width: 19, height: 15.2)).applying(place)
            fillAndInk(olive, color: "#8E9C45")
            if detail >= 1 {
                shade(olive, toward: CGRect(x: c.x - 5, y: c.y - 3, width: 20, height: 16), color: Color(hex: "#4E5A22").opacity(0.35))
            }
            tint(Path(ellipseIn: CGRect(x: 5.4, y: -3.2, width: 5, height: 6.4)).applying(place), Color(hex: "#C2452E"))
            glint(at: CGPoint(x: -3, y: -4).applying(place), width: 5, height: 2, angle: angle)
        }
    }

    /// A short cucumber chunk lying down, its cut end toward us, and two slices in front.
    private mutating func cucumber() {
        shadow(50, width: 76)
        let skin = "#4E7D3A", flesh = Color(hex: "#DDE6B6"), seed = Color(hex: "#F3EED2")
        let chunk = Path(roundedRect: CGRect(x: 12, y: Self.ground - 25, width: 48, height: 24), cornerRadius: 11)
        fillAndInk(chunk, color: skin)
        if detail >= 1 {
            var stripes = Path()
            for y in [Self.ground - 20, Self.ground - 13, Self.ground - 6] {
                stripes.move(to: CGPoint(x: 18, y: y)); stripes.addLine(to: CGPoint(x: 54, y: y + 0.5))
            }
            line(stripes, color: Color(hex: "#86AA62").opacity(0.8), pen: Pen(width: 0.8 * scale, wobble: 0.2 * scale, taper: 3 * scale))
        }
        func face(_ c: CGPoint, rx: CGFloat, ry: CGFloat) {
            tint(Path(ellipseIn: CGRect(x: c.x - rx * 0.86, y: c.y - ry * 0.88, width: rx * 1.72, height: ry * 1.76)), flesh)
            var seeds = Path()
            for i in 0..<6 {
                let a = CGFloat(i) * .pi / 3 + 0.3
                let p = CGPoint(x: c.x + cos(a) * rx * 0.36, y: c.y + sin(a) * ry * 0.36)
                seeds.addEllipse(in: CGRect(x: p.x - rx * 0.07, y: p.y - ry * 0.11, width: rx * 0.14, height: ry * 0.22))
            }
            tint(seeds, seed)
        }
        let end = CGPoint(x: 58, y: Self.ground - 13)
        fillAndInk(Path(ellipseIn: CGRect(x: end.x - 6.5, y: end.y - 12, width: 13, height: 24)), color: skin, pen: fine)
        face(end, rx: 6.5, ry: 12)
        for (x, y, r) in [(70, Self.ground - 9, 9.5), (85, Self.ground - 7.5, 8.5)] as [(CGFloat, CGFloat, CGFloat)] {
            let c = CGPoint(x: x, y: y)
            fillAndInk(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.82, width: r * 2, height: r * 1.64)), color: skin, pen: fine)
            face(c, rx: r, ry: r * 0.82)
        }
    }

    // MARK: - Herbs

    private enum HerbLeaf { case mint, basil }

    /// A sprig laid down, leaves well apart in opposite pairs along the stem and three small ones at its tip. Mint's
    /// leaves are small and pointed in two greens, as on the rim; basil's larger, brighter and glossy.
    private mutating func herb(leaf kind: HerbLeaf) {
        shadow(52, width: 70)
        let base = CGPoint(x: 16, y: 76), tip = CGPoint(x: 82, y: 40)
        let bend = CGPoint(x: 50, y: 64)
        var stem = Path(); stem.move(to: base); stem.addQuadCurve(to: tip, control: bend)
        line(stem, pen: fine)
        let lean = atan2(tip.y - bend.y, tip.x - bend.x)
        let colors = kind == .mint ? ["#649B50", "#467E43"] : ["#4E9A44", "#3F8A3A"]
        let pairs: [(CGFloat, CGFloat)] = kind == .mint ? [(0.28, 18), (0.52, 16.5), (0.76, 14.5)] : [(0.34, 23), (0.68, 19)]
        for (index, (t, length)) in pairs.enumerated() {
            let node = lerp(lerp(base, bend, t), lerp(bend, tip, t), t)
            for side in [-1.0, 1.0] as [CGFloat] {
                herbLeaf(kind, at: node, angle: lean + side * 1.1, length: length, color: colors[(index + (side > 0 ? 1 : 0)) % 2])
            }
        }
        for (spread, length) in [(-0.55, kind == .mint ? 11 : 13), (0.55, kind == .mint ? 10.5 : 12.5), (0, kind == .mint ? 12 : 14)]
            as [(CGFloat, CGFloat)] {
            herbLeaf(kind, at: tip, angle: lean + spread, length: length, color: kind == .mint ? "#649B50" : "#6DB255")
        }
    }

    private mutating func herbLeaf(_ kind: HerbLeaf, at point: CGPoint, angle: CGFloat, length: CGFloat, color: String) {
        leaf(at: point, angle: angle, length: length, color: color)
        guard kind == .basil, detail >= 1 else { return }
        var gloss = Path()
        gloss.move(to: CGPoint(x: length * 0.3, y: -length * 0.12)); gloss.addLine(to: CGPoint(x: length * 0.62, y: -length * 0.14))
        line(gloss.applying(turn(angle, at: point)), color: shine, pen: Pen(width: 0.6 * scale, wobble: 0.08 * scale, taper: 1.2 * scale))
    }

    /// Two sprigs of rosemary crossed, their needles angled toward the tips.
    private mutating func rosemary() {
        shadow(52, width: 74)
        for (base, tip) in [(CGPoint(x: 14, y: 80), CGPoint(x: 84, y: 46)), (CGPoint(x: 22, y: 60), CGPoint(x: 88, y: 78))] {
            var stem = Path(); stem.move(to: base); stem.addLine(to: tip)
            line(stem, color: stalk("#6B5A3A"), pen: Pen(width: 1.2 * scale, wobble: 0.2 * scale, taper: 2 * scale))
            let angle = atan2(tip.y - base.y, tip.x - base.x)
            var needles = Path()
            let count = detail >= 1 ? 16 : 9
            for i in 1..<count {
                let t = CGFloat(i) / CGFloat(count)
                let p = lerp(base, tip, t), length: CGFloat = 7.5 * (1 - t * 0.35)
                for side in [-1.0, 1.0] as [CGFloat] {
                    let a = angle + side * 0.75
                    needles.move(to: p)
                    needles.addLine(to: CGPoint(x: p.x + cos(a) * length, y: p.y + sin(a) * length))
                }
            }
            line(needles, color: stalk("#4C7A44"), pen: Pen(width: 1.0 * scale, wobble: 0.1 * scale, taper: 2.2 * scale))
        }
    }

    // MARK: - Pantry

    /// An egg lying a little tilted, and half a cracked shell in front.
    private mutating func egg() {
        shadow(52, width: 60)
        let shell = Color(hex: "#F3E6D0"), deep = Color(hex: "#B9A485").opacity(0.4)
        let place = turn(-0.35, at: CGPoint(x: 40, y: Self.ground - 21))
        let whole = Path { p in
            p.move(to: CGPoint(x: 0, y: -24))
            p.addCurve(to: CGPoint(x: 17, y: 2), control1: CGPoint(x: 10, y: -24), control2: CGPoint(x: 17, y: -12))
            p.addCurve(to: CGPoint(x: 0, y: 21), control1: CGPoint(x: 17, y: 14), control2: CGPoint(x: 9, y: 21))
            p.addCurve(to: CGPoint(x: -17, y: 2), control1: CGPoint(x: -9, y: 21), control2: CGPoint(x: -17, y: 14))
            p.addCurve(to: CGPoint(x: 0, y: -24), control1: CGPoint(x: -17, y: -12), control2: CGPoint(x: -10, y: -24))
            p.closeSubpath()
        }.applying(place)
        fillAndInk(whole, paint: shell)
        if detail >= 1 { shade(whole, toward: CGRect(x: 34, y: 50, width: 40, height: 44), color: deep) }
        glint(at: CGPoint(x: -6, y: -10).applying(place), width: 7, height: 3)
        // The half shell: a jagged lip over a round bowl, the inside a shade deeper.
        let c = CGPoint(x: 70, y: Self.ground - 9)
        let teeth: [(CGFloat, CGFloat)] = [(-12, 0), (-8.5, -3.5), (-5, 0.5), (-1.5, -4.5), (2, 0), (5.5, -3.2), (9, 0.6), (12, -1)]
        let lip = teeth.map { CGPoint(x: c.x + $0.0, y: c.y + $0.1) }
        let half = Path { p in
            p.move(to: lip[0]); for q in lip.dropFirst() { p.addLine(to: q) }
            p.addCurve(to: lip[0], control1: CGPoint(x: c.x + 12, y: c.y + 12), control2: CGPoint(x: c.x - 12, y: c.y + 12))
            p.closeSubpath()
        }
        fillAndInk(half, paint: shell, pen: fine)
        var inside = Path(); inside.move(to: CGPoint(x: c.x - 10, y: c.y + 1.5))
        inside.addQuadCurve(to: CGPoint(x: c.x + 10, y: c.y + 1.5), control: CGPoint(x: c.x, y: c.y + 5))
        line(inside, color: theme.inkSoft.opacity(0.45), pen: fine)
    }

    /// Two sugar cubes and a few loose crystals.
    private mutating func sugar() {
        shadow(50, width: 64)
        sugarCube(at: CGPoint(x: 64, y: Self.ground - 1.5), size: 19)
        sugarCube(at: CGPoint(x: 38, y: Self.ground), size: 21)
        var crystals = Path()
        for (x, y) in [(76, Self.ground - 1), (80, Self.ground), (22, Self.ground - 0.5)] as [(CGFloat, CGFloat)] {
            crystals.addRect(CGRect(x: x - 1, y: y - 1.6, width: 2, height: 2))
        }
        tint(crystals, Color(hex: "#FFFDF6"))
        line(crystals, color: theme.inkSoft.opacity(0.5), pen: Pen(width: 0.4 * scale, wobble: 0.05 * scale))
    }

    /// A sugar cube resting on its bottom corner `base`, in a gentle three-quarter view: the top lightest, the right face
    /// in shade.
    private mutating func sugarCube(at base: CGPoint, size s: CGFloat) {
        let w = s * 0.62, h = s * 0.34
        let b = base, lb = CGPoint(x: b.x - w, y: b.y - h), rb = CGPoint(x: b.x + w, y: b.y - h)
        let tf = CGPoint(x: b.x, y: b.y - s), tl = CGPoint(x: lb.x, y: lb.y - s), tr = CGPoint(x: rb.x, y: rb.y - s)
        let tb = CGPoint(x: b.x, y: b.y - 2 * h - s)
        func face(_ points: [CGPoint]) -> Path {
            Path { p in p.move(to: points[0]); for q in points.dropFirst() { p.addLine(to: q) }; p.closeSubpath() }
        }
        fillAndInk(face([b, lb, tl, tf]), color: "#F2EEE4", pen: fine)
        fillAndInk(face([b, rb, tr, tf]), color: "#DDD7CA", pen: fine)
        fillAndInk(face([tf, tl, tb, tr]), color: "#FFFDF6", pen: fine)
        guard detail >= 1 else { return }
        var specks = Path()
        for _ in 0..<10 {
            let p = CGPoint(x: b.x + random.value(-w * 0.8...w * 0.8), y: b.y - random.value(h * 0.4...(s + h * 0.8)))
            specks.addEllipse(in: CGRect(x: p.x - 0.35, y: p.y - 0.35, width: 0.7, height: 0.7))
        }
        tint(specks, theme.inkSoft.opacity(0.35))
    }

    /// A little dish of salt, heaped, a few crystals spilled beside it.
    private mutating func salt() {
        shadow(52, width: 66)
        let rimY = Self.ground - 15
        let back = Path { p in
            p.move(to: CGPoint(x: 24, y: rimY)); p.addQuadCurve(to: CGPoint(x: 76, y: rimY), control: CGPoint(x: 50, y: rimY - 9))
        }
        line(back, pen: fine)
        let heap = Path { p in
            p.move(to: CGPoint(x: 28, y: rimY + 1))
            p.addCurve(to: CGPoint(x: 72, y: rimY + 1), control1: CGPoint(x: 38, y: rimY - 15), control2: CGPoint(x: 60, y: rimY - 16))
            p.closeSubpath()
        }
        fillAndInk(heap, color: "#FFFFFF", pen: fine)
        let dish = Path { p in
            p.move(to: CGPoint(x: 24, y: rimY))
            p.addQuadCurve(to: CGPoint(x: 76, y: rimY), control: CGPoint(x: 50, y: rimY + 9))
            p.addCurve(to: CGPoint(x: 60, y: Self.ground - 0.5), control1: CGPoint(x: 75, y: rimY + 9), control2: CGPoint(x: 68, y: Self.ground - 1))
            p.addLine(to: CGPoint(x: 40, y: Self.ground - 0.5))
            p.addCurve(to: CGPoint(x: 24, y: rimY), control1: CGPoint(x: 32, y: Self.ground - 1), control2: CGPoint(x: 25, y: rimY + 9))
            p.closeSubpath()
        }
        fillAndInk(dish, color: "#F3F0E8")
        if detail >= 1 {
            var crystals = Path()
            for _ in 0..<12 {
                let p = CGPoint(x: random.value(36...64), y: random.value((rimY - 10)...(rimY - 1)))
                crystals.move(to: CGPoint(x: p.x - 0.8, y: p.y)); crystals.addLine(to: CGPoint(x: p.x + 0.4, y: p.y - 0.9))
            }
            line(crystals, color: theme.inkSoft.opacity(0.45), pen: Pen(width: 0.5 * scale, wobble: 0.05 * scale, taper: 0.5 * scale))
        }
        var spilled = Path()
        for (x, y) in [(80, Self.ground - 1.5), (84, Self.ground - 0.5), (88, Self.ground - 2)] as [(CGFloat, CGFloat)] {
            spilled.move(to: CGPoint(x: x - 1.2, y: y)); spilled.addLine(to: CGPoint(x: x, y: y - 1.4))
            spilled.addLine(to: CGPoint(x: x + 1.2, y: y)); spilled.closeSubpath()
        }
        tint(spilled, Color(hex: "#FFFFFF"))
        line(spilled, color: theme.inkSoft.opacity(0.5), pen: Pen(width: 0.4 * scale, wobble: 0.05 * scale))
    }

    /// Three cubes of ice, one resting on the other two.
    private mutating func ice() {
        shadow(50, width: 64)
        iceCube(at: CGPoint(x: 63, y: Self.ground - 1), size: 21, turn: 0.16)
        iceCube(at: CGPoint(x: 37, y: Self.ground), size: 22, turn: -0.1)
        iceCube(at: CGPoint(x: 52, y: Self.ground - 20), size: 19, turn: 0.3)
    }

    /// An ice cube with softened edges standing on `base`: a pale, cold fill, a brighter face toward the light.
    private mutating func iceCube(at base: CGPoint, size s: CGFloat, turn angle: CGFloat) {
        let place = turn(angle, at: base)
        let cube = Path(roundedRect: CGRect(x: -s / 2, y: -s, width: s, height: s), cornerRadius: s * 0.24).applying(place)
        let cold = theme.illustrationPaper.mix(RGB(hex: "#CFE6EE"), theme.isNight ? 0.45 : 0.9)
        fillAndInk(cube, paint: cold.color, pen: fine)
        let face = Path(roundedRect: CGRect(x: -s * 0.38, y: -s * 0.86, width: s * 0.62, height: s * 0.6), cornerRadius: s * 0.16)
        tint(face.applying(place), theme.illustrationPaper.mix(RGB(r: 1, g: 1, b: 1), 0.75).color.opacity(0.55))
        var edge = Path(); edge.move(to: CGPoint(x: -s * 0.36, y: -s * 0.3)); edge.addLine(to: CGPoint(x: -s * 0.36, y: -s * 0.72))
        line(edge.applying(place), color: shine, pen: Pen(width: 0.9 * scale, wobble: 0.08 * scale, taper: 1.5 * scale))
    }

    /// Roasted coffee beans scattered, each with its crease.
    private mutating func coffee() {
        shadow(52, width: 64)
        let beans: [(CGFloat, CGFloat, CGFloat)] = [(38, 74, -0.8), (54, 73, 0.3), (68, 74, -0.5),
                                                    (28, 83, 0.4), (44, 84.5, -0.3), (60, 83, 0.9), (75, 84, 0.2)]
        for (x, y, angle) in beans {
            let place = turn(angle, at: CGPoint(x: x, y: y))
            fillAndInk(Path(ellipseIn: CGRect(x: -7, y: -4.8, width: 14, height: 9.6)).applying(place), color: "#5A3420", pen: fine)
            var crease = Path(); crease.move(to: CGPoint(x: -5.4, y: 0.6))
            crease.addCurve(to: CGPoint(x: 5.4, y: -0.6), control1: CGPoint(x: -2, y: -2.2), control2: CGPoint(x: 2, y: 2.2))
            line(crease.applying(place), color: Color(hex: "#C79A6B"), pen: Pen(width: 0.6 * scale, wobble: 0.06 * scale, taper: 1.2 * scale))
            if detail >= 1 { glint(at: CGPoint(x: -2.8, y: -2.6).applying(place), width: 3.4, height: 1.3, angle: angle) }
        }
    }

    /// Two quills of cinnamon crossed, the near ends showing their scrolls.
    private mutating func cinnamon() {
        shadow(52, width: 72)
        quill(from: CGPoint(x: 18, y: 64), to: CGPoint(x: 86, y: 80), width: 8.5)
        quill(from: CGPoint(x: 14, y: 80), to: CGPoint(x: 82, y: 56), width: 9)
    }

    private mutating func quill(from a: CGPoint, to b: CGPoint, width w: CGFloat) {
        let length = hypot(b.x - a.x, b.y - a.y), place = turn(atan2(b.y - a.y, b.x - a.x), at: a)
        fillAndInk(Path(roundedRect: CGRect(x: 0, y: -w / 2, width: length, height: w), cornerRadius: w * 0.3).applying(place),
                   color: "#9A5B2E", pen: fine)
        if detail >= 1 {
            var grain = Path()
            for y in [-w * 0.16, w * 0.2] {
                grain.move(to: CGPoint(x: 5, y: y)); grain.addLine(to: CGPoint(x: length - 7, y: y + random.value(-0.4...0.4)))
            }
            line(grain.applying(place), color: Color(hex: "#6E3D1C").opacity(0.55), pen: Pen(width: 0.6 * scale, wobble: 0.2 * scale, taper: 3 * scale))
        }
        let end = Path(ellipseIn: CGRect(x: length - w * 0.3, y: -w * 0.5, width: w * 0.6, height: w)).applying(place)
        fillAndInk(end, color: "#B97A45", pen: fine)
        var scroll = Path(); scroll.move(to: CGPoint(x: length, y: w * 0.28))
        scroll.addQuadCurve(to: CGPoint(x: length - w * 0.06, y: -w * 0.1), control: CGPoint(x: length + w * 0.22, y: w * 0.05))
        line(scroll.applying(place), color: Color(hex: "#6E3D1C"), pen: Pen(width: 0.5 * scale, wobble: 0.05 * scale, taper: 0.8 * scale))
    }

    // MARK: - Table

    /// A sprig of blossom laid down: a dark twig, three flowers open, two in bud, a few small leaves.
    private mutating func blossomSprig() {
        shadow(52, width: 72)
        var twig = Path(); twig.move(to: CGPoint(x: 12, y: 82))
        twig.addQuadCurve(to: CGPoint(x: 88, y: 36), control: CGPoint(x: 46, y: 78))
        for (from, to) in [(CGPoint(x: 40, y: 72), CGPoint(x: 36, y: 60)), (CGPoint(x: 62, y: 62), CGPoint(x: 62, y: 48))] {
            twig.move(to: from); twig.addLine(to: to)
        }
        line(twig, color: stalk("#6B4A35"), pen: Pen(width: 1.5 * scale, wobble: 0.2 * scale, taper: 3 * scale))
        leaf(at: CGPoint(x: 28, y: 78), angle: -0.7, length: 12, color: "#6E9A4E")
        leaf(at: CGPoint(x: 72, y: 54), angle: -2.3, length: 11, color: "#6E9A4E")
        for (point, radius) in [(CGPoint(x: 50, y: 70), 2.8), (CGPoint(x: 86, y: 32), 3.0)] as [(CGPoint, CGFloat)] {
            fillAndInk(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius * 1.3, width: radius * 2, height: radius * 2.6)),
                       color: "#EFA7B7", pen: fine)
        }
        blossom(at: CGPoint(x: 36, y: 58), radius: 9, angle: 0.2)
        blossom(at: CGPoint(x: 62, y: 46), radius: 10, angle: -0.3)
        blossom(at: CGPoint(x: 78, y: 40), radius: 7.5, angle: 0.5)
    }

    private mutating func blossom(at c: CGPoint, radius r: CGFloat, angle: CGFloat) {
        for i in 0..<5 {
            let a = angle + CGFloat(i) * 2 * .pi / 5
            let petal = Path(ellipseIn: CGRect(x: -r * 0.5, y: -r * 0.4, width: r, height: r * 0.8))
                .applying(turn(a, at: CGPoint(x: c.x + cos(a) * r * 0.52, y: c.y + sin(a) * r * 0.52)))
            fillAndInk(petal, color: "#F4BFCB", pen: fine)
        }
        tint(Path(ellipseIn: CGRect(x: c.x - r * 0.3, y: c.y - r * 0.3, width: r * 0.6, height: r * 0.6)), Color(hex: "#D9667F"))
        guard detail >= 1 else { return }
        var stamens = Path()
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3 + angle
            let p = CGPoint(x: c.x + cos(a) * r * 0.36, y: c.y + sin(a) * r * 0.36)
            stamens.addEllipse(in: CGRect(x: p.x - 0.7, y: p.y - 0.7, width: 1.4, height: 1.4))
        }
        tint(stamens, Color(hex: "#E9C45A"))
    }

    /// A short pillar candle in a brass dish, its flame and a little glow.
    private mutating func candle() {
        shadow(50, width: 48)
        let flame = CGPoint(x: 50, y: 22)
        context.fill(Path(ellipseIn: CGRect(x: flame.x - 20, y: flame.y - 20, width: 40, height: 40)).applying(toView),
                     with: .radialGradient(Gradient(colors: [Color(hex: "#F9D86B").opacity(theme.isNight ? 0.45 : 0.3), .clear]),
                                           center: flame.applying(toView), startRadius: 0, endRadius: 20 * scale))
        let dish = Path { p in
            p.move(to: CGPoint(x: 28, y: Self.ground - 7))
            p.addQuadCurve(to: CGPoint(x: 72, y: Self.ground - 7), control: CGPoint(x: 50, y: Self.ground - 12))
            p.addQuadCurve(to: CGPoint(x: 28, y: Self.ground - 7), control: CGPoint(x: 50, y: Self.ground + 4))
            p.closeSubpath()
        }
        fillAndInk(dish, color: "#C9A45C")
        let body = Path { p in
            p.move(to: CGPoint(x: 38, y: 36)); p.addLine(to: CGPoint(x: 38, y: Self.ground - 8))
            p.addQuadCurve(to: CGPoint(x: 62, y: Self.ground - 8), control: CGPoint(x: 50, y: Self.ground - 4))
            p.addLine(to: CGPoint(x: 62, y: 36))
            p.addQuadCurve(to: CGPoint(x: 38, y: 36), control: CGPoint(x: 50, y: 39))
            p.closeSubpath()
        }
        fillAndInk(body, color: "#F1E6CF")
        fillAndInk(Path(ellipseIn: CGRect(x: 38, y: 33, width: 24, height: 6)), color: "#F8F0DE", pen: fine)
        var wick = Path(); wick.move(to: CGPoint(x: 50, y: 36)); wick.addLine(to: CGPoint(x: 50.5, y: 30))
        line(wick, color: Color(hex: "#3A2E26"), pen: Pen(width: 0.9 * scale, wobble: 0.05 * scale, taper: 0.5 * scale))
        let outer = Path { p in
            p.move(to: CGPoint(x: 50.5, y: 11))
            p.addCurve(to: CGPoint(x: 50.5, y: 30), control1: CGPoint(x: 57, y: 20), control2: CGPoint(x: 56, y: 30))
            p.addCurve(to: CGPoint(x: 50.5, y: 11), control1: CGPoint(x: 45, y: 30), control2: CGPoint(x: 44, y: 20))
            p.closeSubpath()
        }
        fillAndInk(outer, color: "#F2A541", pen: fine)
        tint(Path(ellipseIn: CGRect(x: 48.2, y: 20, width: 4.6, height: 8)), Color(hex: "#FBE7A1"))
    }

    /// A small bud vase holding one stem of blossom.
    private mutating func vase() {
        shadow(50, width: 40)
        var stem = Path(); stem.move(to: CGPoint(x: 50, y: 52))
        stem.addQuadCurve(to: CGPoint(x: 57, y: 18), control: CGPoint(x: 49, y: 32))
        line(stem, color: stalk("#5E8A45"), pen: Pen(width: 1.1 * scale, wobble: 0.15 * scale, taper: 2 * scale))
        leaf(at: CGPoint(x: 51, y: 36), angle: -2.5, length: 12, color: "#6E9A4E")
        fillAndInk(Path(ellipseIn: CGRect(x: 41, y: 25, width: 5.5, height: 7)), color: "#EFA7B7", pen: fine)
        blossom(at: CGPoint(x: 57, y: 17), radius: 9, angle: 0.1)
        let body = Path { p in
            p.move(to: CGPoint(x: 45, y: 48))
            p.addLine(to: CGPoint(x: 45.5, y: 55))
            p.addCurve(to: CGPoint(x: 40, y: Self.ground), control1: CGPoint(x: 33, y: 62), control2: CGPoint(x: 30, y: Self.ground - 4))
            p.addLine(to: CGPoint(x: 60, y: Self.ground))
            p.addCurve(to: CGPoint(x: 54.5, y: 55), control1: CGPoint(x: 70, y: Self.ground - 4), control2: CGPoint(x: 67, y: 62))
            p.addLine(to: CGPoint(x: 55, y: 48))
            p.closeSubpath()
        }
        fillAndInk(body, color: "#5873A6")
        fillAndInk(Path(ellipseIn: CGRect(x: 43.5, y: 46, width: 13, height: 4)), color: "#4A6496", pen: fine)
        if detail >= 1 { shade(body, toward: CGRect(x: 50, y: 56, width: 30, height: 40), color: Color(hex: "#2E436E").opacity(0.35)) }
        var gloss = Path(); gloss.move(to: CGPoint(x: 40, y: 66)); gloss.addQuadCurve(to: CGPoint(x: 41, y: 80), control: CGPoint(x: 38, y: 73))
        line(gloss, color: shine, pen: Pen(width: 1.1 * scale, wobble: 0.1 * scale, taper: 2 * scale))
    }
}
