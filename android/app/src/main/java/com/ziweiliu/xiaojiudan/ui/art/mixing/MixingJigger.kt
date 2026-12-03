package com.ziweiliu.xiaojiudan.ui.art.mixing

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * The upper measuring cup has its own capacity. Its initial fill sets the spill threshold;
 * a continuous wrist roll then drains it before one controlled return.
 */
internal object MixingJigger {
    /** Inside the upper cup of the illustration's jigger, its waist at the origin. */
    val interior = listOf(Pt(-10.4, -24.8), Pt(-2.8, -1.2), Pt(2.8, -1.2), Pt(10.4, -24.8))
    /** The foot of the lower cup, below the waist. */
    const val foot = 21.0
    fun capacity(storyboard: MixingStoryboard): Double =
        max(60.0, storyboard.beats.mapNotNull { beat ->
            val action = beat.action
            if (action is MixingStoryboard.Action.Pour && action.measured) {
                storyboard.ingredients[action.index].millilitres * action.portion
            } else null
        }.maxOrNull() ?: 60.0)
    const val drainAngle = 172.0
    val approach = 0.44..0.56
    const val turnStart = 0.46
    const val drainStart = 0.76
    const val recoveryStart = 0.82
    const val recoveryEnd = 1.0

    fun pourAngle(amount: Double, phase: Double): Double {
        val spillTime = MixingStoryboard.measuredEmpty.start
        // Use the initial fill, not a quantized changing volume, to set the spill waypoint.
        val spill = tilt(amount)
        val firstSlope = spill / (spillTime - turnStart)
        val lastSlope = (drainAngle - spill) / (drainStart - spillTime)
        val velocity = 2 * firstSlope * lastSlope / (firstSlope + lastSlope)
        val angle = if (phase < spillTime)
            MixingMotionCurve.turn(phase, turnStart..spillTime, 0.0, spill, 0.0, velocity)
        else
            MixingMotionCurve.turn(phase, spillTime..drainStart, spill, drainAngle, velocity, 0.0)
        return angle * (1 - MixingMotionCurve.progress(phase, recoveryStart, recoveryEnd))
    }

    /**
     * Smooth conservative support of the tool above the receiver. A hard maximum between
     * corners and a fixed clearance introduces a visible velocity kink halfway through a turn.
     */
    fun lipClearance(angle: Double, scale: Double): Double {
        val c = cos(angle * PI / 180)
        // The upright foot-to-lip span plus a small rim allowance bounds all corners.
        // A smooth positive cosine keeps descent monotonic through the final inversion.
        val support = 45.8 * (c + sqrt(c * c + 0.0001)) / 2 + 3
        val required = support * scale + 6
        val difference = required - 18
        return 18 + (difference + sqrt(difference * difference + 16)) / 2
    }

    /**
     * The steel hides the pool as the opening turns away. A downward-facing mouth
     * shows the outlet stream, not the entire liquid half-plane behind the metal.
     */
    fun surfaceVisibility(amount: Double, angle: Double): Double {
        val facing = 1 - MixingMotionCurve.progress(abs(angle), 55.0, 95.0)
        val remaining = MixingMotionCurve.progress(amount, 0.0, 0.08)
        return facing * remaining
    }

    fun tilt(remaining: Double): Double {
        var low = 0.0
        var high = 90.0
        repeat(14) {
            val mid = (low + high) / 2
            if (retained(mid) > max(0.0, min(0.94, remaining))) low = mid else high = mid
        }
        return (low + high) / 2
    }

    fun retained(angle: Double): Double {
        val transform = Affine.rotation(angle * PI / 180)
        val polygon = interior.map { it.applying(transform) }
        val level = MixingMotion.jiggerOutlet.applying(transform).y
        val clipped = mutableListOf<Pt>()
        for (i in polygon.indices) {
            val a = polygon[i]
            val b = polygon[(i + 1) % polygon.size]
            if (a.y >= level) clipped += a
            if ((a.y >= level) != (b.y >= level)) {
                val t = (level - a.y) / (b.y - a.y)
                clipped += Pt(a.x + (b.x - a.x) * t, level)
            }
        }
        fun area(points: List<Pt>): Double {
            if (points.size <= 2) return 0.0
            return abs(points.indices.fold(0.0) { sum, i ->
                val next = points[(i + 1) % points.size]
                sum + points[i].x * next.y - next.x * points[i].y
            }) / 2
        }
        return area(clipped) / area(polygon)
    }
}
