package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** A place on the page, in 1/1080 of its width. */
data class Spot(val x: Double, val y: Double)

/**
 * What 悬 is drawn with (iOS `PigmentMobile`): black wire, bent once and thinner towards its ends, and leaves of painted sheet metal.
 * Everything comes down to these four, so that a page looks the same on paper and while it is still waiting for it.
 */
sealed interface MobileMark {
    val color: Pigment
    /** A flat shape with a smooth edge. */
    class Blade(val outline: List<Spot>, override val color: Pigment) : MobileMark
    class Line(val from: Spot, val to: Spot, val weight: Double, override val color: Pigment, val alpha: Double = 1.0) : MobileMark
    class Dot(val at: Spot, val radius: Double, override val color: Pigment) : MobileMark
    /** The end of a wire, turned into an eye. */
    class Eye(val at: Spot, val radius: Double, val weight: Double, override val color: Pigment) : MobileMark
}

/** An arm of the mobile: one wire bent into a long bow, held somewhere along it. `lean` tips the bow where it is held: more than 0 lifts its right side. */
internal class MobileArm(val left: Spot, val pivot: Spot, val right: Spot, lean: Double = 0.0) {
    val line: List<Spot>
    init {
        val a = pivot.x - left.x; val b = right.x - pivot.x
        line = MobileWire.curve(left, Spot(left.x + a / 3, left.y + 2 * (pivot.y - left.y) / 3 + a / 3 * lean), Spot(pivot.x - a / 3, pivot.y + a / 3 * lean), pivot).dropLast(1) +
            MobileWire.curve(pivot, Spot(pivot.x + b / 3, pivot.y - b / 3 * lean), Spot(right.x - b / 3, right.y - 2 * (right.y - pivot.y) / 3 - b / 3 * lean), right)
    }
    /** The spot on the wire over `x`, for something to hang from. */
    fun at(x: Double): Spot {
        val i = line.indexOfFirst { it.x >= x }.let { if (it < 0) line.size - 1 else it }.coerceIn(1, line.size - 1); val a = line[i - 1]; val b = line[i]
        return Spot(x, a.y + (b.y - a.y) * ((x - a.x) / max(.001, b.x - a.x)).coerceIn(0.0, 1.0))
    }
}

/** A sheet-metal leaf, cut by hand. It grows from its stalk. */
internal enum class MobileLeaf(vararg val points: Double) {
    fin(.0, .0, .16, -.2, .4, -.38, .7, -.36, .92, -.35, 1.06, -.2, 1.0, -.04, .94, .12, .72, .08, .5, .15, .3, .21, .12, .13, .0, .0),
    petal(.0, .0, .16, -.08, .26, -.33, .56, -.36, .84, -.39, 1.08, -.14, 1.0, .08, .92, .29, .64, .31, .42, .24, .22, .17, .12, .06, .0, .0),
    pebble(.0, .0, .06, -.24, .14, -.53, .4, -.56, .68, -.59, 1.0, -.3, 1.02, .0, 1.04, .28, .8, .44, .55, .41, .3, .38, .12, .2, .0, .0);

    /** `long` from the stalk to the tip, pointing where `degrees` says, clockwise from the right. */
    fun outline(stalk: Spot, long: Double, degrees: Double, flipped: Boolean = false): List<Spot> {
        val turn = Math.toRadians(degrees); val c = cos(turn) * long; val s = sin(turn) * long
        val p = points.toList().chunked(2) { (x, y) -> val v = if (flipped) -y else y; Spot(stalk.x + x * c - v * s, stalk.y + x * s + v * c) }
        return (1 until p.size step 3).flatMap { MobileWire.curve(p[it - 1], p[it], p[it + 1], p[it + 2]).dropLast(1) }
    }
}

internal class MobileWire(private val ink: Pigment, private val onto: MutableList<MobileMark>) {
    /** `width` along the way, 0 to 1. */
    private fun bend(line: List<Spot>, width: (Double) -> Double) {
        val over = ArrayList<Spot>(line.size); val under = ArrayList<Spot>(line.size)
        line.forEachIndexed { i, p ->
            val a = line[max(0, i - 1)]; val b = line[min(line.size - 1, i + 1)]; val long = max(.001, hypot(b.x - a.x, b.y - a.y)); val half = width(i / (line.size - 1.0)) / 2
            over += Spot(p.x + (b.y - a.y) / long * half, p.y - (b.x - a.x) / long * half)
            under += Spot(p.x - (b.y - a.y) / long * half, p.y + (b.x - a.x) / long * half)
        }
        onto += MobileMark.Blade(over + under.asReversed(), ink)
    }

    fun arm(arm: MobileArm, weight: Double) { bend(arm.line) { weight * (1 - .5 * abs(it * 2 - 1)) }; ring(arm.left, weight); ring(arm.right, weight); knot(arm.pivot, weight) }
    /** Where a wire is held. */
    fun knot(at: Spot, weight: Double) { onto += MobileMark.Dot(at, weight * 1.15, ink) }
    /** One long bend from `a` to the stalk of a leaf. */
    fun limb(a: Spot, b: Spot, c: Spot, d: Spot, weight: Double) = bend(curve(a, b, c, d)) { weight * (1 - .45 * it) }
    fun thread(a: Spot, b: Spot, weight: Double = 2.6) { onto += MobileMark.Line(a, b, weight, ink) }
    fun ring(at: Spot, weight: Double) { val r = weight * .95; onto += MobileMark.Eye(Spot(at.x, at.y + r * .8), r, weight * .45, ink) }

    companion object {
        fun curve(a: Spot, b: Spot, c: Spot, d: Spot): List<Spot> = List(49) { i ->
            val t = i / 48.0; val u = 1 - t; val p = u * u * u; val q = 3 * u * u * t; val r = 3 * u * t * t; val s = t * t * t
            Spot(p * a.x + q * b.x + r * c.x + s * d.x, p * a.y + q * b.y + r * c.y + s * d.y)
        }
    }
}
