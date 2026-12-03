import CoreGraphics
import Foundation

/// A gravity-level liquid plane, projected through the vessel's cross section. The renderer
/// gives that plane an elliptical meniscus; volume calculations remain independent of decoration.
struct MixingLiquidSurface {
    let level: Double
    let left: Double
    let right: Double

    init(polygon source: [CGPoint], angle: Double, fraction: Double) {
        let polygon = source.map { $0.applying(CGAffineTransform(rotationAngle: angle * .pi / 180)) }
        let target = Self.area(polygon) * min(max(fraction, 0), 1)
        var low = polygon.map(\.y).min() ?? 0
        var high = polygon.map(\.y).max() ?? 0
        for _ in 0..<14 {
            let y = (low + high) / 2
            let clipped = Self.clip(polygon, normal: CGPoint(x: 0, y: 1), minimum: y)
            if Self.area(clipped) > target { low = y } else { high = y }
        }
        level = (low + high) / 2
        var xs: [Double] = []
        for i in polygon.indices {
            let a = polygon[i]
            let b = polygon[(i + 1) % polygon.count]
            if (a.y - level) * (b.y - level) <= 0, a.y != b.y {
                xs.append(a.x + (b.x - a.x) * (level - a.y) / (b.y - a.y))
            }
        }
        left = xs.min() ?? 0
        right = xs.max() ?? 0
    }
    static func area(_ points: [CGPoint]) -> Double {
        guard points.count > 2 else { return 0 }
        return abs(points.indices.reduce(0) { sum, i in
            let next = points[(i + 1) % points.count]
            return sum + points[i].x * next.y - next.x * points[i].y
        }) / 2
    }

    /// Clip against an inward half-plane; shared by the liquid plane and ice immersion.
    static func clip(_ polygon: [CGPoint], normal: CGPoint, minimum: Double) -> [CGPoint] {
        guard !polygon.isEmpty else { return [] }
        var result: [CGPoint] = []
        for i in polygon.indices {
            let a = polygon[i], b = polygon[(i + 1) % polygon.count]
            let da = a.x * normal.x + a.y * normal.y - minimum
            let db = b.x * normal.x + b.y * normal.y - minimum
            if da >= 0 { result.append(a) }
            if (da >= 0) != (db >= 0) {
                let t = da / (da - db)
                result.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
            }
        }
        return result
    }

    static func retained(polygon: [CGPoint], outlet: CGPoint, angle: Double) -> Double {
        let rotation = CGAffineTransform(rotationAngle: angle * .pi / 180)
        let rotated = polygon.map { $0.applying(rotation) }
        return area(clip(rotated, normal: CGPoint(x: 0, y: 1), minimum: outlet.applying(rotation).y)) / max(0.001, area(polygon))
    }

    static func spillAngle(polygon: [CGPoint], outlet: CGPoint, fraction: Double) -> Double {
        var low = 0.0, high = 115.0
        for _ in 0..<18 {
            let mid = (low + high) / 2
            if retained(polygon: polygon, outlet: outlet, angle: -mid) > fraction { low = mid } else { high = mid }
        }
        return (low + high) / 2
    }

}
