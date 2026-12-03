import SwiftUI

extension Pen {
    /// A fine dip pen: thin, quick, lifting at both ends.
    public static let nib = Pen(width: 0.8, wobble: 0.45, wavelength: 34, taper: 11, overshoot: 2.6, pressure: 0.5)
    /// The lighter second pass of a sketched line, and small details.
    public static let hairline = Pen(width: 0.5, wobble: 0.35, wavelength: 26, taper: 7, overshoot: 1.8, pressure: 0.35)
}

extension RGB {
    /// The colour glazed over itself: deeper and richer in the same hue, never muddy.
    public func glazed(_ t: Double) -> RGB { mix(RGB(r: r * r, g: g * g, b: b * b), t) }
}

extension InkRandom {
    /// Standard normal value (Box–Muller).
    mutating func gaussian() -> CGFloat {
        let u = max(value(0...1), 1e-6), v = value(0...1)
        return sqrt(-2 * log(u)) * cos(2 * .pi * v)
    }
}

enum Watercolor {
    /// `path` with its outline nudged in and out, like pigment that crept a little past, or stopped short of, the line.
    static func deform(_ path: Path, amount: CGFloat, wavelength: CGFloat, seed: UInt64) -> Path {
        var random = InkRandom(seed: seed)
        var result = Path()
        for subpath in InkGeometry.polylines(of: path, spacing: max(wavelength / 7, 0.6)) {
            let points = subpath.points
            guard points.count > 2 else { continue }
            let wobble = Wobble(seed: random.next())
            let phase = random.value(0...20)
            let lengths = InkGeometry.cumulativeLengths(points)
            for index in points.indices {
                let normal = InkGeometry.normalAt(points, index)
                let offset = wobble(lengths[index] / max(wavelength, 0.1) + phase) * amount
                let point = CGPoint(x: points[index].x + normal.dx * offset, y: points[index].y + normal.dy * offset)
                if index == 0 { result.move(to: point) } else { result.addLine(to: point) }
            }
            if subpath.closed { result.closeSubpath() }
        }
        return result
    }

    /// Pigment that settled into the paper's tooth: soft clusters of specks over a fine grain. Mostly white, for
    /// `multiply` on paper; inverted for `screen` on the board.
    static let granulation = NoiseTile.grayImage(granulationDepth.map { 1 - $0 }, size: granulationSize)
    static let granulationDark = NoiseTile.grayImage(granulationDepth, size: granulationSize)
    static let granulationSize = 256

    private static let granulationDepth: [Double] = {
        let size = granulationSize
        var random = InkRandom(seed: 11)
        let mottle = NoiseTile.field(size: size, passes: 2, radius: 6, random: &random)
        let clusters = NoiseTile.field(size: size, passes: 2, radius: 2, random: &random)
        return (0..<size * size).map { index in
            // Broad mottling where the wash settled unevenly, then specks clumped in the paper's hollows.
            var depth = mottle[index] * 0.07 + Double(random.value(0...0.03))
            if Double(random.value(0...1)) < pow(clusters[index], 3) * 0.6 { depth += 0.12 + Double(random.value(0...0.2)) }
            return depth
        }
    }()
}

/// One splash of paint as translucent layers: each a slightly different deformation of the same blot, so colour deepens
/// where most layers overlap and the edge stays soft and ragged (Tyler Hobbs's polygon-deformation watercolour).
enum WatercolorBloom {
    private final class Paths: NSObject {
        let value: [Path]
        init(_ value: [Path]) { self.value = value }
    }
    private final class Cache: @unchecked Sendable {
        let values = NSCache<NSString, Paths>()
        init() { values.countLimit = 96 }
    }
    private static let cache = Cache()

    private struct Vertex { var point: CGPoint; var variance: CGFloat }

    /// Layers in a unit space centred on the origin with radius about 1; transform them into place.
    static func layers(seed: UInt64, count: Int = 14) -> [Path] {
        let key = "\(seed):\(count)" as NSString
        if let saved = cache.values.object(forKey: key) { return saved.value }
        let result = makeLayers(seed: seed, count: count)
        cache.values.setObject(Paths(result), forKey: key)
        return result
    }
    private static func makeLayers(seed: UInt64, count: Int) -> [Path] {
        var random = InkRandom(seed: seed)
        let sides = 10
        var base: [Vertex] = (0..<sides).map { index in
            let angle = CGFloat(index) / CGFloat(sides) * 2 * .pi + random.value(-0.2...0.2)
            let radius = random.value(0.78...0.95)
            return Vertex(point: CGPoint(x: cos(angle) * radius, y: sin(angle) * radius), variance: random.value(0.5...1.6))
        }
        base = subdivide(base, depth: 3, spread: 0.12, random: &random)
        return (0..<count).map { _ in
            let layer = subdivide(base, depth: 3, spread: 0.08, random: &random)
            var path = Path()
            path.move(to: layer[0].point)
            for vertex in layer.dropFirst() { path.addLine(to: vertex.point) }
            path.closeSubpath()
            return path
        }
    }

