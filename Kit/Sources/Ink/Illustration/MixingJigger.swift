import CoreGraphics
import Foundation

/// The upper measuring cup has its own capacity. Its initial fill sets the spill threshold;
/// a continuous wrist roll then drains it before one controlled return.
enum MixingJigger {
    /// Inside the upper cup of the illustration's jigger, its waist at the origin.
    static let interior = [CGPoint(x: -10.4, y: -24.8), CGPoint(x: -2.8, y: -1.2),
                           CGPoint(x: 2.8, y: -1.2), CGPoint(x: 10.4, y: -24.8)]
    /// The foot of the lower cup, below the waist.
    static let foot = 21.0
    static func capacity(_ storyboard: MixingStoryboard) -> Double {
        max(60, storyboard.beats.compactMap { beat -> Double? in
            if case .pour(let index, let portion, true) = beat.action {
                return storyboard.ingredients[index].millilitres * portion
            }
            return nil
        }.max() ?? 60)
    }
    static let drainAngle = 172.0
    static let approach = 0.44...0.56
    static let turnStart = 0.46
    static let drainStart = 0.76
    static let recoveryStart = 0.82
    static let recoveryEnd = 1.0

    static func pourAngle(amount: Double, phase: Double) -> Double {
        let spillTime = MixingStoryboard.measuredEmpty.lowerBound
        // Use the initial fill, not a quantized changing volume, to set the spill waypoint.
        let spill = tilt(remaining: amount)
        let firstSlope = spill / (spillTime - turnStart)
        let lastSlope = (drainAngle - spill) / (drainStart - spillTime)
        let velocity = 2 * firstSlope * lastSlope / (firstSlope + lastSlope)
        let angle = phase < spillTime
            ? MixingMotionCurve.turn(phase, interval: turnStart...spillTime, from: 0, to: spill, startVelocity: 0, endVelocity: velocity)
            : MixingMotionCurve.turn(phase, interval: spillTime...drainStart, from: spill, to: drainAngle, startVelocity: velocity, endVelocity: 0)
        return angle * (1 - MixingMotionCurve.progress(phase, from: recoveryStart, to: recoveryEnd))
    }

    /// Smooth conservative support of the tool above the receiver. A hard maximum between
    /// corners and a fixed clearance introduces a visible velocity kink halfway through a turn.
    static func lipClearance(angle: Double, scale: Double) -> Double {
        let c = cos(angle * .pi / 180)
        // The upright foot-to-lip span plus a small rim allowance bounds all corners.
        // A smooth positive cosine keeps descent monotonic through the final inversion.
        let support = 45.8 * (c + sqrt(c * c + 0.0001)) / 2 + 3
        let required = support * scale + 6
        let difference = required - 18
        return 18 + (difference + sqrt(difference * difference + 16)) / 2
    }

    /// The steel hides the pool as the opening turns away. A downward-facing mouth
    /// shows the outlet stream, not the entire liquid half-plane behind the metal.
    static func surfaceVisibility(amount: Double, angle: Double) -> Double {
        let facing = 1 - MixingMotionCurve.progress(abs(angle), from: 55, to: 95)
        let remaining = MixingMotionCurve.progress(amount, from: 0, to: 0.08)
        return facing * remaining
    }

    static func tilt(remaining fraction: Double) -> Double {
        var low = 0.0, high = 90.0
        for _ in 0..<14 {
            let mid = (low + high) / 2
            if retained(at: mid) > max(0, min(0.94, fraction)) { low = mid } else { high = mid }
        }
        return (low + high) / 2
    }
    static func retained(at angle: Double) -> Double {
        let transform = CGAffineTransform(rotationAngle: angle * .pi / 180)
        let polygon = interior.map { $0.applying(transform) }
        let level = MixingMotion.jiggerOutlet.applying(transform).y
        var clipped: [CGPoint] = []
        for i in polygon.indices {
            let a = polygon[i], b = polygon[(i + 1) % polygon.count]
            if a.y >= level { clipped.append(a) }
            if (a.y >= level) != (b.y >= level) {
                let t = (level - a.y) / (b.y - a.y)
                clipped.append(CGPoint(x: a.x + (b.x - a.x) * t, y: level))
            }
        }
        func area(_ points: [CGPoint]) -> Double {
            guard points.count > 2 else { return 0 }
            return abs(points.indices.reduce(0) { sum, i in
                let next = points[(i + 1) % points.count]
                return sum + points[i].x * next.y - next.x * points[i].y
            }) / 2
        }
        return area(clipped) / area(polygon)
    }
}
