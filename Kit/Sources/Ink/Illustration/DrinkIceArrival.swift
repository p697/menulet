import CoreGraphics
import Foundation

/// A deterministic entrance, separate from fill level: rigid ice falls, makes one soft contact,
/// then stays put. The finished illustration is exactly the original geometry at progress 1.
enum DrinkIceArrival {
    static let duration = 1.2
    struct Pose {
        let transform: CGAffineTransform
        let opacity: Double
    }
    static func smooth(_ t: Double) -> Double {
        let t = min(1, max(0, t))
        return t * t * t * (t * (t * 6 - 15) + 10)
    }
    static func liquid(_ progress: Double) -> Double { smooth((progress - 0.10) / 0.82) }

    static func pose(bounds: CGRect, index: Int, count: Int, rimY: CGFloat,
                     progress: Double, lift: CGFloat, crushed: Bool) -> Pose {
        guard progress < 1 else { return Pose(transform: .identity, opacity: 1) }
        let release = count > 1 ? 0.34 * Double(index) / Double(count - 1) : 0
        let start = rimY - bounds.height * 0.6 - 8
        let distance = max(8, bounds.midY + lift - start)
        let flight = max(0.18, min(0.42, sqrt(Double(distance) * 2 / 1500)))
        let elapsed = progress - release
        guard elapsed > 0 else { return Pose(transform: CGAffineTransform(translationX: 0, y: start - bounds.midY), opacity: 0) }
        let falling = min(1, elapsed / flight)
        let settling = min(1, max(0, (elapsed - flight) / 0.18))
        let impact = sin(settling * .pi) * (1 - settling) * (crushed ? 0.9 : 1.8)
        let y = (start - bounds.midY) * (1 - falling * falling) + lift * falling * falling - impact
        let direction = index % 2 == 0 ? -1.0 : 1.0
        let rotation = direction * ((crushed ? 0.20 : 0.12) * (1 - smooth(falling))
            + 0.035 * sin(settling * .pi * 2) * (1 - settling) * (1 - settling))
        let motion = CGAffineTransform(translationX: bounds.midX, y: bounds.midY + y)
            .rotated(by: rotation).translatedBy(x: -bounds.midX, y: -bounds.midY)
        return Pose(transform: motion, opacity: smooth(elapsed / 0.045))
    }
}
