package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlin.math.*

/** What `scripts/animation/pour-rest/place.py` read off a print, in sides of it: where everything lies once the drink is made. */
@Serializable
data class PaintRest(
    /** The mouth of the glass: middle x, middle y, half width, half height. */
    val rim: List<Double>,
    /** Sixteen colours of the liquid alone, from its surface to the bottom, and the colour of the surface. */
    val rows: String, val lid: String,
    /** One line per cube: x, y, half its edge, and how it is turned (w, x, y, z). A ball has no turn. */
    @SerialName("ice") val lumps: List<List<Double>> = emptyList(),
    /** What is laid on last: left, top, right, bottom. */
    val fruit: List<List<Double>> = emptyList(),
    val opaque: Int = 0,
    val crust: Int = 0,
) {
    val isOpaque get() = opaque == 1
    /** Salt or sugar round the rim, which was there before the drink. */
    val hasCrust get() = crust == 1
    val colours: List<Pigment> get() = rows.chunked(6).filter { it.length == 6 }.map(Pigment::of)
    val surface get() = Pigment.of(lid)
    /** How far from above the glass is seen: 0 is from the side. */
    val tilt get() = (rim[3] / max(rim[2], .01)).coerceIn(.06, .30)

    /**
     * The height of the surface as the glass fills. One that hides its drink is as good as full of ice to begin with: the
     * surface comes into its mouth with the first drops and rises there.
     */
    fun levels(cut: PaintCut): List<Double> {
        val levels = cut.levels()
        if (!isOpaque) return levels
        val low = rim[1] + rim[3] * 1.7; val high = min(levels.last(), rim[1] + rim[3] * .45)
        return levels.indices.map { low + (high - low) * it / (levels.size - 1) }
    }

    /** The lowest a lump sinks: past the edge of a mouth it would be out of sight. */
    fun floor(cut: PaintCut): Double = if (isOpaque) rim[1] + rim[3] * 2.6 else cut.profile.last().let { it[0] / 100 + it[3] * it[1] / 100 * .25 }

    /** The lumps of this drink, each at its place in the finished picture. */
    fun ice(kind: Ice, cut: PaintCut, levels: List<Double>): List<PourIce> {
        val top = levels.last(); val floor = levels.first(); val ice = ArrayList<PourIce>()
        fun add(x: Double, y: Double, half: Double, turn: Turn, round: Double = .24, rough: Double = 0.0) {
            ice += PourIce(half, half * round, rough, x, y, 0.0, turn, ice.size)
        }
        val random = PaintRandom(5uL)
        fun any() = Turn(random.next() - .5, random.next() - .5, random.next() - .5, random.next() - .45)
        val wide = cut.halfWidth((top + (floor - top) * .3) * 100) / 100
        when (kind) {
            Ice.cubes, Ice.bigCube, Ice.sphere -> {
                for (lump in lumps) if (lump.size >= 7) add(lump[0], lump[1], lump[2], Turn(lump[4], lump[5], lump[6], lump[3]))
                    else add(lump[0], lump[1], lump[2], Turn.none, round = 1.0)
                // Metal and china do not show how it lies.
                if (ice.isEmpty()) for (k in 0 until 3) add(cut.cx / 100 + (k - 1) * wide * .5, top + wide * .10 * (k % 2), wide * .30, any())
            }
            Ice.crushed -> if (isOpaque) {
                // Heaped in the mouth, highest in the middle.
                val half = min(.042, rim[2] * .17)
                for (k in 0 until 16) {
                    val ring = if (k < 9) 1.0 else if (k < 15) .55 else 0.0; val angle = k * 2.4
                    add(rim[0] + cos(angle) * rim[2] * .72 * ring, rim[1] + rim[3] * (.75 + .5 * sin(angle)) * ring - half * (1 - ring) * 1.6, half * (.86 + .28 * random.next()), any(), round = .42, rough = 1.0)
                }
            } else {
                val deep = min(floor - top, wide * 2.3); val half = sqrt(2 * wide * deep * .66 / (16 * 4)).coerceIn(.018, .042)
                var y = top - half * .15; var line = 0
                while (ice.size < 16 && y < floor - half) {
                    val room = max(half, cut.halfWidth(y * 100) / 100 - half * 1.15); val count = max(1, (2 * room / (half * 2.15)).toInt() + 1); val shift = if (line % 2 == 0) 0.0 else .5
                    for (k in 0 until count) {
                        if (ice.size >= 16) break
                        val x = if (count == 1) 0.0 else -1 + 2 * (k + shift) / (count - .5)
                        add(cut.middle(y * 100) / 100 + x.coerceIn(-1.0, 1.0) * room, y + (random.next() - .5) * half * .5, half * (.86 + .28 * random.next()), any(), round = .42, rough = 1.0)
                    }
                    y += half * 1.75
                    line++
                }
            }
            else -> Unit
        }
        PourIce.arrange(ice, tilt) { cut.halfWidth(it * 100) / 100 }
        return ice
    }

    companion object {
        /** `Coast/rest.json`. */
        fun load(json: String): Map<String, PaintRest> =
            Catalog.json.decodeFromString(MapSerializer(String.serializer(), serializer()), json)

        /** A glass nobody has measured. */
        internal fun of(cut: PaintCut): PaintRest {
            val top = cut.profile.first()
            return PaintRest(listOf(top[2] / 100, cut.top / 100 + .03, top[1] / 100, top[1] * top[3] / 100), "E2C79A".repeat(16), "E2C79A")
        }
    }
}

/** How a bottle pours: how wide its stream is, how thick, whether what comes out sinks or rises, and with what force it lands. */
class PourFlow private constructor(
    val width: Double, val thick: Double, val weight: Double, val force: Double,
    /** Shaken or dropped in, not poured. */
    val drops: Boolean = false,
    val fizzes: Boolean = false,
) {
    companion object {
        val spirit = PourFlow(.0052, 0.0, -.25, 1.0)
        val liqueur = PourFlow(.0050, .35, .55, .8)
        val juice = PourFlow(.0082, .05, .28, 1.1)
        val syrup = PourFlow(.0030, 1.0, 1.7, .45)
        val soda = PourFlow(.0072, 0.0, .10, 1.25, fizzes = true)
        val dash = PourFlow(0.0, 0.0, .9, 1.0, drops = true)
        /** Let down over the back of a spoon, so that it stays on top. */
        val float = PourFlow(.0046, .25, -1.3, .16)

        fun of(item: RecipeItem, kind: IngredientKind?): PourFlow = when (item.amount.unit) {
            AmountUnit.dash, AmountUnit.drop, AmountUnit.pinch, AmountUnit.leaf, AmountUnit.sprig, AmountUnit.piece, AmountUnit.slice, AmountUnit.wedge, AmountUnit.cube -> dash
            else -> when (kind) {
                IngredientKind.liqueur -> liqueur
                IngredientKind.juice, IngredientKind.tea, IngredientKind.dairy, IngredientKind.fruit, IngredientKind.pantry, IngredientKind.herb -> juice
                IngredientKind.syrup -> syrup
                IngredientKind.soda -> soda
                IngredientKind.bitters -> dash
                else -> spirit
            }
        }
    }
}
