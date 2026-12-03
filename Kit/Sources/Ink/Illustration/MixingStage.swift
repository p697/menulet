import Catalog
import CoreGraphics
import Foundation

/// One physical stage shared by the choreography and renderer. Bottles stand on the back-bar shelf and the hanging
/// tools on its hooks; everything else stands on the counter. Nothing rests in mid-air.
enum MixingStage {
    /// Extra space belongs to the bar, not to a clipped tool or an outside gutter.
    static let bounds = CGRect(x: -20, y: 0, width: 400, height: 400)
    /// The counter's top edge, and the line the glasses' feet stand on just above it.
    static let counter = 365.0
    static let standing = 363.0
    /// The back-bar shelf's top edge.
    static let shelf = 120.0
    static let shelfScale = 0.92
    /// The foreground bottle is about 85 percent larger than its shelf projection.
    static let heldScale = 1.70
    /// Hooks under the shelf for the strainer, the bar spoon and the muddler.
    static let hookY = 143.0
    static let hooks = (strainer: 26.0, spoon: 72.0, muddler: 108.0)

    static let bucket = MixingMotion.Pose(20, 336, scale: 0.8)
    /// The scoop keeps its size in and out of the bucket; only the bucket's front wall hides its bowl.
    static let scoopScale = 0.75
    static let scoopRest = MixingMotion.Pose(24, 312, rotation: -16, scale: scoopScale)
    static let scoopDipped = MixingMotion.Pose(21, 321, rotation: -35, scale: scoopScale)
    static let scoopCleared = MixingMotion.Pose(95, 289, rotation: -12, scale: scoopScale)
    /// How far the rest of the bar recedes while the shaker or a rolling pair is worked.
    static let backgroundFade = 0.55
    /// The garnish dish, between the bucket and the serving glass.

    static let workingVessel = MixingMotion.Pose(252, standing - 53)
    static func servingX(usesMixingVessel: Bool) -> Double { usesMixingVessel ? 130 : 250 }
    static func jigger(usesMixingVessel: Bool, initialVessel: PreparationProgram.Vessel, sidecar: Bool) -> MixingMotion.Pose {
        let wide = initialVessel == .saucepan || initialVessel == .bowl
        let x = usesMixingVessel ? (sidecar ? 176.0 : (wide ? 184 : 187)) : 160
        return MixingMotion.Pose(x, standing - MixingJigger.foot * jiggerScale, scale: jiggerScale)
    }
    /// The jigger at the size it is used: a small cup beside the glasses, a third of a bottle's height.
    static let jiggerScale = 1.35
    static let sidecar = MixingMotion.Pose(212, standing, scale: 0.92)
    /// The shaker's tin stands mouth up at the right-hand end until it caps the glass.
    static let tin = MixingMotion.Pose(334, standing - MixingToolPainter.tinBase, rotation: 180)
    static let strainerRestScale = 0.87
    static let strainer = MixingMotion.Pose(hooks.strainer, hookY + MixingToolPainter.strainerHang * strainerRestScale,
                                            scale: strainerRestScale)

    /// A saucer of salt or sugar, set down where the glass stood while the glass is held over it.
    static func rimDish(below glass: MixingMotion.Pose) -> CGPoint { CGPoint(x: glass.x, y: counter - 3) }
    /// The bowl a rinse is poured off into, set down where the glass stood.
    static func rinseBowl(beside glass: MixingMotion.Pose) -> CGPoint { CGPoint(x: glass.x - 4, y: counter - 18) }

    static func iceInBucket(_ index: Int) -> CGPoint {
        bucket.point(CGPoint(x: Double(index % 3) * 13 - 13, y: -23 + Double(index % 2) * 8))
    }
}

/// A shared stir clock: the spoon, suspended ice and surface reflections follow one circulation.
/// Ease-in/out changes angular speed, while the final full revolutions return to a stable rest.
struct MixingStirring {
    let angle: Double
    let activity: Double

    init(phase: Double) {
        func span(_ a: Double, _ b: Double) -> Double {
            MixingStoryboard.ease(MixingStoryboard.unit(phase, from: a, to: b))
        }
        angle = span(0.22, 0.79) * .pi * 6
        activity = span(0.18, 0.25) * (1 - span(0.76, 0.86))
    }

    /// Projection of a horizontal orbit. Different layers travel together, with enough depth
    /// compression to read as circulation inside the vessel rather than side-to-side vibration.
    func offset(x: Double, radius: Double, layer: Int) -> (
        x: Double, y: Double, turn: Double, depth: Double
    ) {
        let phase = acos(min(1, max(-1, x / max(radius, 0.1)))) * (layer % 2 == 0 ? 1 : -1)
        let before = sin(phase)
        let depth = sin(phase + angle)
        return (
            (cos(phase + angle) * radius - x) * activity,
            (depth - before) * 3.2 * activity,
            sin(angle + phase) * 14 * activity,
            depth * activity
        )
    }
}
