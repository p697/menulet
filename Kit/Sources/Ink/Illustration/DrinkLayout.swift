import Catalog
import SwiftUI

/// Where a drink's pieces sit, shared by the painted media: the glass in view space, how full it is, the liquid, its
/// surface, the poured layers and the ice. A renderer only decides how each piece is painted, so every medium agrees
/// on the drink itself. Same 100 × 140 design space as `DrinkRenderer`.
struct DrinkLayout {
    let spec: DrinkSpec
    let geometry: GlassGeometry
    let scale: CGFloat
    let toView: CGAffineTransform
    /// The drink's colours, bottom first.
    let colors: [RGB]
    let signature: RGB
    let opaque: Bool
    let pour: CGFloat
    let surfaceY: CGFloat
    /// The bowl in view space.
    let bowl: Path
    /// The liquid in view space; nil before the pour or inside an opaque vessel.
    let liquid: Path?
    /// The top of the drink, in design space; nil before the pour.
    let surface: Ellipse?

    init(spec: DrinkSpec, size: CGSize, revealInterior: Bool = false) {
        self.spec = spec
        scale = min(size.width / 100, size.height / 140)
        let origin = CGPoint(x: (size.width - 100 * scale) / 2, y: (size.height - 140 * scale) / 2)
        toView = CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: scale, y: scale)
        geometry = revealInterior ? GlassGeometry.make(spec.glass).preparation : GlassGeometry.make(spec.glass)
        colors = (spec.look.colors.isEmpty ? ["#EEEEEE"] : spec.look.colors).map(RGB.init(hex:))
        signature = RGB(hex: ColorWash.signature(of: spec.look.colors))
        opaque = geometry.opaqueBody != nil
        pour = CGFloat(min(max(spec.pour, 0), 1))
        let fill = CGFloat(min(max(spec.look.fill, 0.2), 1)) * pour
        surfaceY = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * fill
        bowl = geometry.bowl.applying(toView)
        if spec.pour > 0, !opaque {
            let level = CGRect(x: 0, y: surfaceY, width: 100, height: geometry.liquidBottom - surfaceY + 2).applying(toView)
            liquid = bowl.intersection(Path(level))
        } else {
            liquid = nil
        }
        let rim = geometry.rim
        if spec.pour > 0, let span = opaque ? (rim.center.x - rim.rx + 1, rim.center.x + rim.rx - 1) : geometry.width(at: surfaceY) {
            surface = Ellipse(center: CGPoint(x: (span.0 + span.1) / 2, y: opaque ? rim.center.y : surfaceY),
                              rx: (span.1 - span.0) / 2, ry: max(1.4, rim.ry * (span.1 - span.0) / (rim.rx * 2)))
        } else {
            surface = nil
        }
    }

    /// A first drop must not instantly paint an entire meniscus across a flat-bottomed glass.
    var liquidVisibility: Double { min(1, Double(pour) / 0.02) }

    /// Where the glass stands: the horizontal extent of its lowest few points, and the ground line, in design space.
    var footprint: (minX: CGFloat, maxX: CGFloat, ground: CGFloat) {
        let ground = geometry.strokes.reduce(CGRect.null) { $0.union($1.boundingRect) }.maxY
        var minX = CGFloat.infinity, maxX = -CGFloat.infinity
        for stroke in geometry.strokes {
            for subpath in InkGeometry.polylines(of: stroke, spacing: 1) {
                for point in subpath.points where point.y > ground - 7 {
                    minX = min(minX, point.x)
                    maxX = max(maxX, point.x)
                }
            }
        }
        return minX < maxX ? (minX, maxX, ground) : (30, 70, ground)
    }

    /// The thick glass under a tumbler's floor, in view space; nil for stemmed glasses and opaque vessels.
    var glassBase: Path? {
        guard [.rocks, .highball, .collins, .shot].contains(spec.glass), !opaque, let floor = geometry.details.first,
              let base = geometry.strokes.last,
              let top = InkGeometry.polylines(of: floor, spacing: 1).first?.points,
              let bottom = InkGeometry.polylines(of: base, spacing: 1).first?.points else { return nil }
        var slab = Path()
        slab.move(to: top[0])
        for point in top.dropFirst() { slab.addLine(to: point) }
        for point in bottom.reversed() { slab.addLine(to: point) }
        slab.closeSubpath()
        return slab.applying(toView)
    }

    /// Curved cross-sections share the glass rim's perspective. Each band meets the next
    /// at the same front arc, so cream cannot end in a flat stripe across a round glass.
    var bands: [(path: Path, color: RGB)] {
        guard spec.look.layered, colors.count > 1, let liquid else { return [] }
        let bottom = geometry.liquidBottom + 2
        let height = bottom - surfaceY
        var used = 0.0
        return colors.enumerated().map { index, color in
            let lower = bottom - height * used
            used += layerWeights[index]
            let upper = index == colors.count - 1 ? surfaceY - 2 : bottom - height * used
            var band = Path()
            band.move(to: CGPoint(x: 0, y: upper))
            appendFront(at: upper, to: &band, reversed: false)
            band.addLine(to: CGPoint(x: 100, y: lower))
            appendFront(at: lower, to: &band, reversed: true)
            band.closeSubpath()
            return (liquid.intersection(band.applying(toView)), color)
        }
    }

    var layerSurfaces: [(ellipse: Ellipse, color: RGB)] {
        guard spec.look.layered, colors.count > 1, liquid != nil else { return [] }
        var used = 0.0
        return colors.dropLast().enumerated().compactMap { index, color in
            used += layerWeights[index]
            guard layerWeights[index] > 0.001, layerWeights[index + 1] > 0.001 else { return nil }
            let y = geometry.liquidBottom + 2 - (geometry.liquidBottom + 2 - surfaceY) * used
            guard let section = crossSection(at: y) else { return nil }
            return (section, color.mix(colors[index + 1], 0.65))
        }
    }

    private func crossSection(at y: CGFloat) -> Ellipse? {
        guard let span = geometry.width(at: y) else { return nil }
        return Ellipse(center: CGPoint(x: (span.minX + span.maxX) / 2, y: y),
                       rx: (span.maxX - span.minX) / 2,
                       ry: geometry.rim.ry * (span.maxX - span.minX) / (geometry.rim.rx * 2))
    }

    private func appendFront(at y: CGFloat, to path: inout Path, reversed: Bool) {
        guard let e = crossSection(at: y) else {
            path.addLine(to: CGPoint(x: reversed ? 0 : 100, y: y)); return
        }
        let left = e.center.x - e.rx, right = e.center.x + e.rx
        path.addLine(to: CGPoint(x: reversed ? right : left, y: y))
        path.addCurve(to: CGPoint(x: reversed ? left : right, y: y),
                      control1: CGPoint(x: reversed ? right : left, y: y + e.ry * 1.34),
                      control2: CGPoint(x: reversed ? left : right, y: y + e.ry * 1.34))
        path.addLine(to: CGPoint(x: reversed ? 0 : 100, y: y))
    }

    private var layerWeights: [Double] {
        if let values = spec.layerWeights, values.count == colors.count, values.allSatisfy({ $0.isFinite && $0 >= 0 }) {
            let total = values.reduce(0, +)
            if total > 0 { return values.map { $0 / total } }
        }
        return Array(repeating: 1 / Double(colors.count), count: colors.count)
    }

    /// Shared finished-drink ice geometry in design space.
    typealias Ice = DrinkIce.Piece

    var ice: [Ice] {
        guard let surface = DrinkIce.restingSurface(spec: spec, geometry: geometry), !opaque else { return [] }
        return DrinkIce.layout(spec: spec, geometry: geometry, surface: surface)
    }

    /// How deep a foam cap sits under the surface, in design units.
    static let foamDepth: CGFloat = 6

    /// The foam cap under the surface, in view space with a scalloped lower edge; nil without foam or before the pour ends.
    var foam: Path? {
        guard spec.look.foam, spec.look.foamRise <= 0, pour > 0.97, let surface else { return nil }
        var random = InkRandom(seed: spec.seed ^ 0xF0A)
        let (y, depth) = (surface.center.y, Self.foamDepth)
        let left = surface.center.x - surface.rx - 1.5, right = surface.center.x + surface.rx + 1.5
        var foam = Path()
        foam.move(to: CGPoint(x: left, y: y + depth))
        foam.addLine(to: CGPoint(x: left, y: y))
        foam.addLine(to: CGPoint(x: right, y: y))
        foam.addLine(to: CGPoint(x: right, y: y + depth))
        var x = right
        while x > left {
            let next = x - random.value(4...7)
            foam.addQuadCurve(to: CGPoint(x: next, y: y + depth), control: CGPoint(x: (x + next) / 2, y: y + depth + random.value(1.2...2.6)))
            x = next
        }
        foam.closeSubpath()
        return foam.applying(toView)
    }

    /// Bubbles rising in a sparkling drink, in design space, in columns that grow toward the surface. `filled` ones
    /// catch the light.
    var bubbles: [(center: CGPoint, radius: CGFloat, filled: Bool)] {
        guard spec.look.bubbles, pour > 0.6, !opaque, let surface else { return [] }
        var random = InkRandom(seed: spec.seed ^ 0xB0B)
        var result: [(center: CGPoint, radius: CGFloat, filled: Bool)] = []
        let columns = Int(random.value(3...4.99))
        for column in 0..<columns {
            let x = surface.center.x - surface.rx * 0.6 + surface.rx * 1.2 * CGFloat(column) / CGFloat(max(columns - 1, 1)) + random.value(-3...3)
            var y = geometry.liquidBottom - random.value(4...12)
            var radius = random.value(0.45...0.7)
            while y > surface.center.y + 3 {
                if random.value(0...1) > 0.3 {
                    result.append((CGPoint(x: x + random.value(-1.4...1.4), y: y), radius, random.value(0...1) > 0.6))
                }
                y -= random.value(5...11)
                radius = min(radius + 0.08, 1.4)
            }
        }
        return result
    }

    /// Wisps of steam over a hot drink, in view space.
    var steam: [Path] {
        guard spec.ice == .hot, let surface else { return [] }
        var random = InkRandom(seed: spec.seed ^ 0x57EA)
        return (0..<3).map { index in
            let x = surface.center.x + (CGFloat(index) - 1) * min(surface.rx * 0.45, 9) + random.value(-1...1)
            let base = surface.center.y - 5 - (index == 1 ? 3 : 0)
            let height = random.value(14...20)
            var wisp = Path()
            wisp.move(to: CGPoint(x: x, y: base))
            wisp.addCurve(to: CGPoint(x: x + random.value(-1...1), y: base - height),
                          control1: CGPoint(x: x + 4.5, y: base - height * 0.35), control2: CGPoint(x: x - 4.5, y: base - height * 0.7))
            return wisp.applying(toView)
        }
    }

    /// The garnishes, once the drink is poured, dropping in from above while `garnishDrop` is short of 1.
    func paintGarnish(on context: GraphicsContext, theme: InkTheme, seed: UInt64) {
        guard pour >= 0.999, spec.garnishDrop > 0 else { return }
        var layer = context
        let lift = 1 - spec.garnishDrop
        if lift != 0 {
            let pivot = geometry.rim.center.applying(toView)
            layer.opacity = min(max(spec.garnishDrop * 4, 0), 1)
            layer.translateBy(x: pivot.x, y: pivot.y - 14 * lift)
            layer.rotate(by: .degrees(2 * lift))
            layer.translateBy(x: -pivot.x, y: -pivot.y)
        }
        var garnish = GarnishPainter(context: layer, theme: theme, rim: geometry.rim, surfaceY: opaque ? geometry.rim.center.y : surfaceY,
                                     toView: toView, scale: scale, random: InkRandom(seed: seed))
        for index in MixingGarnishGeometry.paintOrder(spec.garnish) {
            let item = spec.garnish[index]
            let anchor = MixingGarnishGeometry.placement(item, index: index, garnishes: spec.garnish, sides: spec.look.garnishSides, geometry: geometry, surface: surfaceY)
            garnish.draw(item, geometry: geometry, placement: anchor)
        }
    }
}
