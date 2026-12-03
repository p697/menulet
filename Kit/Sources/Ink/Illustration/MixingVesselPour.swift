import CoreGraphics
import Foundation

/// The wrist passes the fill-dependent spill angle as flow begins, while the vessel is still
/// approaching the receiving glass. It never reaches a dry horizontal pose and waits there.
enum MixingVesselPour {
    static let turnStart = 0.14
    static let drainAngle = 116.0
    static let recoveryStart = 0.82
    static let strainerReturnStart = 0.86

    static func angle(phase: Double, spill: Double) -> Double {
        let onset = MixingStoryboard.strainPour.lowerBound, end = MixingStoryboard.strainPour.upperBound
        let first = spill / (onset - turnStart), second = (drainAngle - spill) / (end - onset)
        let tangent = 2 * first * second / max(0.001, first + second)
        return -(phase < onset
            ? MixingMotionCurve.turn(phase, interval: turnStart...onset, from: 0, to: spill, startVelocity: 0, endVelocity: tangent)
            : MixingMotionCurve.turn(phase, interval: onset...end, from: spill, to: drainAngle, startVelocity: tangent, endVelocity: 0))
    }

    static func pose(phase: Double, spill: Double, rest: MixingMotion.Pose,
                     outlet: CGPoint, target: CGPoint) -> MixingMotion.Pose {
        typealias Pose = MixingMotion.Pose
        let lift = MixingMotionCurve.progress(phase, from: 0, to: turnStart)
        let raised = Pose(rest.x, rest.y + (215 - rest.y) * lift)
        let startLip = Pose(rest.x, 215).point(outlet)
        let turn = angle(phase: phase, spill: spill)
        let x = MixingMotionCurve.progress(phase, from: turnStart, to: MixingStoryboard.strainPour.lowerBound)
        let y = MixingMotionCurve.progress(phase, from: turnStart, to: 0.50)
        let lip = CGPoint(x: startLip.x + (target.x + 9 - startLip.x) * x,
                          y: startLip.y + (target.y - 25 - startLip.y) * y)
        let offset = Pose(0, 0, rotation: turn).point(outlet)
        let pouring = Pose(lip.x - offset.x, lip.y - offset.y, rotation: turn)
        if phase < turnStart { return raised }
        guard phase > recoveryStart else { return pouring }
        let u = MixingMotionCurve.progress(phase, from: recoveryStart, to: 1)
        let corner = CGPoint(x: rest.x, y: pouring.y - 8)
        let point = Choreography.bezier(pouring.point(), corner, corner, rest.point(), u)
        return Pose(point.x, point.y, rotation: turn * (1 - u))
    }
}
