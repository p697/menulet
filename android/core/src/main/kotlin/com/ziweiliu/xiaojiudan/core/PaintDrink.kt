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

/**
 * What `scripts/android/cup_outlines.py` measured on a painted glass, in shares of its painted width: the middle and the width of its
 * foot, the colour of the drink in it, and in `rows` two letters for each of 48 rows from the top, where the glass begins and ends.
 * `grip` is half its rim, then in shares of its painted height how far down that lies, and the highest thing over the middle of the glass.
 */
@Serializable
data class CupShape(val axis: Double, val stance: Double, val color: String, val rows: String, val grip: List<Double> = emptyList())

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
    /** Its outline, for a page of drinks. */
    val shape: CupShape? = null,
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
        /** `Coast/pour.json`, and with it `cups.json`. */
        fun load(json: String, shapes: String? = null): Map<String, PaintCut> {
            val cuts = Catalog.json.decodeFromString(MapSerializer(String.serializer(), serializer()), json)
            val cups = shapes?.let { Catalog.json.decodeFromString(MapSerializer(String.serializer(), CupShape.serializer()), it) } ?: return cuts
            return cuts.mapValues { (id, cut) -> cut.copy(shape = cups[id]) }
        }
        internal val plain = PaintCut(50.0, 90.0, 10.0, 20.0, 80.0, listOf(listOf(20.0, 20.0, 50.0, .2), listOf(80.0, 20.0, 50.0, .2)))
    }
}

/** A drink as paint: what goes in, in which colour, and where it ends up in the glass (iOS `PaintDrink`). */
class PaintDrink private constructor(recipe: Recipe, catalog: Catalog, val cut: PaintCut, measured: PaintRest?) {
    /** `volume` is in millilitres, or a token amount for a leaf or a pinch. */
    data class Paint(val item: RecipeItem, val color: Pigment, val volume: Double, internal val flow: PourFlow) {
        /** Pours almost without colour, so it leaves a water mark. */
        val isClear get() = color.low > .82
    }

    /** The mark a paint leaves on the sheet, up to where the glass is once it is in. */
    data class Wash(val mark: Double, val color: Pigment, val strength: Double)
    /** A layer that keeps to itself: the last paint on top, or sunk to the bottom. */
    data class Band(val row: Double, val side: Double, val color: Pigment)

    val id: String = recipe.id
    val rest: PaintRest = measured ?: PaintRest.of(cut)
    internal val levels = rest.levels(cut)
    val paints: List<Paint> = recipe.items.filterNot { it.optional }.map {
        val ingredient = catalog[it.ingredient]
        Paint(it, Pigment.of(ingredient?.color ?: "#EBF2F2"), max(1.2, it.amount.millilitres ?: 0.0), PourFlow.of(it, ingredient?.kind))
    }
    private val total = paints.sumOf { it.volume }
    /** How full the glass is once each paint is in. */
    val marks: List<Double>
    /** Seconds each paint takes by hand. A dash is over quickly, but not before its name can be read. */
    val beats: List<Double>
    val washes: List<Wash>
    /** The colour the drink is known by: its shadow, and the light around it at night. */
    val signature: Pigment
    /** The colour its drop has on the card, half way up. */
    val drop: Pigment
    private val finished: Pigment
    val band: Band?
    /** What lies in the glass before the first bottle, and what goes on after the last. */
    val iceKind: Ice = recipe.ice
    val garnish: List<Garnish> = recipe.garnish.filterNot { it == Garnish.saltRim || it == Garnish.sugarRim }
    /** Whole lumps, where the finished picture has them. */
    internal val ice: List<PourIce> = rest.ice(recipe.ice, cut, levels)
    val hasIce get() = ice.isNotEmpty()
    /** Metal, wood or china: what is in it is seen only from above, and its own colour climbs with the drink instead. */
    val isOpaque get() = rest.isOpaque
    /** Whether a cup of metal or clay frosts over with it. */
    val isCold get() = iceKind != Ice.none && iceKind != Ice.hot
    internal val foams = recipe.look.foam && !rest.isOpaque
    internal val bubbles = recipe.look.bubbles && !rest.isOpaque
    /** The picture's own colours from the surface down, as what they take from the light. */
    internal val rowsTaken = rest.colours.map { PourGlass.depth(it, .92) }
    /** The bottom layer or the top one is not stirred in. */
    val isLayered: Boolean
    /** Which paints lie on top of the ones before. */
    val floats: List<Boolean>

    init {
        var filled = 0.0
        marks = paints.map { filled += it.volume; min(1.0, filled / total) }
        val whole = min(8.0, max(5.0, 3.5 + .8 * paints.size))
        beats = paints.map { max(.55, whole * it.volume / total) }
        // Water leaves little more than its edge.
        washes = paints.mapIndexed { i, paint -> Wash(marks[i], stain(paint), if (paint.isClear) .26 else 1.0) }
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
        val last = paints.size - 1; val part = paints[last].volume / total
        isLayered = band != null || paints[last].flow === PourFlow.syrup && part > .08 && paints.size > 1
        // Where every one of them is found in the picture at its own height, all of them are layers; else only the last.
        val rows = rest.colours; val tops = listOf(0.0) + marks
        val stacked = band != null && paints.indices.all {
            distance(paints[it].color, rows[((1 - (tops[it] + tops[it + 1]) / 2) * rows.size).toInt().coerceIn(0, rows.size - 1)]) < .8
        }
        floats = paints.indices.map { it > 0 && !paints[it].flow.drops && (stacked || it == last && (band?.side ?: 0.0) > 0) }
    }

    /** What is laid on top is let down gently. */
    internal fun flow(index: Int) = if (floats[index]) PourFlow.float else paints[index].flow
    /** The layer going in at this point, or the last one: the row it lies on, and its colour. */
    internal fun float(poured: Double): Pair<Double, Pigment>? {
        val i = index(poured)
        if (!floats[i]) return null
        return level(marks[i - 1]) to if (i == paints.size - 1) band?.color ?: paints[i].color else paints[i].color
    }

    /** How far the drink has come round to the picture of it. */
    fun finish(poured: Double) = PourGlass.ease(.35, 1.0, poured)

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
            if (isLayered && index == paints.size - 1) return@forEachIndexed
            val part = paint.volume * share(index, poured)
            val taken = PourGlass.takes(paint.color, part)
            r -= taken[0]; g -= taken[1]; b -= taken[2]
            sum += part
        }
        if (sum <= 0) return Pigment.white
        val mixed = Pigment(exp(r / sum), exp(g / sum), exp(b / sum))
        if (isLayered) return mixed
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
        fun of(recipe: Recipe, catalog: Catalog, cut: PaintCut? = null, rest: PaintRest? = null): PaintDrink? =
            if (recipe.items.all { it.optional }) null else PaintDrink(recipe, catalog, cut ?: PaintCut.plain, rest)

        /** Which stroke belongs to each line, leaving out what is optional. */
        fun positions(items: List<RecipeItem>, drink: PaintDrink): Map<Int, Int> {
            val poured = items.indices.filterNot { items[it].optional }
            return if (poured.size == drink.paints.size) poured.withIndex().associate { it.value to it.index } else emptyMap()
        }
    }
}
