package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.art.mixing.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Frame
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import kotlinx.coroutines.withContext
import kotlin.math.*

/** Preserve the accessible controls, sound score and single seekable timeline of the original demonstration. */
@Composable internal fun CoastPerformance(board: MixingStoryboard, time: () -> Double, modifier: Modifier) {
    val context = LocalContext.current.applicationContext
    val dark = LocalInk.current.paper.luminance() < .32f
    val film by produceState<FilmProjection?>(null, board) {
        value = withContext(CoastArt.worker) { FilmProjection.load(context, board) }
    }
    Canvas(modifier.aspectRatio(1.07f).clipToBounds().clearAndSetSemantics { }) {
        if (dark) drawRect(Brush.radialGradient(listOf(cream.copy(alpha = .62f), cream.copy(alpha = .32f),
            cream.copy(alpha = 0f)), center, size.minDimension * .494f))
        val scale = min(size.width / 476f, size.height / 611f)
        withTransform({
            translate(size.width / 2f - scale * 240f, size.height - scale * 479f)
            scale(scale, scale, Offset.Zero)
        }) { film?.draw(this, time()) }
    }
}

/**
 * Time is the only state. A scrub, pause or chapter jump reconstructs the exact frame from the ledger.
 * One shot is limited to 16 inputs, 48 beats, three garnishes, one tin and one glass. Materials, pigment
 * densities, depth tables and film layout are cached for the lifetime of this board.
 */
