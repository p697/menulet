import Catalog
import CoreGraphics
import Foundation

/// A drink built with a ruler and a pair of compasses: every glass is circles, straight lines and flat colour, light on its left
/// half and dark on its right. Measured in shares of a highball's height; the glass stands on y = 0 with its axis on x = 0.
public struct ShapeCup: Sendable {
    public let glass: Glassware, ice: Ice, garnish: [Garnish]
    /// From the bottom of the glass up.
    let layers: [RGB], foam: RGB?, bubbles: Bool, fill: Double

    /// `garnish` is what really hangs on the glass. A drink that is almost clear keeps a hint of colour, or it would not be there.
    public init(glass: Glassware, ice: Ice, garnish: [Garnish], colors: [RGB], foam: Bool = false, bubbles: Bool = false, opacity: Double = 0.8, fill: Double = 0.8) {
        (self.glass, self.ice, self.garnish, self.bubbles, self.fill) = (glass, ice, garnish, bubbles, fill)
        let loud = colors.map { Self.loud($0, solid: opacity > 0.94) }, low = loud.first ?? RGB(hex: "#E8B04A"), high = loud.last ?? low
        if opacity < 0.45, !colors.isEmpty, colors.allSatisfy({ hypot($0.lab.y, $0.lab.z) < 0.045 && $0.lab.x > 0.8 }) {
            layers = [RGB(hex: "#A9DBE4"), RGB(hex: "#C9EAEC"), RGB(hex: "#E4F5F1")]
        } else {
            switch loud.count {
            case 0, 1: layers = [Self.deep(low), low, Self.pale(low)]
            case 2: layers = [low, low.mix(high, 0.62), Self.pale(high)]
            default: layers = loud
            }
        }
        // Coffee has a crust of its own colour, everything else a white one.
        self.foam = !foam ? nil : high.lab.x < 0.42 ? RGB(hex: "#E9B776") : high.mix(Self.milk, 0.8)
    }

    // MARK: Colour

    static let ink = RGB(hex: "#15161B"), cream = RGB(hex: "#F6EBD6"), milk = RGB(hex: "#FFF6E2")
    static let red = RGB(hex: "#E23A24"), green = RGB(hex: "#2F9E5B"), yellow = RGB(hex: "#F7C22E")

    /// What is drawn on `ground` so that it shows.
    public static func line(on ground: RGB) -> RGB { ground.lab.x < 0.66 ? cream : ink }

    /// OKLab with its own weight for blue, 0.0515. `RGB.lab` has 0.0815 there on purpose, which turns pale greens to gold after a few steps.
    private static func lab(_ color: RGB) -> SIMD3<Double> {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = linear(color.r), g = linear(color.g), b = linear(color.b)
        let l = cbrt(0.4122 * r + 0.5363 * g + 0.0515 * b), m = cbrt(0.2119 * r + 0.6807 * g + 0.1074 * b), s = cbrt(0.0883 * r + 0.2817 * g + 0.63 * b)
        return [0.2105 * l + 0.7936 * m - 0.0041 * s, 1.978 * l - 2.4286 * m + 0.4506 * s, 0.0259 * l + 0.7828 * m - 0.8087 * s]
    }

    private static func loud(_ color: RGB, solid: Bool) -> RGB {
        let c = lab(color), chroma = hypot(c.y, c.z)
        // Pale ones become the pale of a printed poster unless they are cream through and through, and browns let the light in.
        let wanted = c.x > 0.84 ? (solid ? max(0.085, chroma * 2) : max(0.13, chroma * 1.85)) : min(0.215, max(chroma, min(chroma * 1.55, 0.18)))
        // A pale drink with lime in it is greener than it is yellow, or every sour would look the same.
        let hue = atan2(c.z, c.y), lime = c.x > 0.84 && (1.69..<2.4).contains(hue) ? max(hue, min(2.14, 1.69 + (hue - 1.69) * 1.75)) : hue
        return paint(c.x < 0.62 && c.x > 0.36 ? c.x + 0.05 : min(c.x, 0.92), wanted, lime)
    }
    private static func paint(_ light: Double, _ chroma: Double, _ hue: Double) -> RGB { RGB(lab: [light, cos(hue) * chroma, sin(hue) * chroma]) }
    /// Darker without going dull: yellow leans to gold on the way down, or it would turn to mustard, and lime to leaves.
    private static func deepen(_ color: RGB, _ by: Double, _ louder: Double) -> RGB {
        let c = lab(color), hue = atan2(c.z, c.y), yellow = max(0, 1 - abs(hue - 1.6) / 0.5) * min(1, hypot(c.y, c.z) / 0.13)
        let lime = (1.72..<2.4).contains(hue) ? min(1, (hue - 1.72) / 0.12) : 0
        return paint(max(0.1, c.x - by * (1 - yellow * 0.3)), hypot(c.y, c.z) * (louder + max(yellow, lime) * 0.1), hue - yellow * 0.16 * (1 - lime) + lime * 0.1)
    }
    private static func deep(_ color: RGB) -> RGB { deepen(color, 0.09, color.lab.x > 0.8 ? 1.22 : 1.04) }
    private static func pale(_ color: RGB) -> RGB { let c = lab(color); return RGB(lab: [min(0.955, c.x + 0.05), c.y * 0.92, c.z * 0.92]) }
    /// The half of the glass that is turned away from the light.
    private static func shade(_ color: RGB) -> RGB { deepen(color, color.lab.x * 0.13, 1.08) }

