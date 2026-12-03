package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingMotion.Pose
import kotlin.math.max

/**
 * The wrist passes the fill-dependent spill angle as flow begins, while the vessel is still
 * approaching the receiving glass. It never reaches a dry horizontal pose and waits there.
 */
internal object MixingVesselPour {
    const val turnStart = 0.14
    const val drainAngle = 116.0
    const val recoveryStart = 0.82
    const val strainerReturnStart = 0.86

    fun angle(phase: Double, spill: Double): Double {
        val onset = MixingStoryboard.strainPour.start
        val end = MixingStoryboard.strainPour.endInclusive
        val first = spill / (onset - turnStart)
        val second = (drainAngle - spill) / (end - onset)
        val tangent = 2 * first * second / max(0.001, first + second)
        return -(if (phase < onset)
            MixingMotionCurve.turn(phase, turnStart..onset, 0.0, spill, 0.0, tangent)
        else
            MixingMotionCurve.turn(phase, onset..end, spill, drainAngle, tangent, 0.0))
    }

    fun pose(phase: Double, spill: Double, rest: Pose, outlet: Pt, target: Pt): Pose {
        val lift = MixingMotionCurve.progress(phase, 0.0, turnStart)
        val raised = Pose(rest.x, rest.y + (215 - rest.y) * lift)
        val startLip = Pose(rest.x, 215.0).point(outlet)
        val turn = angle(phase, spill)
        val x = MixingMotionCurve.progress(phase, turnStart, MixingStoryboard.strainPour.start)
        val y = MixingMotionCurve.progress(phase, turnStart, 0.50)
        val lip = Pt(startLip.x + (target.x + 9 - startLip.x) * x, startLip.y + (target.y - 25 - startLip.y) * y)
        val offset = Pose(0.0, 0.0, rotation = turn).point(outlet)
        val pouring = Pose(lip.x - offset.x, lip.y - offset.y, rotation = turn)
        if (phase < turnStart) return raised
        if (phase <= recoveryStart) return pouring
        val u = MixingMotionCurve.progress(phase, recoveryStart, 1.0)
        val corner = Pt(rest.x, pouring.y - 8)
        val point = Choreography.bezier(pouring.point(), corner, corner, rest.point(), u)
        return Pose(point.x, point.y, rotation = turn * (1 - u))
    }
}
