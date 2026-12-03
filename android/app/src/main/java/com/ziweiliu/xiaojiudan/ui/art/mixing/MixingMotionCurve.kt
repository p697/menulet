package com.ziweiliu.xiaojiudan.ui.art.mixing

import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/** Smooth timing shared by tools approaching the counter and wrist turns passing a spill point. */
internal object MixingMotionCurve {
    /** Zero velocity and acceleration at either end. */
    fun progress(phase: Double, from: Double, to: Double): Double {
        val t = MixingStoryboard.unit(phase, from, to)
        return min(1.0, max(0.0, t * t * t * (10 + t * (-15 + 6 * t))))
    }

    /**
     * Quintic Hermite segment. Shared endpoint velocities and zero endpoint accelerations
     * let adjacent turns meet without forcing an artificial pause at the spill threshold.
     */
    fun turn(
        phase: Double, interval: ClosedFloatingPointRange<Double>,
        from: Double, to: Double, startVelocity: Double, endVelocity: Double,
    ): Double {
        val h = interval.endInclusive - interval.start
        val t = MixingStoryboard.unit(phase, interval.start, interval.endInclusive)
        val d = to - from
        val a = startVelocity * h
        val b = endVelocity * h
        return from + a * t + (10 * d - 6 * a - 4 * b) * t.pow(3) +
            (-15 * d + 8 * a + 7 * b) * t.pow(4) + (6 * d - 3 * a - 3 * b) * t.pow(5)
    }
}
