package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingMotion.Pose
import kotlin.math.PI
import kotlin.math.acos
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * One physical stage shared by the choreography and renderer. Bottles stand on the back-bar shelf and the hanging
 * tools on its hooks; everything else stands on the counter. Nothing rests in mid-air.
 */
internal object MixingStage {
    /** Extra space belongs to the bar, not to a clipped tool or an outside gutter. */
    val bounds = Rct(-20.0, 0.0, 400.0, 400.0)
    /** The counter's top edge, and the line the glasses' feet stand on just above it. */
    const val counter = 365.0
    const val standing = 363.0
    /** The back-bar shelf's top edge. */
    const val shelf = 120.0
    const val shelfScale = 0.92
    /** The foreground bottle is about 85 percent larger than its shelf projection. */
    const val heldScale = 1.70
    /** Hooks under the shelf for the strainer, the bar spoon and the muddler. */
    const val hookY = 143.0
    data class Hooks(val strainer: Double, val spoon: Double, val muddler: Double)
    val hooks = Hooks(strainer = 26.0, spoon = 72.0, muddler = 108.0)

    val bucket = Pose(20.0, 336.0, scale = 0.8)
    /** The scoop keeps its size in and out of the bucket; only the bucket's front wall hides its bowl. */
    const val scoopScale = 0.75
    val scoopRest = Pose(24.0, 312.0, rotation = -16.0, scale = scoopScale)
    val scoopDipped = Pose(21.0, 321.0, rotation = -35.0, scale = scoopScale)
    val scoopCleared = Pose(95.0, 289.0, rotation = -12.0, scale = scoopScale)
    /** How far the rest of the bar recedes while the shaker or a rolling pair is worked. */
    const val backgroundFade = 0.55
    /// The garnish dish, between the bucket and the serving glass.

    val workingVessel = Pose(252.0, standing - 53)
    fun servingX(usesMixingVessel: Boolean): Double = if (usesMixingVessel) 130.0 else 250.0
    fun jigger(usesMixingVessel: Boolean, initialVessel: Vessel, sidecar: Boolean): Pose {
        val wide = initialVessel == Vessel.saucepan || initialVessel == Vessel.bowl
        val x = if (usesMixingVessel) (if (sidecar) 176.0 else (if (wide) 184.0 else 187.0)) else 160.0
        return Pose(x, standing - MixingJigger.foot * jiggerScale, scale = jiggerScale)
    }
    /** The jigger at the size it is used: a small cup beside the glasses, a third of a bottle's height. */
    const val jiggerScale = 1.35
    val sidecar = Pose(212.0, standing, scale = 0.92)
    /** The shaker's tin stands mouth up at the right-hand end until it caps the glass. */
    val tin: Pose by lazy { Pose(334.0, standing - MixingToolPainter.tinBase, rotation = 180.0) }
    const val strainerRestScale = 0.87
    val strainer: Pose by lazy { Pose(hooks.strainer, hookY + MixingToolPainter.strainerHang * strainerRestScale, scale = strainerRestScale) }

    /** A saucer of salt or sugar, set down where the glass stood while the glass is held over it. */
    fun rimDish(below: Pose): Pt = Pt(below.x, counter - 3)
    /** The bowl a rinse is poured off into, set down where the glass stood. */
    fun rinseBowl(beside: Pose): Pt = Pt(beside.x - 4, counter - 18)

    fun iceInBucket(index: Int): Pt = bucket.point(Pt((index % 3) * 13.0 - 13, -23 + (index % 2) * 8.0))
}

/**
 * A shared stir clock: the spoon, suspended ice and surface reflections follow one circulation.
 * Ease-in/out changes angular speed, while the final full revolutions return to a stable rest.
 */
internal class MixingStirring(phase: Double) {
    val angle: Double
    val activity: Double

    init {
        fun span(a: Double, b: Double): Double = MixingStoryboard.ease(MixingStoryboard.unit(phase, a, b))
        angle = span(0.22, 0.79) * PI * 6
        activity = span(0.18, 0.25) * (1 - span(0.76, 0.86))
    }

    data class Orbit(val x: Double, val y: Double, val turn: Double, val depth: Double)

    /**
     * Projection of a horizontal orbit. Different layers travel together, with enough depth
     * compression to read as circulation inside the vessel rather than side-to-side vibration.
     */
    fun offset(x: Double, radius: Double, layer: Int): Orbit {
        val phase = acos(min(1.0, max(-1.0, x / max(radius, 0.1)))) * (if (layer % 2 == 0) 1 else -1)
        val before = sin(phase)
        val depth = sin(phase + angle)
        return Orbit(
            (cos(phase + angle) * radius - x) * activity,
            (depth - before) * 3.2 * activity,
            sin(angle + phase) * 14 * activity,
            depth * activity,
        )
    }
}
