package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.core.Amount
import com.ziweiliu.xiaojiudan.core.DrinkLook
import com.ziweiliu.xiaojiudan.core.Garnish
import com.ziweiliu.xiaojiudan.core.Glassware
import com.ziweiliu.xiaojiudan.core.Ice
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.core.VesselShape
import com.ziweiliu.xiaojiudan.ui.ink.InkRandom
import kotlin.math.max
import kotlin.math.min

internal fun clamp(value: Double, low: Double, high: Double) = value.coerceIn(low, high)

internal typealias Vessel = PreparationProgram.Vessel
internal typealias Destination = PreparationProgram.Destination
internal typealias Technique = PreparationProgram.Technique

/** What the finished glass looks like (iOS `DrinkSpec`). */
internal data class DrinkSpec(
    val glass: Glassware, val look: DrinkLook, val ice: Ice, val garnish: List<Garnish>, val seed: Long,
    val pour: Double = 1.0, val layerWeights: List<Double>? = null,
) {
    constructor(recipe: Recipe) : this(recipe.glass, recipe.look, recipe.ice, recipe.garnish, InkRandom.hash(recipe.id))
}

/** A finite, seekable demonstration. Seconds describe the film, never the user's real preparation timer. */
internal class MixingStoryboard(
    val ingredients: List<Ingredient>,
    val beats: List<Beat>,
    val drink: DrinkSpec,
    shaken: Boolean,
    stages: List<Stage> = emptyList(),
    vessel: Vessel? = null,
) {
    data class Ingredient(
        val name: String, val measure: String, val vessel: VesselShape, val color: String, val millilitres: Double,
        val isSolid: Boolean = false, val identity: String = "", val pieceCount: Int? = null, val amount: Amount? = null,
    )

    sealed class Action {
        data object Prepare : Action()
        data class Pour(val index: Int, val portion: Double, val measured: Boolean) : Action()
        data class Add(val index: Int) : Action()
        data class Dose(val index: Int, val count: Int) : Action()
        data object FitStrainer : Action()
        data class Float(val index: Int) : Action()
        data class Rinse(val index: Int) : Action()
        data object Rim : Action()
        data object Blend : Action()
        data object Heat : Action()
        data object Whisk : Action()
        data object Roll : Action()
        data object Rest : Action()
        data object Chill : Action()
        data object ReturnToMixing : Action()
        data object DiscardIce : Action()
        data object Dump : Action()
        data class Decant(val vessel: Vessel) : Action()
        data class Prep(val technique: Technique) : Action()
        data object Ice : Action()
        data object Seal : Action()
        data object Shake : Action()
        data object Unseal : Action()
        data object Muddle : Action()
        data object Stir : Action()
        data object Strain : Action()
        data object Garnish : Action()
        data object Serve : Action()

        val ingredient: Int? get() = when (this) {
            is Pour -> index
            is Add -> index
            is Dose -> index
            is Float -> index
            is Rinse -> index
            else -> null
        }
    }

    data class Beat(
        val action: Action, val duration: Double,
        /** The corresponding, zero-based recipe step; preparation and presentation have none. */
        val step: Int?, val caption: String, val detail: String = "",
        val target: Destination? = null, val technique: Technique? = null,
        val quantity: Double = 1.0, val consumedIngredient: Int? = null,
    )

    /** `end` is exclusive except for the final stage, whose end is the film's duration. */
    data class Stage(val id: Int, val title: String, val start: Double, val end: Double)

    /** The same ingredient's millilitres in each vessel. Solids have zero in all four locations. */
    data class Liquid(
        val source: Double, val measure: Double, val mixing: Double, val serving: Double,
        val sidecar: Double = 0.0, val discarded: Double = 0.0,
    )

    data class Frame(
        val beat: Int, val progress: Double, val amounts: List<Double>, val liquids: List<Liquid>, val ice: Double,
        val sealed: Double, val strained: Double, val garnished: Double, val presented: Double,
        val additions: List<Double>, val mixingIce: Double, val servingIce: Double, val rimmed: Double,
    )

    val stages: List<Stage>
    val beatStarts: List<Double>
    val duration: Double = beats.sumOf { it.duration }
    val vessel: Vessel = vessel ?: if (shaken) Vessel.shaker else Vessel.serving
    val shaken get() = vessel == Vessel.shaker
    val usesMixingVessel get() = vessel != Vessel.serving
    val hasSidecar = beats.any { it.target == Destination.sidecar }
    fun target(beat: Beat): Destination = beat.target ?: if (usesMixingVessel) Destination.mixing else Destination.serving

    init {
        require(beats.isNotEmpty() && beats.all { it.duration.isFinite() && it.duration > 0 })
        require(ingredients.all { it.millilitres.isFinite() && it.millilitres >= 0 })
        this.stages = stages.ifEmpty { listOf(Stage(0, beats[0].caption, 0.0, duration)) }
        require(this.stages.first().start == 0.0 && this.stages.last().end == duration)
        require(this.stages.withIndex().all { (i, stage) ->
            stage.id == i && stage.start < stage.end && (i == 0 || this.stages[i - 1].end == stage.start)
        })
        var offset = 0.0
        beatStarts = beats.map { beat -> offset.also { offset += beat.duration } }
    }

    fun vessel(time: Double): Vessel {
        var current = vessel
        for (index in beats.indices) {
            if (start(index) + beats[index].duration > time) continue
            (beats[index].action as? Action.Decant)?.let { current = it.vessel }
        }
        return current
    }

    fun stage(time: Double): Int {
        val t = if (time.isFinite()) clamp(time, 0.0, duration) else 0.0
        return stages.firstOrNull { t < it.end }?.id ?: stages.last().id
    }

    fun start(beat: Int): Double = if (beat >= beats.size) duration else beatStarts[max(0, beat)]

    fun interval(step: Int): ClosedFloatingPointRange<Double>? {
        val first = beats.indexOfFirst { it.step == step }.takeIf { it >= 0 } ?: return null
        val last = beats.indexOfLast { it.step == step }
        // A closed excerpt stops just before the next beat, not on the next recipe step's opening frame.
        return start(first)..(start(last) + beats[last].duration - 0.000_001)
    }

    private val frames = object : LinkedHashMap<Double, Frame>(16, .75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Double, Frame>?) = size > 48
    }

    /**
     * Reconstructed from the beginning, so pausing, seeking and backgrounding can never pour twice. One drawn frame
     * asks for the same few instants many times; the sound score samples from a background thread.
     */
    fun frame(time: Double): Frame = synchronized(frames) { frames[time] } ?: computeFrame(time).also { synchronized(frames) { frames[time] = it } }

    private fun computeFrame(rawTime: Double): Frame {
        val time = if (rawTime.isFinite()) clamp(rawTime, 0.0, duration) else 0.0
        var elapsed = 0.0
        var index = beats.size - 1
        var progress = 1.0
        val liquids = ingredients.map { Liquid(it.millilitres, 0.0, 0.0, 0.0) }.toMutableList()
        var ice = 0.0
        var sealed = 0.0
        var strained = 0.0
        var garnished = 0.0
        var presented = 0.0
        var mixingIce = 0.0
        var servingIce = 0.0
        var rimmed = 0.0
        val additions = MutableList(ingredients.size) { 0.0 }
        for ((i, beat) in beats.withIndex()) {
            val remaining = time - elapsed
            val p = clamp(remaining / beat.duration, 0.0, 1.0)
            val eased = ease(p)
            val destination = target(beat)
            fun deliver(item: Int, portion: Double, measured: Boolean, window: ClosedFloatingPointRange<Double>? = null) {
                if (item !in liquids.indices || !portion.isFinite()) return
                val prior = liquids[item]
                val quantity = min(prior.source, ingredients[item].millilitres * clamp(portion, 0.0, 1.0))
                val withdrawn = quantity * transfer(p, window ?: if (measured) measuredFill else directPour)
                val delivered = quantity * transfer(p, window ?: if (measured) measuredEmpty else directPour)
                liquids[item] = Liquid(
                    prior.source - withdrawn, prior.measure + withdrawn - delivered,
                    prior.mixing + if (destination == Destination.mixing) delivered else 0.0,
                    prior.serving + if (destination == Destination.serving) delivered else 0.0,
                    prior.sidecar + if (destination == Destination.sidecar) delivered else 0.0,
                    prior.discarded,
                )
                additions[item] = min(1.0, additions[item] + portion * transfer(p, window ?: directPour))
            }
            beat.consumedIngredient?.takeIf { it in liquids.indices }?.let { item ->
                val prior = liquids[item]
                val used = prior.source * eased
                liquids[item] = prior.copy(source = prior.source - used, discarded = prior.discarded + used)
                additions[item] = eased
            }
            when (val action = beat.action) {
                is Action.Pour -> deliver(action.index, action.portion, action.measured)
                is Action.Dose -> {
                    val count = max(1, action.count)
                    val portion = 1.0 / count
                    for (drop in 0 until count) {
                        val arrival = 0.37 + drop * 0.48 / count
                        deliver(action.index, portion, false, arrival..(arrival + 0.045))
                    }
                }
                is Action.Float -> deliver(action.index, 1.0, false)
                is Action.Rinse -> if (action.index in liquids.indices) {
                    val prior = liquids[action.index]
                    val quantity = prior.source
                    val drawn = quantity * transfer(p, rinseFill)
                    val drained = quantity * transfer(p, rinseDrain)
                    liquids[action.index] = prior.copy(source = prior.source - drawn, serving = prior.serving + drawn - drained,
                        discarded = prior.discarded + drained)
                    additions[action.index] = transfer(p, rinseFill)
                }
                is Action.Add -> deliver(action.index, beat.quantity, false, 0.25..0.75)
                Action.Ice -> {
                    ice = eased
                    if (destination == Destination.mixing) mixingIce = min(1.0, mixingIce + eased * beat.quantity)
                    else servingIce = min(1.0, servingIce + eased * beat.quantity)
                }
                Action.DiscardIce -> mixingIce *= 1 - eased
                Action.Seal -> sealed = eased
                Action.Unseal -> sealed *= 1 - transfer(p, unsealLift)
                Action.Strain, Action.Dump -> {
                    strained = transfer(p, strainPour)
                    sealed = 0.0
                    for (k in liquids.indices) {
                        val prior = liquids[k]
                        val moved = prior.mixing * strained
                        liquids[k] = prior.copy(mixing = prior.mixing - moved, serving = prior.serving + moved)
                    }
                    if (action == Action.Dump) {
                        servingIce += mixingIce * strained
                        mixingIce *= 1 - strained
                    }
                }
                Action.ReturnToMixing -> for (k in liquids.indices) {
                    val prior = liquids[k]
                    val moved = prior.serving * transfer(p, strainPour)
                    liquids[k] = prior.copy(mixing = prior.mixing + moved, serving = prior.serving - moved)
                }
                Action.Rim -> rimmed = eased
                Action.Garnish -> garnished = eased
                Action.Serve -> presented = eased
                else -> Unit
            }
            if (time < elapsed + beat.duration || i == beats.size - 1) {
                index = i
                progress = p
                break
            }
            elapsed += beat.duration
        }
        val amounts = ingredients.zip(liquids).map { (ingredient, liquid) ->
            if (ingredient.millilitres > 0) (liquid.mixing + liquid.serving + liquid.sidecar + liquid.discarded) / ingredient.millilitres else 0.0
        }
        return Frame(index, progress, amounts, liquids, ice, sealed, strained, garnished, presented, additions, mixingIce, servingIce, rimmed)
    }

    companion object {
        /** Demonstration timing, including the lift and controlled finish (not the recipe's full shake time). */
        const val shakeDuration = 5.4
        /** The renderer uses these exact windows for both the visible stream and the vessel's pose. */
        val measuredFill = 0.22..0.43
        val measuredEmpty = 0.56..0.78
        val directPour = 0.30..0.78
        val unsealLift = 0.10..0.45
        val rinseFill = 0.18..0.32
        val rinseDrain = 0.75..0.85
        val strainPour = 0.38..0.80

        fun rollingPortion(progress: Double) = transfer(progress, 0.16..0.39) * (1 - transfer(progress, 0.66..0.89))
        fun transfer(progress: Double, window: ClosedFloatingPointRange<Double>) = ease(unit(progress, window.start, window.endInclusive))
        fun unit(value: Double, from: Double, to: Double) = clamp((value - from) / max(to - from, 0.0001), 0.0, 1.0)
        fun ease(value: Double): Double { val t = clamp(value, 0.0, 1.0); return t * t * (3 - 2 * t) }
    }
}