    /// The colours of the drink, for choosing what it stands before.
    public var voices: [RGB] { layers }

    // MARK: The glasses

    /// `body` is the inside of the glass; `floor` its lowest point, and `base` the thickness of solid glass under it.
    private struct Vessel {
        var body: CGPath, half: Double, tall: Double, floor: Double
        var base = 0.0, stem = false, foot = 0.0, wall: RGB?, ring: (x: Double, y: Double, r: Double)?
        /// Half the mouth, where that is narrower than the glass.
        var mouth: Double?
        var rim: Double { mouth ?? half }
    }

    /// Half the width at the widest, and the height, without what hangs on the rim.
    public var half: Double { let v = vessel; return max(v.half, v.foot) }
    public var tall: Double { vessel.tall }
    /// How far a handle or a garnish reaches beyond that: to the left, over the rim, to the right.
    public var beyond: (left: Double, top: Double, right: Double) {
        let v = vessel, handle = v.ring.map { $0.x + $0.r + 0.03 - v.half } ?? 0, rim = v.rim
        var side = (left: 0.0, top: ice == .hot ? 0.2 : ice == .crushed && v.wall != nil ? 0.08 : 0.0, right: handle)
        for (i, piece) in hung.enumerated() {
            let reach = piece.reach, over = max(0, rim + reach.side - v.half)
            if i == 0 { side.right = max(side.right, over) } else { side.left = max(side.left, over) }
            side.top = max(side.top, reach.top)
        }
        return side
    }

