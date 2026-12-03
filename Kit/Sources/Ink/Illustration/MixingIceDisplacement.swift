import CoreGraphics
import Foundation

/// Displacement starts with actual contact, not with the clock of the scoop action.
/// The small cross-section solver uses the same ice poses and gravity plane as the drawing.
enum MixingIceDisplacement {
    static func fraction(base: Double, maximum: Double, polygon: [CGPoint],
                         vessel: MixingMotion.Pose, ice: [MixingMotion.Particle],
                         gravityAngle: Double? = nil, referenceAreaRatio: Double = 1) -> Double {
        let base = min(0.82 * referenceAreaRatio, max(0, base))
        guard base > 0.001, maximum > 0 else { return base }
        let angle = gravityAngle ?? vessel.rotation
        let rotation = CGAffineTransform(rotationAngle: angle * .pi / 180)
        let inertia = CGAffineTransform(rotationAngle: (angle - vessel.rotation) * .pi / 180)
        let container = polygon.map { $0.applying(rotation) }
        let orientation = container.indices.reduce(0.0) { sum, i in
            let b = container[(i + 1) % container.count], a = container[i]
            return sum + a.x * b.y - b.x * a.y
        } >= 0 ? 1.0 : -1.0
        let pieces = ice.filter { $0.target == "shaker" }.compactMap { particle -> ([CGPoint], Double)? in
            let r = particle.size / 2
            var shape = [CGPoint(x: -r, y: -r), CGPoint(x: r, y: -r), CGPoint(x: r, y: r), CGPoint(x: -r, y: r)]
                .map { point -> CGPoint in
                    let world = particle.pose.point(point)
                    return CGPoint(x: (world.x - vessel.x) / vessel.scale, y: (world.y - vessel.y) / vessel.scale)
                        .applying(inertia)
                }
            let whole = MixingLiquidSurface.area(shape)
            for i in container.indices {
                let a = container[i], b = container[(i + 1) % container.count]
                let normal = CGPoint(x: (a.y - b.y) * orientation, y: (b.x - a.x) * orientation)
                shape = MixingLiquidSurface.clip(shape, normal: normal, minimum: a.x * normal.x + a.y * normal.y)
            }
            return shape.isEmpty ? nil : (shape, whole)
        }
        guard !pieces.isEmpty else { return base }
        var fill = base
        // Each full-size mixing cube contributes one fifth of the established full-ice allowance.
        // Starting at the undisplaced plane prevents ice still in the air from raising the surface.
        for _ in 0..<6 {
            let level = MixingLiquidSurface(polygon: polygon, angle: angle, fraction: fill).level
            let immersed = pieces.reduce(0.0) { sum, piece in
                let wet = MixingLiquidSurface.clip(piece.0, normal: CGPoint(x: 0, y: 1), minimum: level)
                return sum + MixingLiquidSurface.area(wet) / max(0.001, piece.1) / 5
            }
            let next = min(0.82 * referenceAreaRatio, base + min(maximum, 0.11 * referenceAreaRatio * immersed))
            if abs(next - fill) < 0.000001 { return next }
            fill = next
        }
        return fill
    }
}
