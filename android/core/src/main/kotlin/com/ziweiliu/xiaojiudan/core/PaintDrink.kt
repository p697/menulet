package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer
import kotlin.math.*

/** A colour as paint mixes it, each channel 0 to 1. */
data class Pigment(val r: Double, val g: Double, val b: Double) {
    fun mix(other: Pigment, t: Double) = Pigment(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    val low get() = minOf(r, g, b)
    val high get() = maxOf(r, g, b)
    /** 0xRRGGBB. */
    val rgb: Int get() {
        fun byte(v: Double) = (v.coerceIn(0.0, 1.0) * 255).roundToInt()
        return byte(r) shl 16 or (byte(g) shl 8) or byte(b)
    }

    companion object {
        val white = Pigment(1.0, 1.0, 1.0)
        fun of(hex: String): Pigment {
            val value = hex.removePrefix("#").toLongOrNull(16) ?: return white
            return Pigment((value shr 16 and 255) / 255.0, (value shr 8 and 255) / 255.0, (value and 255) / 255.0)
        }
    }
}

/** The same sequence as the brushes and washes on iOS, so a drink is laid out alike on both. */
class PaintRandom(private var state: ULong) {
    fun next(): Double {
        state = state * 6_364_136_223_846_793_005uL + 1_442_695_040_888_963_407uL
        return (state shr 40).toDouble() / (1 shl 24)
    }
}

/** What `scripts/animation/pour-masks/cut.py` measured on a print, in hundredths of its side. */
@Serializable
data class PaintCut(
    val cx: Double,
    val foot: Double,
    val top: Double,
    /** How far the drawing reaches to either side, garnish and handle included. */
    val left: Double,
    val right: Double,
    /** The room inside the wall from the surface down: row, half width, middle, and how round a surface looks there. */
    val profile: List<List<Double>>,
) {
    fun halfWidth(row: Double) = measure(1, row)
    fun middle(row: Double) = measure(2, row)
    fun roundness(row: Double) = measure(3, row)

    private fun measure(column: Int, row: Double): Double {
        for (i in 1 until profile.size) {
            val above = profile[i - 1]; val below = profile[i]
            if (row > below[0]) continue
            return above[column] + (below[column] - above[column]) * max(0.0, (row - above[0]) / max(below[0] - above[0], .001))
        }
        return profile.lastOrNull()?.get(column) ?: 0.0
    }

    /** Where the surface stands once a share of the drink is in: a martini fills fast at the point and slowly at the rim. */
    fun levels(steps: Int = 80): List<Double> {
        val first = profile.firstOrNull()?.get(0) ?: return listOf(.5, .5)
        val last = profile.last()[0]
        if (last <= first) return listOf(.5, .5)
        val rows = (0..steps).map { last - (last - first) * it / steps }
        val sum = DoubleArray(steps + 1)
        for (i in 1..steps) sum[i] = sum[i - 1] + max(.01, halfWidth(rows[i]).pow(2))
        var at = 0
        return (0..steps).map { step ->
            val share = sum[steps] * step / steps
            while (at < steps - 1 && sum[at + 1] < share) at++
            val part = (share - sum[at]) / (sum[at + 1] - sum[at])
            (rows[at] + (rows[at + 1] - rows[at]) * part.coerceIn(0.0, 1.0)) / 100
        }
    }

    companion object {
        /** `Coast/pour.json`. */
        fun load(json: String): Map<String, PaintCut> =
            Catalog.json.decodeFromString(MapSerializer(String.serializer(), serializer()), json)
        internal val plain = PaintCut(50.0, 90.0, 10.0, 20.0, 80.0, listOf(listOf(20.0, 20.0, 50.0, .2), listOf(80.0, 20.0, 50.0, .2)))
    }
}

/** A drink as paint: what goes in, in which colour, and where it ends up in the glass (iOS `PaintDrink`). */
class PaintDrink private constructor(recipe: Recipe, catalog: Catalog, val cut: PaintCut) {
    /** `volume` is in millilitres, or a token amount for a leaf or a pinch. */
    data class Paint(val item: RecipeItem, val color: Pigment, val volume: Double) {
        /** Pours almost without colour, so it leaves a water mark. */
        val isClear get() = color.low > .82
    }

