import SwiftUI

/// Foam at illustration scale: broken warm-grey arcs and milky facets remain legible
/// after downsampling. Irregular packing avoids the horizontal bands of a stipple grid.
/// Static, batched fields keep the material still while the head rises.
enum DrinkFoamMaterial {
    struct Field {
        let size: CGSize
        let milk: Path
        let shade: Path
        let light: Path
    }

    static let side = make(width: 44, height: 27, spacing: 1.65, seed: 0xF0A51)
    static let top = make(width: 44, height: 9, spacing: 1.35, seed: 0xF0A52)
    static let smallSide = make(width: 44, height: 27, spacing: 2.9, seed: 0xF0A53)
    static let smallTop = make(width: 44, height: 9, spacing: 2.5, seed: 0xF0A54)
    /// Design-space stroke width: about one device pixel in the phone detail illustration.
    static let reliefWidth: CGFloat = 0.26

    private static func make(width: CGFloat, height: CGFloat, spacing: CGFloat, seed: UInt64) -> Field {
        var random = InkRandom(seed: seed)
        var milk = Path(), shade = Path(), light = Path()
        var centers: [CGPoint] = []
        let count = Int(width * height / (spacing * spacing))
        // Rejection sampling has no aligned rows. A modest minimum separation keeps cells
        // close together without black clumps; the bounded attempts run only once.
        for _ in 0..<(count * 8) {
            guard centers.count < count else { break }
            let center = CGPoint(x: random.value(0...width), y: random.value(0...height))
            guard !centers.contains(where: { hypot($0.x - center.x, $0.y - center.y) < spacing * 0.60 }) else { continue }
            centers.append(center)
            let rx = spacing * random.value(0.27...0.48), ry = rx * random.value(0.65...0.95)
            milk.addEllipse(in: CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2))
            // Never outline a whole bubble. Short, varied arcs suggest the squeezed spaces
            // between neighbours; highlights catch the opposite edge.
            let angle = random.value(-0.15...0.85)
            func point(_ a: CGFloat, inset: CGFloat = 1) -> CGPoint {
                CGPoint(x: center.x + cos(a) * rx * inset, y: center.y + sin(a) * ry * inset)
            }
            shade.move(to: point(angle))
            shade.addQuadCurve(to: point(angle + random.value(1.25...2.05)),
                               control: point(angle + 0.9, inset: 1.25))
            if random.value(0...1) > 0.25 {
                light.move(to: point(angle + .pi))
                light.addQuadCurve(to: point(angle + .pi + 1.1), control: point(angle + .pi + 0.55, inset: 1.13))
            }
        }
        return Field(size: CGSize(width: width, height: height), milk: milk, shade: shade, light: light)
    }

    static func draw(in context: inout GraphicsContext, crown: DrinkFoam.Crown,
                     transform: CGAffineTransform, scale: CGFloat, theme: InkTheme) {
        let body = crown.body.applying(transform), cap = crown.cap.applying(transform)
        let warm = RGB(hex: theme.isNight ? "#AAA18E" : "#A49477")
        let white = RGB(hex: theme.isNight ? "#FFF6DE" : "#FFFFFF")
        var material = context
        material.clip(to: body)
        let bounds = body.boundingRect
        // Broad milk-white cushions make the foam cohesive at a glance. The subtle warm
        // shade lies below each cushion, rather than isolated dark blotches in the foam.
        for (x, y, radius) in [(0.20, 0.24, 0.24), (0.53, 0.37, 0.27), (0.76, 0.28, 0.20)] {
            let center = CGPoint(x: bounds.minX + bounds.width * x, y: bounds.minY + bounds.height * y)
            material.fill(body, with: .radialGradient(
                Gradient(colors: [warm.color.opacity(0.075), warm.color.opacity(0)]),
                center: CGPoint(x: center.x + 1.5 * scale, y: center.y + 3 * scale),
                startRadius: 0, endRadius: bounds.width * radius))
            material.fill(body, with: .radialGradient(
                Gradient(colors: [white.color.opacity(0.52), white.color.opacity(0)]),
                center: center, startRadius: 0, endRadius: bounds.width * radius * 0.85))
        }
        func paint(_ field: Field, in rect: CGRect, clip: Path, opacity: Double, on context: GraphicsContext) {
            var layer = context
            layer.clip(to: clip)
            layer.opacity *= opacity
            let placement = CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / field.size.width, y: rect.height / field.size.height)
                .concatenating(transform)
            layer.fill(field.milk.applying(placement), with: .color(white.color.opacity(0.50)))
            let stroke = StrokeStyle(lineWidth: reliefWidth * scale, lineCap: .round, lineJoin: .round)
            layer.stroke(field.shade.applying(placement), with: .color(warm.color.opacity(theme.artStyle == .watercolor ? 0.30 : 0.38)), style: stroke)
            layer.stroke(field.light.applying(placement), with: .color(white.color.opacity(0.95)), style: stroke)
        }
        let full = scale >= 1
        material.drawLayer { relief in
            paint(full ? side : smallSide, in: crown.body.boundingRect, clip: body.subtracting(cap), opacity: 1, on: relief)
            paint(full ? top : smallTop, in: crown.cap.boundingRect, clip: cap, opacity: 0.85, on: relief)
            relief.blendMode = .destinationIn
            relief.fill(body, with: .linearGradient(Gradient(stops: [
                .init(color: .white, location: 0), .init(color: .white, location: 0.74),
                .init(color: .clear, location: 1),
            ]), startPoint: CGPoint(x: bounds.midX, y: bounds.minY), endPoint: CGPoint(x: bounds.midX, y: bounds.maxY)))
        }
    }
}