    private var vessel: Vessel {
        let path = CGMutablePath()
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
        /// Straight sides, wider at the rim.
        func tumbler(_ top: Double, _ foot: Double, _ tall: Double) {
            path.addLines(between: [at(-top, -tall), at(top, -tall), at(foot, 0), at(-foot, 0)])
            path.closeSubpath()
        }
        /// A ball with its top cut off.
        func ball(_ r: Double, _ mouth: Double, _ tall: Double) -> Double {
            let y = -tall + (r * r - mouth * mouth).squareRoot(), a = asin(mouth / r)
            path.addArc(center: at(0, y), radius: r, startAngle: -.pi / 2 + a, endAngle: -.pi / 2 - a, clockwise: false)
            path.closeSubpath()
            return y + r
        }
        /// Straight down from the rim, then round.
        func bell(_ half: Double, _ straight: Double, _ round: Double, _ tall: Double) -> Double {
            path.move(to: at(-half, -tall))
            path.addLine(to: at(half, -tall))
            path.addLine(to: at(half, -tall + straight))
            path.addArc(center: .zero, radius: half, startAngle: 0, endAngle: .pi, clockwise: false,
                        transform: CGAffineTransform(translationX: 0, y: -tall + straight).scaledBy(x: 1, y: round / half))
            path.closeSubpath()
            return -tall + straight + round
        }
        switch glass {
        case .coupe:
            let floor = bell(0.33, 0.02, 0.33, 0.92)
            return Vessel(body: path, half: 0.33, tall: 0.92, floor: floor, stem: true, foot: 0.2)
        case .martini:
            path.addLines(between: [at(-0.36, -1), at(0.36, -1), at(0, -0.55)])
            path.closeSubpath()
            return Vessel(body: path, half: 0.36, tall: 1, floor: -0.55, stem: true, foot: 0.2)
        case .nickAndNora:
            let floor = bell(0.225, 0.16, 0.225, 0.92)
            return Vessel(body: path, half: 0.225, tall: 0.92, floor: floor, stem: true, foot: 0.18)
        case .margarita:
            let top = -0.92, r = 0.185, inner = 0.165
            path.move(to: at(-0.365, top))
            path.addLine(to: at(0.365, top))
            path.addArc(center: at(0.365 - r, top), radius: r, startAngle: 0, endAngle: .pi / 2, clockwise: false)
            path.addLine(to: at(inner, top + r))
            path.addArc(center: at(0, top + r), radius: inner, startAngle: 0, endAngle: .pi, clockwise: false)
            path.addLine(to: at(-0.365 + r, top + r))
            path.addArc(center: at(-0.365 + r, top), radius: r, startAngle: .pi / 2, endAngle: .pi, clockwise: false)
            path.closeSubpath()
            return Vessel(body: path, half: 0.365, tall: 0.92, floor: top + r + inner, stem: true, foot: 0.2)
        case .wine:
            let floor = ball(0.285, 0.215, 1.04)
            return Vessel(body: path, half: 0.285, tall: 1.04, floor: floor, stem: true, foot: 0.2, mouth: 0.215)
        case .snifter:
            let floor = ball(0.315, 0.2, 0.86)
            return Vessel(body: path, half: 0.315, tall: 0.86, floor: floor, stem: true, foot: 0.21, mouth: 0.2)
        case .flute:
            let floor = bell(0.125, 0.4, 0.24, 1.1)
            return Vessel(body: path, half: 0.125, tall: 1.1, floor: floor, stem: true, foot: 0.17)
        case .hurricane:
            path.move(to: at(-0.21, -1.06))
            path.addLine(to: at(0.21, -1.06))
            path.addCurve(to: at(0.145, -0.72), control1: at(0.205, -0.92), control2: at(0.145, -0.86))
            path.addCurve(to: at(0.2, -0.38), control1: at(0.145, -0.58), control2: at(0.2, -0.52))
            path.addArc(center: at(0, -0.38), radius: 0.2, startAngle: 0, endAngle: .pi, clockwise: false)
            path.addCurve(to: at(-0.145, -0.72), control1: at(-0.2, -0.52), control2: at(-0.145, -0.58))
            path.addCurve(to: at(-0.21, -1.06), control1: at(-0.145, -0.86), control2: at(-0.205, -0.92))
            path.closeSubpath()
            return Vessel(body: path, half: 0.21, tall: 1.06, floor: -0.18, stem: true, foot: 0.18)
        case .rocks:
            tumbler(0.3, 0.265, 0.68)
            return Vessel(body: path, half: 0.3, tall: 0.68, floor: 0, base: 0.07)
        case .highball:
            tumbler(0.205, 0.18, 1)
            return Vessel(body: path, half: 0.205, tall: 1, floor: 0, base: 0.065)
        case .collins:
            tumbler(0.17, 0.17, 1.05)
            return Vessel(body: path, half: 0.17, tall: 1.05, floor: 0, base: 0.065)
        case .shot:
            tumbler(0.165, 0.12, 0.5)
            return Vessel(body: path, half: 0.165, tall: 0.5, floor: 0, base: 0.1)
        case .copperMug:
            tumbler(0.27, 0.27, 0.66)
            return Vessel(body: path, half: 0.27, tall: 0.66, floor: 0, base: 0.05, wall: RGB(hex: "#D9753B"), ring: (0.27, -0.35, 0.16))
        case .julep:
            tumbler(0.25, 0.185, 0.78)
            return Vessel(body: path, half: 0.25, tall: 0.78, floor: 0, base: 0.05, wall: RGB(hex: "#B9C6CC"))
        case .teacup:
            let floor = bell(0.32, 0.03, 0.32, 0.45)
            return Vessel(body: path, half: 0.32, tall: 0.45, floor: floor, foot: 0.16, wall: Self.milk, ring: (0.31, -0.33, 0.1))
        case .irishCoffee:
            path.addLines(between: [at(-0.19, -0.92), at(0.19, -0.92), at(0.15, -0.38)])
            path.addArc(center: at(0, -0.38), radius: 0.15, startAngle: 0, endAngle: .pi, clockwise: false)
            path.closeSubpath()
            return Vessel(body: path, half: 0.19, tall: 0.92, floor: -0.23, stem: true, foot: 0.19, ring: (0.175, -0.66, 0.13))
        case .tiki:
            path.move(to: at(-0.2, -0.88))
            path.addLine(to: at(0.2, -0.88))
            path.addQuadCurve(to: at(0.17, 0), control: at(0.29, -0.4))
            path.addLine(to: at(-0.17, 0))
            path.addQuadCurve(to: at(-0.2, -0.88), control: at(-0.29, -0.4))
            path.closeSubpath()
            return Vessel(body: path, half: 0.237, tall: 0.88, floor: 0, mouth: 0.2)
        }
    }

    // MARK: Drawing

