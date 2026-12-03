import Catalog
import CoreGraphics
import Foundation

/// A real vessel hand-off: the old pot pours through a sieve, leaves the counter, and the
/// receiving jar settles onto its motor. The two silhouettes never morph into one another.
struct MixingVesselTransfer {
    typealias Pose = MixingMotion.Pose
    let destination: PreparationProgram.Vessel
    let source: Pose
    let receiver: Pose
    let filter: Pose
    let poured: Double
    let replacement: Double
    let streams: [MixingMotion.Stream]

    init?(storyboard: MixingStoryboard, time: Double) {
        let frame = storyboard.frame(at: time)
        guard case .decant(let destination) = storyboard.beats[frame.beat].action else { return nil }
        self.destination = destination
        let p = frame.progress
        func span(_ a: Double, _ b: Double) -> Double {
            MixingStoryboard.ease(MixingStoryboard.unit(p, from: a, to: b))
        }
        func blend(_ a: Pose, _ b: Pose, _ t: Double) -> Pose {
            Pose(
                a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, rotation: a.rotation + (b.rotation - a.rotation) * t,
                scale: a.scale + (b.scale - a.scale) * t, opacity: a.opacity + (b.opacity - a.opacity) * t)
        }
        let vessel = storyboard.vessel(at: time)
        let outlet = MixingVesselGeometry(vessel: vessel).outlet
        let offset = Pose(0, 0, rotation: -108).point(outlet)
        let tipped = Pose(150 - offset.x, 184 - offset.y, rotation: -108)
        let raised = blend(MixingStage.workingVessel, tipped, span(0.12, 0.30))
        source = blend(raised, Pose(450, 270, opacity: 0), span(0.73, 0.93))
        let entering = blend(Pose(150, 420, opacity: 0), Pose(150, 304), span(0, 0.12))
        receiver = blend(entering, MixingStage.workingVessel, span(0.83, 1))
        filter = Pose(150, 201, scale: 0.85, opacity: span(0.10, 0.24) * (1 - span(0.71, 0.83)))
        poured = span(0.32, 0.70)
        replacement = span(0.83, 1)
        let strength =
            MixingStoryboard.ease(MixingStoryboard.unit(p, from: 0.32, to: 0.37))
            * (1 - MixingStoryboard.ease(MixingStoryboard.unit(p, from: 0.65, to: 0.70)))
        streams =
            strength > 0
            ? [
                .init(
                    source: "shaker", target: "fineStrainer", from: source.point(outlet), to: filter.point(),
                    ingredient: nil, strength: strength, elapsed: (p - 0.32) * storyboard.beats[frame.beat].duration,
                    duration: 0.38 * storyboard.beats[frame.beat].duration),
                .init(
                    source: "fineStrainer", target: "decant.receiver", from: filter.point(CGPoint(x: 0, y: 15)),
                    to: receiver.point(CGPoint(x: 0, y: -75)), ingredient: nil, strength: strength * 0.8, elapsed: (p - 0.32) * storyboard.beats[frame.beat].duration,
                    duration: 0.38 * storyboard.beats[frame.beat].duration),
            ] : []
    }
}