    data class Wash(val x: Double, val y: Double, val radius: Double, val density: Double, val color: Pigment)
    /** A layer that keeps to itself: the last paint on top, or sunk to the bottom. */
    data class Band(val row: Double, val side: Double, val color: Pigment)

    val id: String = recipe.id
    val paints: List<Paint> = recipe.items.filterNot { it.optional }.map {
        Paint(it, Pigment.of(catalog[it.ingredient]?.color ?: "#EBF2F2"), max(1.2, it.amount.millilitres ?: 0.0))
    }
    private val total = paints.sumOf { it.volume }
    /** How full the glass is once each paint is in. */
    val marks: List<Double>
    /** Seconds each paint takes by hand. A dash is over quickly, but not before its name can be read. */
    val beats: List<Double>
    private val levels = cut.levels()
    val washes: List<Wash>
    /** The colour the drink is known by: its shadow, and the light around it at night. */
    val signature: Pigment
    /** The colour its drop has on the card, half way up. */
    val drop: Pigment
    private val finished: Pigment
    val band: Band?

    init {
        var filled = 0.0
        marks = paints.map { filled += it.volume; min(1.0, filled / total) }
        val whole = min(8.0, max(5.0, 3.5 + .8 * paints.size))
        beats = paints.map { max(.55, whole * it.volume / total) }
        washes = arrange()
        val look = recipe.look.colors.map(Pigment::of)
        signature = look.maxByOrNull { it.high - it.low } ?: Pigment.of("#E2C79A")
        drop = (look.firstOrNull() ?: signature).mix(look.lastOrNull() ?: signature, .4)
        finished = if (look.isEmpty()) Pigment(0.0, 0.0, 0.0) else
            Pigment(look.sumOf { it.r } / look.size, look.sumOf { it.g } / look.size, look.sumOf { it.b } / look.size)
        fun distance(a: Pigment, b: Pigment) = abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b)
        // A last splash is too little to lie as a layer of its own; the drink comes round to its picture as any other does.
        band = if (recipe.look.layered && paints.size > 1 && look.size > 1 && paints.last().volume / total > .06) {
            val last = paints.last(); val part = last.volume / total
            val floats = distance(last.color, look.last()) <= distance(last.color, look.first())
            Band(levels[((levels.size - 1) * (if (floats) 1 - part else part)).toInt()], if (floats) 1.0 else -1.0,
                if (floats) look.last() else look.first())
        } else null
    }

    /**
     * The largest wash leans out to one side, low or high as the drink has it; the rest gather around its edge and leave the
     * other side of the sheet bare. Every drink has its own arrangement, and always the same one.
     */
    private fun arrange(): List<Wash> {
        val bySize = paints.indices.sortedByDescending { paints[it].volume }
        val random = PaintRandom(id.fold(7uL) { seed, c -> seed * 31uL + c.code.toULong() })
        val side = if (random.next() < .5) -1.0 else 1.0
        val tilt = (random.next() - .5) * .9
        val way = if (random.next() < .5) -1.0 else 1.0
        val turns = doubleArrayOf(0.0, .95, -.85, 1.75, 2.5, -1.6)
        val jitter = paints.map { random.next() to random.next() }
        return paints.mapIndexed { index, paint ->
            val rank = bySize.indexOf(index); val part = sqrt(paint.volume / total)
            val angle = tilt + way * turns[rank % 6] + (jitter[index].first - .5) * .35
            val out = if (rank == 0) .30 else .27 + .07 * jitter[index].second
            if (rank < 3 && paint.volume / total >= .05)
                Wash(cut.cx / 100 + side * cos(angle) * out, .47 + sin(angle) * out * .78,
                    if (rank == 0) .09 + .15 * part else .035 + .14 * part, if (paint.isClear) -.8 else .85, stain(paint))
            else {
                // Three washes at most; a dash or a leaf is a splash further out, beside the glass and never on it.
                val lean = if (cos(angle) < 0) min(cos(angle), -.72) else max(cos(angle), .72)
                Wash(cut.cx / 100 + side * lean * .42, .44 + sin(angle) * .34,
                    if (paint.isClear) 0.0 else .004 + .005 * jitter[index].second, .8, stain(paint))
            }
        }
    }