    /// Draws it on a flat `ground` with `size` page units to one highball.
    public func draw(on page: CGContext, x: Double, foot: Double, size: Double, ground: RGB) {
        let v = vessel, line = Self.line(on: ground), pen = 0.0135, top = -v.tall
        page.saveGState()
        defer { page.restoreGState() }
        page.translateBy(x: x, y: foot)
        page.scaleBy(x: size, y: size)
        page.setLineJoin(.miter)
        page.setLineCap(.butt)

        if let ring = v.ring {
            let loop = CGRect(x: ring.x - ring.r, y: ring.y - ring.r, width: ring.r * 2, height: ring.r * 2)
            page.setLineWidth(0.055 + pen * 2); page.ink(line); page.strokeEllipse(in: loop)
            page.setLineWidth(0.055); page.ink(v.wall.map(Self.shade) ?? Self.clear(ground)); page.strokeEllipse(in: loop)
        }
        if v.stem {
            page.ink(line)
            page.fill(CGRect(x: -0.0105, y: v.floor - 0.01, width: 0.021, height: -v.floor))
            let dome = CGMutablePath()
            dome.addArc(center: .zero, radius: v.foot, startAngle: .pi, endAngle: 0, clockwise: false, transform: CGAffineTransform(scaleX: 1, y: 0.26))
            page.addPath(dome)
            page.fillPath()
        } else if v.foot > 0 {
            page.ink(line)
            page.fill(CGRect(x: -v.foot, y: v.floor - 0.02, width: v.foot * 2, height: -v.floor + 0.02))
            page.fill(CGRect(x: -v.half - 0.06, y: -0.03, width: v.half * 2 + 0.12, height: 0.03))
        }
        if ice == .crushed, v.wall != nil { mound(page, v, line, pen) }

        // Everything inside the glass twice: in the light, and again on the far side of the axis in the shade.
        for dark in [false, true] {
            page.saveGState()
            if dark { page.clip(to: CGRect(x: 0, y: top - 1, width: 2, height: v.tall + 2)) }
            page.addPath(v.body)
            page.clip()
            inside(page, v, ground) { dark ? Self.shade($0) : $0 }
            page.restoreGState()
        }
        page.setLineWidth(pen)
        page.ink(line)
        page.addPath(v.body)
        page.strokePath()
        for (i, piece) in hung.enumerated() { hang(piece, page, side: i == 0 ? 1 : -1, v, line, pen) }
        if ice == .hot { steam(page, v, line) }
    }

    /// Empty glass, on whatever is behind it.
    private static func clear(_ ground: RGB) -> RGB { ground.mix(RGB(hex: "#F4F8F4"), ground.lab.x < 0.5 ? 0.8 : 0.62) }

    private func inside(_ page: CGContext, _ v: Vessel, _ ground: RGB, _ tone: (RGB) -> RGB) {
        let top = -v.tall, all = CGRect(x: -1, y: top - 0.1, width: 2, height: v.tall + 0.2)
        func band(_ from: Double, _ to: Double, _ color: RGB) { page.ink(tone(color)); page.fill(CGRect(x: -1, y: from, width: 2, height: to - from + 0.002)) }
        page.ink(tone(v.wall ?? Self.clear(ground)))
        page.fill(all)
        if glass == .tiki { return idol(page, v, tone) }

        // The drink stands inside a wall of metal or china; clear glass has none.
        if v.wall != nil {
            let k = 1 - 0.045 / v.half
            var inner = CGAffineTransform(translationX: 0, y: glass == .teacup ? top * (1 - k) : -0.045).scaledBy(x: k, y: 1)
            v.body.copy(using: &inner).map { page.addPath($0) }
            page.clip()
            page.ink(tone(Self.clear(ground)))
            page.fill(all)
        }
        let bottom = v.floor - v.base, depth = bottom - top, surface = top + max(0.055, min(0.3, (1 - fill) * 0.62) * depth)
        let n = layers.count, shares = n == 3 ? [0.32, 0.36, 0.32] : [Double](repeating: 1 / Double(n), count: n)
        var y = bottom
        for (layer, share) in zip(layers, shares) {
            let next = y - (bottom - surface) * share
            band(next, y, layer)
            y = next
        }
        let head = foam == nil ? 0 : min(0.07, depth * 0.2)
        if let foam { band(surface, surface + head, foam) }
        if v.base > 0, v.wall == nil { band(bottom, 0.1, Self.clear(ground)) }
        frozen(page, v, from: surface + head, to: bottom)
        if bubbles { fizz(page, v, from: surface + head, to: bottom) }
        floating(page, surface)
    }

