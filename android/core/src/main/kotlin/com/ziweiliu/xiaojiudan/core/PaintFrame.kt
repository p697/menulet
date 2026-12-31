package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * What the shader is told about one frame (iOS `PaintUniforms`). The order is written once here and once there. A shader may
 * only look a number up by an index it knows beforehand, so what it has to search travels in the picture of the water: the
 * colours of the finished drink and the shape of the surface lie in two rows below it.
 */
class PaintFrame {
    val a = FloatArray(COUNT)
    /** Per mark: from, to, strength, -; rgb, -. */
    val marks = FloatArray(MARKS * 8)
    /** Per drop: x, y, radius, flat; rgb, -. */
    val drops = FloatArray(DROPS * 8)
    /** Per piece: its box; across, up, turn, there. */
    val fruit = FloatArray(FRUIT * 8)
    /** Per lump: x, y, height, half; round, seed, rough, shown; three axes, each with an empty fourth. */
    val ice = FloatArray(LUMPS * 20)

    /** The water, four half floats to a cell, and the two rows below it. */
    var dyes = ShortArray(0); private set
    var wide = 0; private set
    var tall = 0; private set

    private var out = a
    private fun put(at: Int, vararg values: Double) { for (n in values.indices) out[at + n] = values[n].toFloat() }
    private fun put(at: Int, c: Pigment) { out[at] = c.r.toFloat(); out[at + 1] = c.g.toFloat(); out[at + 2] = c.b.toFloat() }

    /** `x` and `y` are the corner of the print, in the pixels of a page `width` by `height`; `scale` is how many of them there are to a pixel of the screen. */
    fun set(glass: PourGlass, pose: PaintMotion.Pose, width: Double, height: Double, x: Double, y: Double, side: Double, unit: Double, fade: Double, scale: Double) {
        val drink = glass.drink; val cut = drink.cut; val rest = drink.rest; val light = pose.light; val poured = glass.poured
        val level = glass.level; val row = level * 100; val end = cut.profile.last(); val finish = glass.finish; val water = glass.water
        out = a
        put(0, width, height, x, y, side, unit, fade, pose.time)
        put(8, level, cut.halfWidth(row) / 100, cut.roundness(row), cut.cx / 100, cut.foot / 100 - .012, poured, bloom(glass.gate), pose.tilt, scale)
        put(17, light.sun, light.reach, light.night, light.noon)
        put(21, light.sky)
        put(24, Pigment.white.mix(drink.mixture(max(poured, .01)).mix(drink.signature, finish), min(1.0, poured * 3)))
        put(27, pose.flood)
        put(28, drink.drop)
        // Paint still on the move blurs the likeness.
        val swirl = min(1.0, water.energy * 2.2)
        put(31, cut.middle(row) / 100, finish * (1 - .28 * swirl) * (if (glass.gate < 1) .94 else 1.0), cut.profile.first()[0] / 100, glass.loose)
        put(35, glass.foam, glass.fizz, glass.wash, glass.damp, min(1.0, poured / .006))
        put(40, rest.rim[0], rest.rim[1], rest.rim[2], rest.rim[3], if (rest.isOpaque) 1.0 else 0.0, if (rest.hasCrust) 1.0 else 0.0)
        val stream = glass.stream; val pieces = glass.fruit; val last = pieces.lastOrNull()
        put(46, last?.middle ?: stream.x, min(last?.low ?: level, level))
        put(48, end[2] / 100, end[0] / 100, end[1] / 100, end[1] / 100 * end[3])
        val lumps = if (glass.gate < 1 || glass.loose > 0) glass.ice.filter { it.isIn && it.shown > 0 }.sortedBy { it.z - it.y * rest.tilt }.takeLast(LUMPS) else emptyList()
        put(52, min(MARKS, drink.washes.size).toDouble(), lumps.size.toDouble(), min(FRUIT, pieces.size).toDouble(), min(DROPS, glass.drops.size).toDouble(), rest.tilt, cut.profile.maxOf { it[1] } / 100)
        put(58, stream.x, stream.top, stream.head, if (stream.isOn) .42 + .58 * stream.open else 0.0, stream.flow.width, stream.flow.thick)
        put(64, stream.sideX, stream.head - .002, stream.side1 + .004, if (stream.hasSide) 1.0 else 0.0)
        put(68, stream.color)
        put(71, water.x0, water.y0, water.cell * water.across, water.cell * water.down, water.wide.toDouble(), water.tall.toDouble())
        put(77, rest.surface)
        // How far its colour has climbed a cup nobody can see into, and whether that is the cold.
        put(80, if (rest.isOpaque) poured else 0.0, if (drink.isCold) 1.0 else 0.0)
        // Where the wall stands at the height of the full drink, as drawn: a little outside the room in it.
        val shoulder = cut.profile.first()[0]
        put(82, cut.halfWidth(shoulder) / 100 + .010, cut.middle(shoulder) / 100)

        out = marks
        for (n in 0 until min(MARKS, drink.washes.size)) {
            val wash = drink.washes[n]; val isLast = n == drink.washes.size - 1
            put(n * 8, if (n == 0) -.3 else drink.washes[n - 1].mark, if (isLast) 1.4 else wash.mark, wash.strength)
            put(n * 8 + 4, wash.color)
        }
        out = drops
        for (n in 0 until min(DROPS, glass.drops.size)) {
            val drop = glass.drops[n]
            put(n * 8, drop.x, drop.y, drop.r, 1 / (1 + min(1.6, abs(drop.vy) * .7)))
            put(n * 8 + 4, drop.color)
        }
        out = fruit
        for (n in 0 until min(FRUIT, pieces.size)) {
            val piece = pieces[n]
            put(n * 8, piece.box[0], piece.box[1], piece.box[2], piece.box[3], piece.across * glass.height(piece), piece.up, glass.angle(piece), piece.there)
        }
        out = ice
        val sa = rest.tilt; val ca = sqrt(1 - sa * sa)
        lumps.forEachIndexed { n, lump ->
            put(n * 20, lump.x, lump.y + lump.z * sa, lump.y, lump.half, lump.round, lump.seed, lump.rough, lump.shown)
            for (k in 0 until 3) {
                val vx = lump.axes[k * 3]; val vy = lump.axes[k * 3 + 1]; val vz = lump.axes[k * 3 + 2]
                put(n * 20 + 8 + k * 4, vx, vy * ca + vz * sa, vz * ca - vy * sa)
            }
        }
        pack(glass, rest)
    }