internal class FilmProjection private constructor(
    private val board: MixingStoryboard, private val p: GlassProfile, private val materials: StageMaterials,
    private val tin: FilmTin?, private val tools: FilmTools, private val bloom: Bloom,
) {
    private val drink = board.drink
    private val empty = IceCuts(p, Ice.none)
    private val ice = IceCuts(p, drink.ice)
    private val pigment = FilmPigment(board)
    private val hues = board.ingredients.map { artColor(it.color) }
    private val mint = board.ingredients.indexOfFirst { it.identity == "mint" }
    private val muddle = board.beats.indexOfFirst { it.action == Action.Muddle }
    private val garnish = drink.garnish.filterNot { it in BarCup.rims }.sortedBy { it == Garnish.mint }
    private val rims = drink.garnish.filter { it in BarCup.rims }
    private val stage = board.beats.map { beat ->
        when (beat.action) {
            is Action.Prep, Action.Rest -> Shot.Coffee
            Action.Strain -> Shot.Transfer
            Action.ReturnToMixing -> Shot.Return
            Action.Chill, Action.Garnish, Action.Rim, Action.Serve -> Shot.Glass
            else -> if (board.target(beat) == Destination.mixing) Shot.Tin else Shot.Glass
        }
    }
    private enum class Shot { Glass, Tin, Transfer, Return, Coffee }

    fun draw(scope: DrawScope, time: Double) = with(scope) {
        val frame = board.frame(time)
        val t = frame.progress.toFloat()
        val clock = time.toFloat()
        val beat = board.beats[frame.beat]
        val action = beat.action
        val scene = stage[frame.beat]
        if (scene == Shot.Coffee) return@with tools.coffee(this, clock)
        val serving = pigment.glass(frame)
        val mixing = pigment.glass(frame, true)
        val previous = stage.getOrNull(frame.beat - 1)
        val exchange = (time - board.start(frame.beat)).toFloat().during(0f, .37f)
        val offset = 640f * (1f - exchange)
        val iceNow = frame.servingIce > 0.0 && drink.ice != Ice.none
        val mintNow = if (mint >= 0 && (frame.additions[mint] > 0 || action is Action.Add && action.index == mint))
            board.ingredients[mint].pieceCount ?: 5 else 0
        val items = (if (frame.rimmed > 0.0) rims else emptyList()) +
            if (action == Action.Garnish) garnish.take(ceil(t * garnish.size).toInt())
            else if (frame.garnished > 0.0) garnish else emptyList()
        val cup = BarCup(p.glass, if (iceNow) drink.ice else Ice.none, garnish = items, garnishSides = drink.look.garnishSides,
            mintLeaves = mintNow, pressed = muddle >= 0 && muddle < frame.beat)
        val movement = BarFrame(time = clock, phase = t, flow = clock)
        val shot = when {
            action == Action.Ice && scene == Shot.Glass -> movement.copy(motion = Motion.AddIce)
            action == Action.Muddle -> movement.copy(motion = Motion.Muddle,
                aim = .5f - .5f * cos(t.during(.16f, .71f) * 6f * PI.toFloat()))
            action is Action.Add && action.index == mint -> movement.copy(motion = Motion.Drop, effect = "mintLeaves")
            action == Action.Rim -> movement.copy(motion = Motion.Drop, effect = rims.firstOrNull()?.name)
            action == Action.Garnish && garnish.isNotEmpty() -> {
                val index = floor(t * garnish.size).toInt().coerceAtMost(garnish.lastIndex)
                movement.copy(motion = Motion.Drop, effect = garnish[index].name, phase = t * garnish.size - index)
            }
            action == Action.Stir && scene == Shot.Glass -> movement.copy(motion = Motion.Stir, laps = smooth(t) * 3.6f)
            action == Action.Serve -> movement.copy(motion = Motion.Reveal)
            else -> movement
        }
        if (action == Action.Serve) bloom.draw(this, rgb(serving.base), rgb(serving.top), t)
        val glassX = when (scene) {
            Shot.Transfer -> if (previous == Shot.Glass) 0f else -640f * (1 - t.during(0f, .35f))
            Shot.Return -> 0f
            Shot.Glass -> if (previous == Shot.Tin) -offset else 0f
            else -> if (previous == Shot.Glass) offset - 640f else -640f
        }
        val tinX = when (scene) {
            Shot.Transfer -> if (previous == Shot.Glass) 640f * (1 - t.during(0f, .3f)) else 0f
            Shot.Return -> 0f
            Shot.Tin -> if (previous == Shot.Glass) offset else 0f
            else -> if (previous == Shot.Tin) 640f - offset else 640f
        }
        val returning = scene == Shot.Return
        val angle = if (returning) t.during(.10f, .41f) else 0f
        val shift = if (returning) 612f * t.during(.82f, 1f) else 0f
        if (abs(glassX) < 613f) withTransform({
            translate(glassX + shift + angle * 74f, (42f - p.rim) * angle)
            rotate(-118f * angle, Offset(240f, p.rim))
        }) {
            paintBarGlass(p, if (iceNow) ice else empty, materials, cup, serving, serving, shot,
                foam = drink.look.foam && frame.strained > .06)
            if (action == Action.Chill) drawPath(p.body, Color(0x4C9ECEDA), alpha = t.during(.06f,.54f))
            if (drink.look.foamRise > 0) materials.crown?.draw(this, p, pigment.head(frame),
                if (action == Action.Serve && drink.look.straw) t.during(.17f, .79f) else 0f, serving.fill.toFloat())
        }
        if (returning && t in .34f..0.86f) stream(Offset(283f, 107f), Offset(238f, 350f), rgb(mixing.top),
            clock, t.during(.79f, .86f), t.during(.34f, .42f), 8.2f)
        if (tin != null && tinX < 613f) translate(tinX, 0f) {
            tin.draw(this, p, board, frame, movement, mixing, serving, materials.frost)
        }
        val index = action.ingredient
        if (index != null && index != mint) {
            val inTin = scene == Shot.Tin
            tools.pour(this, board, frame, hues[index], if (inTin) 166f else p.rim,
                if (inTin) 381f - 146f * mixing.fill.toFloat() else if (iceNow) ice.impact(p.level(serving.fill.toFloat()))
                else p.level(serving.fill.toFloat()), clock)
        }
    }

    companion object {
        fun supports(board: MixingStoryboard): Boolean {
            val drink = board.drink
            if (board.ingredients.size !in 1..16 || board.beats.size !in 1..48 || board.duration > 3600 ||
                board.hasSidecar || board.ingredients.any { it.millilitres !in 0.0..700.0 } ||
                board.vessel !in listOf(Vessel.serving, Vessel.shaker, Vessel.mixingGlass) ||
                drink.look.colors.size !in 1..3 || drink.garnish.size > 3 || drink.garnish.any { it !in barGarnish } ||
                BarGlass.entries.none { it.glass == drink.glass } || drink.ice == Ice.sphere || drink.ice == Ice.hot) return false
            return board.beats.all { beat ->
                val a = beat.action
                if (a.ingredient?.let { it !in board.ingredients.indices } == true) return@all false
                when (a) {
                    Action.Prepare, is Action.Pour, is Action.Float, Action.Ice, Action.Stir, Action.Shake,
                    Action.Seal, Action.Unseal, Action.FitStrainer, Action.Strain, Action.Garnish, Action.Serve,
                    Action.Chill, Action.Rim, Action.DiscardIce, Action.ReturnToMixing -> true
                    is Action.Dose -> a.count in 1..12
                    is Action.Add -> board.ingredients[a.index].identity in setOf("mint", "lime") &&
                        board.target(beat) == Destination.serving
                    is Action.Prep -> a.technique == Technique.coffeeFilter
                    Action.Rest -> board.ingredients.any { it.identity == "espresso" }
                    Action.Muddle -> board.ingredients.any { it.identity == "mint" } && board.target(beat) == Destination.serving
                    else -> false
                }
            }
        }

        /** All image loading is off the UI thread. The LRU holds decoded originals and projected utensils. */
        fun load(context: Context, board: MixingStoryboard): FilmProjection? {
            if (!supports(board)) return null
            val glass = BarGlass.entries.first { it.glass == board.drink.glass }
            fun load(path: String) = CoastArt.load(context, path)
            val body = load("CoastBar/${glass}.webp") ?: return null
            val wash = load("CoastBar/${glass}-wash.webp") ?: return null
            val art = board.drink.garnish.associateWith { item -> CoastArt.garnishPath(item)?.let(::load) }
            val mint = board.ingredients.any { it.identity == "mint" }
            val coffee = board.ingredients.any { it.identity == "espresso" }
            val tools = FilmTools(board.ingredients.map { load("CoastBar/bottle${CoastArt.bottle(it.identity) ?: 14}.webp") },
                load("CoastBar/jigger.jpg"),
                if (coffee) load("Coast/tool-espresso.webp") else null,
                if (board.ingredients.any { it.identity == "lime" }) load("Coast/tool-wedge.webp") else null)
            val tin = if (board.usesMixingVessel) FilmTin.load(context, board.shaken) ?: return null else null
            val materials = StageMaterials(body, wash, load("Coast/i19.webp"), if (coffee) load("Coast/i18.webp") else null, art,
                if (mint) load("Coast/tool-mintLeaves.webp") else null, if (mint) load("Coast/tool-muddler.webp") else null,
                if (board.drink.look.foamRise > 0) load("CoastBar/foam.webp")?.let(::FizzHead) else null)
            return FilmProjection(board, GlassProfile(glass), materials, tin, tools, Bloom.shared)
        }
    }
}