    /// Ice is a sheet of white film over the drink.
    private func frozen(_ page: CGContext, _ v: Vessel, from: Double, to: Double) {
        func square(_ x: Double, _ y: Double, _ side: Double, _ degrees: Double, _ alpha: Double) {
            let a = degrees * .pi / 180, r = side / 2.0.squareRoot()
            page.ink(Self.milk, alpha)
            page.addLines(between: (0..<4).map { CGPoint(x: x + cos(a + .pi / 4 + Double($0) * .pi / 2) * r, y: y + sin(a + .pi / 4 + Double($0) * .pi / 2) * r) })
            page.fillPath()
        }
        let half = glass == .hurricane ? 0.16 : v.half, deep = to - from
        switch ice {
        case .none, .hot: return
        case .bigCube:
            let side = min(half * 1.02, deep * 0.72)
            square(-half * 0.1, from + side * 0.56, side, 12, 0.42)
        case .sphere:
            let r = min(half * 0.6, deep * 0.4)
            page.ink(Self.milk, 0.42)
            page.fillEllipse(in: CGRect(x: -r, y: from + r * 0.1, width: r * 2, height: r * 2))
        case .cubes:
            let side = min(half * 0.86, 0.21)
            if deep > side * 3 {
                for (i, spot) in [(-0.34, 0.45, 14.0), (0.36, 1.12, -20), (-0.26, 1.95, 32)].enumerated() { square(spot.0 * half, from + spot.1 * side, side, spot.2, 0.46 - Double(i) * 0.07) }
            } else {
                for spot in [(-0.42, 0.5, 14.0), (0.4, 0.78, -22)] { square(spot.0 * half, from + spot.1 * side, side, spot.2, 0.44) }
            }
        case .crushed:
            let step = 0.082
            for row in 0..<max(1, min(7, Int(deep * 0.62 / (step / 2)))) {
                for column in -5...5 where (row * 2 + column + 20) % 5 != 0 {
                    square((Double(column) + (row % 2 == 0 ? 0 : 0.5)) * step, from + Double(row) * step / 2, step * 0.66, 45, 0.56 - Double(row) * 0.055)
                }
            }
        }
    }

    private func fizz(_ page: CGContext, _ v: Vessel, from: Double, to: Double) {
        let half = min(v.half, 0.2), deep = to - from
        page.ink(Self.milk, 0.8)
        for (x, y, r) in [(0.42, 0.86, 0.011), (-0.4, 0.78, 0.014), (0.2, 0.66, 0.016), (0.55, 0.46, 0.012), (-0.12, 0.9, 0.01), (-0.55, 0.5, 0.01)] {
            page.fillEllipse(in: CGRect(x: x * half - r, y: from + y * deep - r, width: r * 2, height: r * 2))
        }
    }

    /// What lies on the drink itself.
    private func floating(_ page: CGContext, _ y: Double) {
        if garnish.contains(.coffeeBeans) {
            for (x, turn) in [(-0.105, 0.35), (0, -0.3), (0.105, 0.3)] {
                page.saveGState()
                page.translateBy(x: x, y: y + 0.006)
                page.rotate(by: turn)
                page.ink(RGB(hex: "#3A1D12"))
                page.fillEllipse(in: CGRect(x: -0.041, y: -0.026, width: 0.082, height: 0.052))
                page.ink(RGB(hex: "#D9A566"))
                page.fill(CGRect(x: -0.041, y: -0.004, width: 0.082, height: 0.008))
                page.restoreGState()
            }
        }
        if garnish.contains(.nutmeg) {
            page.ink(RGB(hex: "#7A4420"))
            for x in [-0.12, -0.05, 0.03, 0.11] { page.fillEllipse(in: CGRect(x: x - 0.012, y: y + 0.012 + abs(x) * 0.1, width: 0.024, height: 0.024)) }
        }
    }

    /// The mug is a face, painted in the colours of the drink.
    private func idol(_ page: CGContext, _ v: Vessel, _ tone: (RGB) -> RGB) {
        func block(_ color: RGB, _ x: Double, _ y: Double, _ w: Double, _ h: Double) { page.ink(tone(color)); page.fill(CGRect(x: x, y: y, width: w, height: h)) }
        for (i, color) in layers.enumerated() { block(color, -1, -v.tall * Double(i + 1) / Double(layers.count), 2, v.tall / Double(layers.count) + 0.002) }
        block(Self.ink, -1, -0.71, 2, 0.045)
        for side in [-1.0, 1] {
            page.ink(tone(Self.milk)); page.fillEllipse(in: CGRect(x: side * 0.1 - 0.068, y: -0.6, width: 0.136, height: 0.136))
            page.ink(tone(Self.ink)); page.fillEllipse(in: CGRect(x: side * 0.1 - 0.03, y: -0.562, width: 0.06, height: 0.06))
        }
        page.ink(tone(Self.ink))
        page.addLines(between: [CGPoint(x: 0, y: -0.5), CGPoint(x: 0.05, y: -0.36), CGPoint(x: -0.05, y: -0.36)])
        page.fillPath()
        block(Self.ink, -0.135, -0.29, 0.27, 0.13)
        for i in 0..<4 { block(Self.milk, -0.119 + Double(i) * 0.061, -0.274, 0.054, 0.098) }
    }