    private fun pack(glass: PourGlass, rest: PaintRest) {
        val water = glass.water; val ink = water.ink; val cells = water.wide * water.tall
        wide = water.wide; tall = water.tall + 2
        if (dyes.size != wide * tall * 4) dyes = ShortArray(wide * tall * 4) { ONE }
        for (n in 0 until cells) for (e in 0 until 3) dyes[n * 4 + e] = half(ink[n * 4 + e] / DEEP)
        rest.colours.forEachIndexed { n, c ->
            val at = (cells + n) * 4
            dyes[at] = half(c.r.toFloat()); dyes[at + 1] = half(c.g.toFloat()); dyes[at + 2] = half(c.b.toFloat())
        }
        for (n in 0 until 64) dyes[(cells + wide + n) * 4] = half((glass.wave[n] * WAVE + .5).toFloat())
    }

    companion object {
        const val COUNT = 84
        const val MARKS = 12
        const val DROPS = 16
        const val FRUIT = 4
        const val LUMPS = 16
        /** The most a cell can take from the light, and how steep the surface is written, so that both stay between 0 and 1. */
        const val DEEP = 8f
        const val WAVE = 20.0
        private val ONE = half(1f)

        /** The colour takes from the moment the last piece lands, fast at first and slower as it dries. */
        fun bloom(gate: Double) = if (gate <= 0) 0.0 else .12 + .88 * (1 - (1 - gate).pow(1.8))

        /** A number from 0 to 1 in sixteen bits. */
        internal fun half(v: Float): Short {
            val bits = v.coerceIn(0f, 1f).toRawBits()
            return if (bits < 0x38800000) 0 else ((bits + 0x1000 ushr 13) - 0x1C000).toShort()
        }
    }
}
