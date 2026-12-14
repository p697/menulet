package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.*
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Frame
import kotlin.math.*

/** The serving glass and the mixing vessel are independent until the score actually transfers liquid. */
internal class FilmTin private constructor(
    private val shaker: Shaker?, private val pitcher: StageMaterials?, private val strainer: ImageBitmap,
) {
    private val tall = GlassProfile(BarGlass.highball)
    private val empty = IceCuts(tall, Ice.none)
    private val ice = IceCuts(tall, Ice.cubes)
    fun draw(
        scope: DrawScope, glass: GlassProfile, board: MixingStoryboard, frame: Frame, f: BarFrame,
        mixing: BarPigment, serving: BarPigment, frost: ImageBitmap?,
    ) = with(scope) {
        val beat = board.beats[frame.beat]
        val t = frame.progress.toFloat()
        val action = beat.action
        val strain = action == Action.Strain
        val target = glass.level(serving.fill.toFloat())
        val color = rgb(if (mixing.fill < .01) serving.top else mixing.top)
        if (shaker != null) {
            val phase = when (action) {
                Action.Ice -> if (board.target(beat) == Destination.mixing) .125f * t else .63f
                Action.Seal -> .10f + .10f * t
                Action.Shake -> .20f + .34f * t
                Action.Unseal, Action.FitStrainer -> .54f + .09f * t
                Action.Strain -> when {
                    t < .38f -> .63f + .13f * t / .38f
                    t < .8f -> .76f + .14f * (t - .38f) / .42f
                    else -> .90f + .10f * (t - .80f) / .20f
                }
                Action.DiscardIce -> .1f * (1 - t)
                else -> if (frame.mixingIce > 0) .10f else 0f
            }
            val moving = f.copy(motion = Motion.Shake, phase = phase, laps = if (action == Action.Shake) 10f * smooth(t) else 0f)
            val volume = if (strain) frame.liquids.sumOf { it.mixing + it.serving } / 190 else mixing.fill
            shaker.draw(this, glass, moving, volume.toFloat(), color, if (frame.mixingIce > 0) frost else null,
                null, Color.Transparent, serving.fill.toFloat(), pouringAt = target)
        } else if (pitcher != null) {
            val iced = frame.mixingIce > 0.0
            val cup = BarCup(BarGlass.highball, if (iced) Ice.cubes else Ice.none)
            val movement = when {
                action == Action.Ice && board.target(beat) == Destination.mixing -> f.copy(motion = Motion.AddIce)
                action == Action.Stir -> f.copy(motion = Motion.Stir, laps = smooth(t) * 4.6f)
                else -> f
            }
            val lean = if (strain) t.during(.02f, .38f) else 0f
            val escape = if (strain) t.during(.86f, 1f) else 0f
            val rise = 166f + (glass.rim - 304f) * lean
            val start = Offset(240f + 83f * lean + 500f * escape, rise)
            if (strain && t in .34f..0.86f) {
                stream(start + Offset(-55f, 74f), Offset(243f, target), color,
                    f.time, t.during(.79f, .86f), t.during(.34f, .40f), 8.1f)
            }
            withTransform({
                translate(start.x, start.y)
                rotate(-106f * lean, Offset.Zero)
                scale(1.12f, .78f, Offset.Zero)
                translate(-240f, -tall.rim)
            }) {
                paintBarGlass(tall, if (iced) ice else empty, pitcher, cup, mixing, mixing, movement)
                if (strain || action == Action.FitStrainer) {
                    val lift = if (strain) 0f else 185f * (1f - t.during(0f, .86f))
                    translate(240f, tall.rim - lift) {
                        scale(.76f, .49f, Offset.Zero) { drawImage(strainer, Offset(-120f, -186f)) }
                    }
                }
            }
        }
    }
    companion object {
        fun load(context: Context, shake: Boolean): FilmTin? {
            fun load(name: String) = CoastArt.load(context, "CoastBar/" + name)
            val strainer = load("strainer.jpg") ?: return null
            return if (shake) FilmTin(Shaker(load("shaker.jpg") ?: return null, load("top.jpg") ?: return null, strainer),
                null, strainer)
            else FilmTin(null, StageMaterials(load("highball.webp") ?: return null, load("highball-wash.webp") ?: return null,
                CoastArt.load(context, "Coast/i19.webp"), null, emptyMap()), strainer)
        }
    }
}