    private func mound(_ page: CGContext, _ v: Vessel, _ line: RGB, _ pen: Double) {
        for (x, r) in [(-0.5, 0.42), (0.5, 0.42), (0.0, 0.5)] {
            let box = CGRect(x: (x - r) * v.half, y: -v.tall - r * v.half * 0.62, width: r * 2 * v.half, height: r * 2 * v.half)
            page.ink(RGB(hex: "#E4F1F1")); page.fillEllipse(in: box)
            page.setLineWidth(pen); page.ink(line); page.strokeEllipse(in: box)
        }
    }

    private func steam(_ page: CGContext, _ v: Vessel, _ line: RGB) {
        page.setLineWidth(0.02)
        page.ink(line)
        for x in hung.isEmpty ? [-0.1, 0, 0.1] : hung.count == 1 ? [-0.2, -0.11, -0.02].map({ $0 + max(0, 0.25 - v.half) * 0.7 }) : [-0.05, 0.05].map({ $0 - 0.03 }) {
            let r = 0.028
            page.move(to: CGPoint(x: x, y: -v.tall - 0.05))
            for k in 0..<2 { page.addArc(center: CGPoint(x: x, y: -v.tall - 0.05 - r - Double(k) * r * 2), radius: r, startAngle: .pi / 2, endAngle: -.pi / 2, clockwise: k == 0) }
            page.strokePath()
        }
    }

    // MARK: What hangs on the rim

    private enum Piece {
        /// A whole slice, half of one, a quarter: rind and flesh.
        case wheel(RGB, RGB), half(RGB, RGB), wedge(RGB, RGB)
        case peel(RGB), balls([RGB]), leaves(RGB), crust, pineapple, umbrella, stick(RGB), flower(RGB, RGB), berry

        /// How far it stands out sideways from the edge of the rim, and over it.
        var reach: (side: Double, top: Double) {
            switch self {
            case .wheel: (0.07, 0.15)
            case .half: (0.05, 0.135)
            case .wedge: (0.05, 0.15)
            case .peel: (0.085, 0.17)
            case .balls: (0.08, 0.17)
            case .leaves: (0.05, 0.25)
            case .crust: (0.02, 0.02)
            case .pineapple: (0.07, 0.3)
            case .umbrella: (0.12, 0.24)
            case .stick: (0.1, 0.24)
            case .flower: (0.06, 0.13)
            case .berry: (0.06, 0.12)
            }
        }
    }

    /// Two at most, one on each side; what floats or is not a shape of its own is drawn elsewhere.
    private var hung: [Piece] {
        let lemon = Self.yellow, lime = RGB(hex: "#57A639"), orange = RGB(hex: "#F2871D"), pulp = RGB(hex: "#FFE07A"), limes = RGB(hex: "#CFE38A"), oranges = RGB(hex: "#FFB84D")
        return Array(garnish.compactMap { kind -> Piece? in
            switch kind {
            case .lemonWheel: .wheel(lemon, pulp)
            case .limeWheel: .wheel(lime, limes)
            case .orangeWheel: .wheel(orange, oranges)
            case .cucumber: .wheel(RGB(hex: "#2F7D46"), RGB(hex: "#D3EBB4"))
            case .orangeSlice: .half(orange, oranges)
            case .grapefruitSlice: .half(RGB(hex: "#F2A03D"), RGB(hex: "#F47C6C"))
            case .appleSlice: .half(Self.red, Self.milk)
            case .passionFruit: .half(RGB(hex: "#6B2A55"), Self.yellow)
            case .lemonWedge: .wedge(lemon, pulp)
            case .limeWedge: .wedge(lime, limes)
            case .lemonTwist: .peel(lemon)
            case .limeTwist: .peel(lime)
            case .orangeTwist: .peel(orange)
            case .grapefruitTwist: .peel(RGB(hex: "#F47C6C"))
            case .chili: .peel(Self.red)
            case .cherry: .balls([Self.red])
            case .olive: .balls([RGB(hex: "#9DAF3C"), RGB(hex: "#9DAF3C")])
            case .onion: .balls([Self.milk, Self.milk])
            case .lychee: .balls([RGB(hex: "#F7C9CC")])
            case .berries: .balls([RGB(hex: "#7B2A63"), RGB(hex: "#C4305A")])
            case .grapes: .balls([RGB(hex: "#7B4A8C"), RGB(hex: "#7B4A8C")])
            case .candiedGinger: .balls([RGB(hex: "#E3A63C")])
            case .strawberry: .berry
            case .mint, .basil, .coriander, .rosemary: .leaves(Self.green)
            case .celery: .stick(RGB(hex: "#8CBF4B"))
            case .cinnamon: .stick(RGB(hex: "#9A5227"))
            case .pineapple: .pineapple
            case .umbrella: .umbrella
            case .flower: .flower(RGB(hex: "#F08FB0"), Self.yellow)
            case .jasmine: .flower(Self.milk, Self.yellow)
            case .saltRim, .sugarRim: .crust
            case .coffeeBeans, .nutmeg: nil
            }
        }.prefix(2))
    }