    /// Flicked drops around the splash, in the same unit space.
    static func splatter(seed: UInt64, count: Int) -> [Path] {
        var random = InkRandom(seed: seed ^ 0x5B1A)
        return (0..<count).map { _ in
            let angle = random.value(0...(2 * .pi))
            let distance = random.value(0.95...1.45)
            let radius = random.value(0.012...0.05)
            let center = CGPoint(x: cos(angle) * distance, y: sin(angle) * distance)
            return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
    }

    private static func subdivide(_ vertices: [Vertex], depth: Int, spread: CGFloat, random: inout InkRandom) -> [Vertex] {
        var current = vertices
        for _ in 0..<depth {
            var next: [Vertex] = []
            next.reserveCapacity(current.count * 2)
            for index in current.indices {
                let a = current[index], b = current[(index + 1) % current.count]
                next.append(a)
                let length = distance(a.point, b.point)
                let variance = (a.variance + b.variance) / 2
                let angle = random.value(0...(2 * .pi))
                let push = random.gaussian() * length * spread * variance
                let mid = CGPoint(x: (a.point.x + b.point.x) / 2 + cos(angle) * push,
                                  y: (a.point.y + b.point.y) / 2 + sin(angle) * push)
                next.append(Vertex(point: mid, variance: variance * random.value(0.8...1.15)))
            }
            current = next
        }
        return current
    }
}

extension GraphicsContext {
    /// Transparent pigment laid into `path` (in view space). The paint's edge wanders a little off the line, the colour
    /// runs deeper in one place and thinner in another, a second glaze dries with its own hard edge, pigment gathers
    /// darker at the rim, the paper breathes through near the light and granulation settles in the tooth. On the
    /// chalkboard the same shape is gouache: nearly opaque, with a pale chalky edge.
    ///
    /// `detail` below 1 keeps only the glaze and its crisp edge, for small drawings where the rest would not show.
    func wash(_ path: Path, color: RGB, theme: InkTheme, scale: CGFloat, seed: UInt64,
              strength: Double = 1, edge: Double = 0.5, lift: Double = 0.3, detail: Double = 1) {
        wash(path, colors: [color], theme: theme, scale: scale, seed: seed, strength: strength, edge: edge, lift: lift, detail: detail)
    }

    /// The same wash shaded from top to bottom through `colors` (top first), as one glaze.
    func wash(_ path: Path, colors: [RGB], theme: InkTheme, scale: CGFloat, seed: UInt64,
              strength: Double = 1, edge: Double = 0.5, lift: Double = 0.3, detail: Double = 1) {
        let bounds = path.boundingRect
        guard !colors.isEmpty, !bounds.isEmpty, bounds.width.isFinite, bounds.height.isFinite else { return }
        var random = InkRandom(seed: seed)
        let night = theme.isNight
        let full = detail >= 1
        let white = RGB(r: 1, g: 1, b: 1)
        let pigments = colors.map { night ? $0.mix($0.vivid, 0.3).mix(white, 0.05) : $0 }
        let pigment = pigments.dropFirst().reduce(pigments[0]) { $0.mix($1, 0.5) }
        let deep = night ? pigment.mix(RGB(hex: "#0B0A09"), 0.35) : pigment.glazed(0.9)
        let reach = max(bounds.width, bounds.height)
        let body = full ? Watercolor.deform(path, amount: 0.8 * scale, wavelength: 10 * scale, seed: random.next()) : path

        var paint = self
        paint.blendMode = night ? .normal : .multiply
        let opacity = min((night ? 0.9 : 0.78) * strength, 1)
        if pigments.count == 1 {
            paint.fill(body, with: .color(pigment.color.opacity(opacity)))
        } else {
            paint.fill(body, with: .linearGradient(Gradient(colors: pigments.map { $0.color.opacity(opacity) }),
                                                   startPoint: CGPoint(x: bounds.midX, y: bounds.minY),
                                                   endPoint: CGPoint(x: bounds.midX, y: bounds.maxY)))
        }

        var inside = self
        inside.clip(to: body)
        inside.blendMode = night ? .normal : .multiply
        if full {
            // Wet into wet: deeper where the brush lingered, brighter where clean colour was dropped in.
            let blotches: [(RGB, Double, ClosedRange<CGFloat>)] = [(deep, 0.22, 0.55...0.95), (pigment.vivid, 0.2, 0.1...0.5)]
            for (tint, alpha, rows) in blotches {
                let center = CGPoint(x: bounds.minX + bounds.width * random.value(0.15...0.85),
                                     y: bounds.minY + bounds.height * random.value(rows))
                inside.fill(Path(bounds.insetBy(dx: -2, dy: -2)), with: .radialGradient(
                    Gradient(colors: [tint.color.opacity(alpha * strength), tint.color.opacity(0)]),
                    center: center, startRadius: 0, endRadius: reach * random.value(0.3...0.55)))
            }
            if min(bounds.width, bounds.height) > 14 * scale {
                // A second glaze over the lower part that dried with its own edge.
                let top = bounds.minY + bounds.height * random.value(0.35...0.6)
                var lower = Path()
                lower.move(to: CGPoint(x: bounds.minX - 4, y: bounds.maxY + 4))
                lower.addLine(to: CGPoint(x: bounds.minX - 4, y: top + random.value(-2...2) * scale))
                lower.addCurve(to: CGPoint(x: bounds.maxX + 4, y: top + random.value(-2...2) * scale),
                               control1: CGPoint(x: bounds.minX + bounds.width * 0.33, y: top + random.value(-3...3) * scale),
                               control2: CGPoint(x: bounds.minX + bounds.width * 0.66, y: top + random.value(-3...3) * scale))
                lower.addLine(to: CGPoint(x: bounds.maxX + 4, y: bounds.maxY + 4))
                lower.closeSubpath()
                let glaze = Watercolor.deform(lower, amount: 0.9 * scale, wavelength: 8 * scale, seed: random.next())
                inside.fill(glaze, with: .color((pigments.last ?? pigment).color.opacity((night ? 0.14 : 0.16) * strength)))
                var line = inside
                line.clip(to: glaze)
                line.stroke(glaze, with: .color(deep.color.opacity(0.22 * edge * strength)), lineWidth: 0.9 * scale)
            }
        }
        if lift > 0 {
            let light = CGPoint(x: bounds.minX + bounds.width * 0.3, y: bounds.minY + bounds.height * 0.3)
            let paper = night ? white : theme.illustrationPaper.mix(white, 0.5)
            var breath = inside
            breath.blendMode = .normal
            breath.fill(Path(bounds.insetBy(dx: -2, dy: -2)), with: .radialGradient(
                Gradient(colors: [paper.color.opacity(lift * (night ? 0.3 : 0.6)), paper.color.opacity(0)]),
                center: light, startRadius: 0, endRadius: reach * 0.45))
        }
        if edge > 0 {
            // Pigment carried to the edge as the wash dried: a crisp line, then a soft falloff inward.
            let rim = night ? pigment.mix(white, 0.45) : deep
            inside.stroke(body, with: .color(rim.color.opacity(min(edge * strength * (night ? 0.55 : 0.9), 1))),
                          lineWidth: max(0.7, 1.1 * scale))
            if full {
                var soft = inside
                soft.addFilter(.blur(radius: 1.3 * scale))
                soft.stroke(body, with: .color(rim.color.opacity(edge * strength * 0.3)), lineWidth: 4 * scale)
            }
        }
        if full { inside.granulate(bounds: bounds, strength: 0.3 * strength, night: night) }
    }

