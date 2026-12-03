import CoreGraphics
import Foundation

/// Axial transport through the complete sealed chamber. A continuous depth profile moves
/// the liquid mass, instead of flipping a hydrostatic plane across 90 degrees. Calibrating
/// its depth conserves cross-sectional volume during both travel and the return to gravity.
struct MixingSloshSurface {
    let points: [CGPoint]
    let fill: [CGPoint]
    let filledArea: Double

    init(polygon: [CGPoint], angle: Double, fraction: Double,
         travel: Double, speed: Double, activity: Double) {
        let top = polygon.map(\.y).min() ?? 0, bottom = polygon.map(\.y).max() ?? 0
        let count = 64
        // Include corners so the trapezoidal integration follows the actual chamber walls.
        let ys = Array(Set((0...count).map { top + (bottom - top) * Double($0) / Double(count) }
            + polygon.map(\.y))).sorted()
        let walls = ys.map { y -> (Double, Double) in
            var xs: [Double] = []
            for i in polygon.indices {
                let a = polygon[i], b = polygon[(i + 1) % polygon.count]
                if abs(a.y - y) < 0.00001 { xs.append(a.x) }
                if (a.y - y) * (b.y - y) <= 0, a.y != b.y {
                    xs.append(a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y))
                }
            }
            return (xs.min() ?? 0, xs.max() ?? 0)
        }
        let calm = MixingLiquidSurface(polygon: polygon, angle: angle, fraction: fraction)
        let sine = sin(angle * .pi / 180), cosine = cos(angle * .pi / 180)
        let weight = min(1, max(0, activity))
        let center = (top + bottom) / 2 - (bottom - top) * 0.50 * travel
        let depths = ys.indices.map { i -> Double in
            let y = ys[i], width = max(0.001, walls[i].1 - walls[i].0)
            let rest: Double
            if abs(sine) < 0.0001 {
                rest = y * cosine >= calm.level ? 1 : 0
            } else {
                rest = min(1, max(0, (walls[i].1 - (calm.level - cosine * y) / sine) / width))
            }
            // A longer trailing shoulder follows the moving mass; the leading edge compresses
            // into the wall. No extra oscillation clock or detached random splashes.
            let behind = (y - center) * speed > 0
            let spread = 27 + (behind ? 13 * abs(speed) : 0)
            let pulse = exp(-0.5 * pow((y - center) / spread, 2))
            return rest * (1 - weight) + pulse * weight
        }
        func depth(_ i: Int, gain: Double) -> Double { min(1, max(0, depths[i] * gain)) }
        func area(_ gain: Double) -> Double {
            (0..<ys.count - 1).reduce(0) { sum, i in
                let a = (walls[i].1 - walls[i].0) * depth(i, gain: gain)
                let b = (walls[i + 1].1 - walls[i + 1].0) * depth(i + 1, gain: gain)
                return sum + (a + b) * (ys[i + 1] - ys[i]) / 2
            }
        }
        let target = MixingLiquidSurface.area(polygon) * min(0.95, max(0, fraction))
        var low = 0.0, high = 1.0
        while area(high) < target, high < 1e12 { high *= 2 }
        for _ in 0..<20 {
            let mid = (low + high) / 2
            if area(mid) < target { low = mid } else { high = mid }
        }
        let gain = (low + high) / 2
        points = ys.indices.map { i in
            CGPoint(x: walls[i].1 - (walls[i].1 - walls[i].0) * depth(i, gain: gain), y: ys[i])
        }
        fill = points + ys.indices.reversed().map { CGPoint(x: walls[$0].1, y: ys[$0]) }
        filledArea = MixingLiquidSurface.area(fill)
    }
}