    private func hang(_ piece: Piece, _ page: CGContext, side: Double, _ v: Vessel, _ line: RGB, _ pen: Double) {
        let rim = v.rim
        page.saveGState()
        defer { page.restoreGState() }
        // From here on the rim's end is the origin, and right is out.
        page.scaleBy(x: side, y: 1)
        page.translateBy(x: rim, y: -v.tall)
        page.setLineWidth(pen)
        func fill(_ path: CGPath, _ color: RGB) { page.ink(color); page.addPath(path); page.fillPath() }
        func edge(_ path: CGPath) { page.ink(line); page.setLineWidth(pen); page.addPath(path); page.strokePath() }
        func disc(_ x: Double, _ y: Double, _ r: Double) -> CGPath { CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2), transform: nil) }
        /// A piece of a round slice: `from` and `sweep` in degrees, `cuts` lines between its segments.
        func slice(_ x: Double, _ y: Double, _ r: Double, from: Double, sweep: Double, cuts: Int, _ rind: RGB, _ flesh: RGB) {
            func sector(_ r: Double) -> CGPath {
                if sweep >= 360 { return disc(x, y, r) }
                let path = CGMutablePath()
                path.move(to: CGPoint(x: x, y: y))
                path.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: from * .pi / 180, endAngle: (from + sweep) * .pi / 180, clockwise: false)
                path.closeSubpath()
                return path
            }
            fill(sector(r), rind)
            fill(sector(r * 0.8), Self.milk)
            fill(sector(r * 0.7), flesh)
            page.ink(Self.milk)
            page.setLineWidth(r * 0.075)
            for k in 0..<cuts {
                let a = (from + sweep * (sweep >= 360 ? Double(k) : Double(k) + 1) / Double(sweep >= 360 ? cuts : cuts + 1)) * .pi / 180
                page.move(to: CGPoint(x: x, y: y)); page.addLine(to: CGPoint(x: x + cos(a) * r * 0.76, y: y + sin(a) * r * 0.76)); page.strokePath()
            }
            edge(sector(r))
        }
        func rod(_ from: CGPoint, _ to: CGPoint, _ width: Double, _ color: RGB) {
            page.setLineWidth(width); page.ink(color); page.move(to: from); page.addLine(to: to); page.strokePath()
        }
        /// Two arcs that meet in a point at either end.
        func leaf(_ x: Double, _ y: Double, _ long: Double, _ degrees: Double, _ color: RGB) {
            let a = degrees * .pi / 180, tip = CGPoint(x: x + cos(a) * long, y: y + sin(a) * long), mid = CGPoint(x: x + cos(a) * long / 2, y: y + sin(a) * long / 2)
            let bow = long * 0.52, n = CGPoint(x: -sin(a) * bow, y: cos(a) * bow), whole = CGMutablePath(), part = CGMutablePath()
            whole.move(to: CGPoint(x: x, y: y))
            whole.addQuadCurve(to: tip, control: CGPoint(x: mid.x + n.x, y: mid.y + n.y))
            part.addPath(whole); part.closeSubpath()
            whole.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: mid.x - n.x, y: mid.y - n.y))
            whole.closeSubpath()
            fill(whole, color); fill(part, Self.shade(color)); edge(whole)
        }
        switch piece {
        case .wheel(let rind, let flesh): slice(-0.055, -0.02, 0.122, from: 22, sweep: 360, cuts: 8, rind, flesh)
        case .half(let rind, let flesh): slice(-0.085, -pen / 2, 0.13, from: 180, sweep: 180, cuts: 3, rind, flesh)
        case .wedge(let rind, let flesh): slice(-0.1, -pen / 2, 0.145, from: 270, sweep: 90, cuts: 1, rind, flesh)
        case .peel(let color):
            // A spiral drawn with a pair of compasses, its tail in the drink.
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -0.125, y: 0.1))
            path.addLine(to: CGPoint(x: -0.125, y: -0.045))
            path.addArc(center: CGPoint(x: -0.035, y: -0.045), radius: 0.09, startAngle: .pi, endAngle: 0, clockwise: false)
            path.addArc(center: CGPoint(x: -0.0025, y: -0.045), radius: 0.0575, startAngle: 0, endAngle: .pi, clockwise: false)
            path.addArc(center: CGPoint(x: -0.035, y: -0.045), radius: 0.025, startAngle: .pi, endAngle: -0.5, clockwise: false)
            for (width, color) in [(0.03 + pen * 2, line), (0.03, color)] { page.setLineWidth(width); page.ink(color); page.addPath(path); page.strokePath() }
        case .balls(let colors):
            let tip = CGPoint(x: 0.045, y: -0.125), from = CGPoint(x: -min(rim * 1.12, 0.3), y: 0.17), r = 0.056
            rod(from, tip, 0.02, line)
            let dx = tip.x - from.x, dy = tip.y - from.y, d = hypot(dx, dy)
            for (i, color) in colors.enumerated().reversed() {
                let ball = disc(tip.x - dx / d * Double(i) * r * 2, tip.y - dy / d * Double(i) * r * 2, r)
                fill(ball, color); edge(ball)
            }
        case .leaves(let color):
            leaf(-0.09, 0.03, 0.17, -160, color); leaf(-0.09, 0.03, 0.2, -38, color); leaf(-0.09, 0.03, 0.26, -98, color)
        case .crust:
            // Grains along the whole rim.
            let wide = rim * 2 + 0.03, n = 17, step = wide / Double(n)
            page.ink(line); page.fill(CGRect(x: -rim - wide / 2 - pen * 0.6, y: -0.017 - pen * 0.6, width: wide + pen * 1.2, height: 0.034 + pen * 1.2))
            page.ink(Self.ink); page.fill(CGRect(x: -rim - wide / 2, y: -0.017, width: wide, height: 0.034))
            page.ink(Self.milk)
            for i in 0..<n { page.fill(CGRect(x: -rim - wide / 2 + (Double(i) + 0.08) * step, y: -0.017, width: step * 0.84, height: 0.034)) }
        case .pineapple:
            let base = CGPoint(x: -0.03, y: -0.12)
            for (a, long) in [(-128.0, 0.15), (-52, 0.15), (-90, 0.18)] { leaf(base.x, base.y, long, a, Self.green) }
            let body = CGMutablePath()
            body.addLines(between: [CGPoint(x: base.x - 0.095, y: base.y), CGPoint(x: base.x + 0.095, y: base.y), CGPoint(x: base.x, y: 0.08)])
            body.closeSubpath()
            fill(body, Self.yellow)
            page.saveGState(); page.addPath(body); page.clip()
            for i in -3...3 {
                let x = base.x + Double(i) * 0.055
                rod(CGPoint(x: x - 0.1, y: base.y), CGPoint(x: x + 0.1, y: base.y + 0.2), 0.008, RGB(hex: "#C9801A")); rod(CGPoint(x: x + 0.1, y: base.y), CGPoint(x: x - 0.1, y: base.y + 0.2), 0.008, RGB(hex: "#C9801A"))
            }
            page.restoreGState()
            edge(body)
        case .umbrella:
            rod(CGPoint(x: -0.14, y: 0.16), CGPoint(x: 0.02, y: -0.13), 0.016, line)
            page.translateBy(x: 0.02, y: -0.13); page.rotate(by: 0.5)
            for i in 0..<4 {
                let path = CGMutablePath(), a = -Double.pi + Double(i) * .pi / 4
                path.move(to: .zero); path.addArc(center: .zero, radius: 0.14, startAngle: a, endAngle: a + .pi / 4, clockwise: false); path.closeSubpath()
                fill(path, i % 2 == 0 ? Self.red : Self.milk)
            }
            let dome = CGMutablePath(); dome.addArc(center: .zero, radius: 0.14, startAngle: -.pi, endAngle: 0, clockwise: false); dome.closeSubpath(); edge(dome)
        case .stick(let color):
            let from = CGPoint(x: -0.12, y: 0.12), to = CGPoint(x: 0.06, y: -0.22)
            rod(from, to, 0.045 + pen * 2, line)
            rod(CGPoint(x: from.x, y: from.y), CGPoint(x: to.x - 0.006, y: to.y + 0.012), 0.045, color)
        case .flower(let petal, let heart):
            for i in 0..<5 { let a = Double(i) * .pi * 0.4 - .pi / 2, p = disc(-0.03 + cos(a) * 0.058, -0.03 + sin(a) * 0.058, 0.042); fill(p, petal); edge(p) }
            fill(disc(-0.03, -0.03, 0.036), heart)
        case .berry:
            let path = CGMutablePath(), r = 0.062
            path.move(to: CGPoint(x: -0.03 - r, y: -0.03)); path.addArc(center: CGPoint(x: -0.03, y: -0.03), radius: r, startAngle: .pi, endAngle: 0, clockwise: false)
            path.addLine(to: CGPoint(x: -0.03, y: 0.1)); path.closeSubpath()
            fill(path, Self.red); edge(path)
            leaf(-0.03, -0.085, 0.07, -150, Self.green); leaf(-0.03, -0.085, 0.07, -30, Self.green)
        }
    }
}