    /// Pigment specks inside the current clip.
    func granulate(bounds: CGRect, strength: Double, night: Bool) {
        var layer = self
        layer.opacity *= strength
        layer.blendMode = night ? .screen : .multiply
        layer.tile(night ? Watercolor.granulationDark : Watercolor.granulation, scale: 1.5, over: bounds)
    }

    /// A line sketched twice: the main nib stroke, then a lighter, slightly offset pass, as a quick hand redraws an edge.
    func sketch(_ path: Path, pen: Pen, color: Color, seed: UInt64, scale: CGFloat, ghost: Bool = true) {
        ink(path, pen: pen, color: color, seed: seed)
        guard ghost else { return }
        var second = self
        second.translateBy(x: 0.45 * scale, y: -0.35 * scale)
        // Wide enough, and short enough in its taper, never to break into sub-pixel specks.
        var light = pen
        light.width = max(pen.width * 0.6, 0.6)
        light.taper *= 0.5
        light.overshoot *= 1.6
        second.ink(path, pen: light, color: color.opacity(0.3), seed: seed ^ 0x5EED)
    }

    /// A splash of `color` filling roughly `rect`, with a few flicked drops: a thin bright stain on paper, a dusting of
    /// pale chalk pastel on the board.
    func bloom(in rect: CGRect, color: RGB, theme: InkTheme, seed: UInt64, strength: Double = 1, splatter: Int = 7) {
        let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: rect.width / 2, y: rect.height / 2)
        let night = theme.isNight
        let tint = color.vivid.mix(RGB(r: 1, g: 1, b: 1), night ? 0.3 : 0.12)
        var layer = self
        layer.blendMode = night ? .normal : .multiply
        let alpha = (night ? 0.055 : 0.045) * strength
        let layers = WatercolorBloom.layers(seed: seed, count: 16).map { $0.applying(transform) }
        for path in layers {
            layer.fill(path, with: .color(tint.color.opacity(alpha)))
        }
        if let edge = layers.last {
            var rim = layer
            rim.clip(to: edge)
            rim.stroke(edge, with: .color(tint.color.opacity(alpha * 3)), lineWidth: max(rect.width, rect.height) * 0.012)
        }
        for drop in WatercolorBloom.splatter(seed: seed, count: splatter) {
            layer.fill(drop.applying(transform), with: .color(tint.color.opacity((night ? 0.25 : 0.35) * strength)))
        }
        var grain = self
        grain.clip(to: layers.first ?? Path(rect))
        grain.granulate(bounds: rect, strength: 0.25 * strength, night: night)
    }
}