    /** How far the drink has come round to the picture of it. One with a layer to come is itself before that goes in. */
    fun finish(poured: Double): Double {
        val whole = if (band == null) 1.0 else max(marks[marks.size - 2], .5)
        val t = ((poured / whole - .35) / .65).coerceIn(0.0, 1.0)
        return t * t * (3 - 2 * t)
    }

    fun level(poured: Double): Double {
        val at = poured.coerceIn(0.0, 1.0) * (levels.size - 1); val i = min(levels.size - 2, at.toInt())
        return levels[i] + (levels[i + 1] - levels[i]) * (at - i)
    }

    /** How high the surface stands, 0 at the bottom and 1 when full. */
    fun height(poured: Double): Double =
        if (levels.first() > levels.last()) (levels.first() - level(poured)) / (levels.first() - levels.last()) else poured

    /** The paint going in at this point. */
    fun index(poured: Double): Int = marks.indexOfFirst { poured < it - 1e-6 }.let { if (it < 0) marks.size - 1 else it }

    /** How much of paint `index` is in the glass. */
    fun share(index: Int, poured: Double): Double {
        if (index !in marks.indices) return 0.0
        val start = if (index == 0) 0.0 else marks[index - 1]
        return ((poured - start) / max(marks[index] - start, 1e-6)).coerceIn(0.0, 1.0)
    }

    /** What is in the glass so far, stirred, coming round to the finished drink as the last of it goes in. */
    fun mixture(poured: Double): Pigment {
        var r = 0.0; var g = 0.0; var b = 0.0; var sum = 0.0
        paints.forEachIndexed { index, paint ->
            if (band != null && index == paints.size - 1) return@forEachIndexed
            val part = paint.volume * share(index, poured)
            r += part * ln(max(paint.color.r, .02)); g += part * ln(max(paint.color.g, .02)); b += part * ln(max(paint.color.b, .02))
            sum += part
        }
        if (sum <= 0) return Pigment.white
        val mixed = Pigment(exp(r / sum), exp(g / sum), exp(b / sum))
        if (band != null) return mixed
        val t = ((poured - .4) / .6).coerceIn(0.0, 1.0)
        return mixed.mix(finished, t * t * (3 - 2 * t) * .75)
    }

    companion object {
        /**
         * What a paint leaves on the sheet. Thinned with water a black coffee is not grey but the warm brown it was all along,
         * and water itself dries to a cool edge.
         */
        internal fun stain(paint: Paint): Pigment {
            val c = paint.color
            if (paint.isClear) return Pigment(.70 * c.r, .80 * c.g, .82 * c.b)
            val depth = listOf(c.r, c.g, c.b).map { -ln(max(it, .02)) }; val mean = depth.sum() / 3
            val dark = ((mean - .9) / .9).coerceIn(0.0, 1.0)
            val grey = (1 - (depth.max() - depth.min()) / max(mean, .01) / .45).coerceIn(0.0, 1.0)
            val sepia = doubleArrayOf(.58, 1.04, 1.38)
            val brown = depth.mapIndexed { i, own ->
                val deep = max(.05, mean + (own - mean) * 1.5)
                exp(-(deep + (mean * sepia[i] - deep) * grey))
            }
            return Pigment(c.r * .9 + .1, c.g * .9 + .1, c.b * .9 + .1).mix(Pigment(brown[0], brown[1], brown[2]), dark)
        }

        /** `cut` is null for a drink with no print of its own, which still has its strokes. */
        fun of(recipe: Recipe, catalog: Catalog, cut: PaintCut? = null): PaintDrink? =
            if (recipe.items.all { it.optional }) null else PaintDrink(recipe, catalog, cut ?: PaintCut.plain)

        /** Which stroke belongs to each line, leaving out what is optional. */
        fun positions(items: List<RecipeItem>, drink: PaintDrink): Map<Int, Int> {
            val poured = items.indices.filterNot { items[it].optional }
            return if (poured.size == drink.paints.size) poured.withIndex().associate { it.value to it.index } else emptyMap()
        }
    }
}
