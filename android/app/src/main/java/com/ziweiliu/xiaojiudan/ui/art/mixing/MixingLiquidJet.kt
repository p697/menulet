package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import kotlin.math.PI
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * A small, seekable gravity jet: volume changes its width, acceleration narrows the falling
 * column, and a moving head/tail gives it an arrival and a clean break. No frame history is needed.
 */
internal class MixingLiquidJet(val stream: MixingMotion.Stream, val end: Pt, val viscosity: Double) {
    val flight: Double = min(0.14, max(0.045, sqrt(max(1.0, end.y - stream.from.y) / 900)))
    val head: Double = min(1.0, max(0.0, stream.elapsed / flight))
    val tail: Double = run {
        val remaining = stream.duration - stream.elapsed
        MixingStoryboard.ease(1 - max(0.0, remaining) / min(flight * 0.6, stream.duration * 0.1))
    }

    fun point(t: Double): Pt {
        val fall = if (stream.guided) t else 0.16 * t + 0.84 * t * t
        val quiver = sin(t * 15 - stream.elapsed * 22) * sin(t * PI) * (if (stream.guided) 0.0 else 0.35) / viscosity
        return Pt(stream.from.x + (end.x - stream.from.x) * t + quiver, stream.from.y + (end.y - stream.from.y) * fall)
    }

    fun radius(t: Double): Double {
        val source = if (stream.source == "jigger") 1.8 else (if (stream.source == "fineStrainer") 1.0 else 1.55)
        val narrowing = 1 / sqrt(1 + t * 1.6)
        val pulse = 1 + sin(t * 20 - stream.elapsed * 25) * 0.055
        return source * viscosity * sqrt(max(0.0, stream.strength)) * narrowing * pulse
    }

    val ribbon: Path by lazy(LazyThreadSafetyMode.NONE) {
        if (head <= tail) return@lazy Path()
        val samples = (0..20).map { tail + (head - tail) * it / 20 }
        path {
            for ((index, t) in samples.withIndex()) {
                val a = point(t)
                val next = point(min(1.0, t + 0.005))
                val prior = point(max(0.0, t - 0.005))
                val length = max(0.01, hypot(next.x - prior.x, next.y - prior.y))
                val r = radius(t)
                val edge = Pt(a.x - (next.y - prior.y) / length * r, a.y + (next.x - prior.x) / length * r)
                if (index == 0) move(edge) else line(edge)
            }
            for (t in samples.reversed()) {
                val a = point(t)
                val next = point(min(1.0, t + 0.005))
                val prior = point(max(0.0, t - 0.005))
                val length = max(0.01, hypot(next.x - prior.x, next.y - prior.y))
                val r = radius(t)
                line(Pt(a.x + (next.y - prior.y) / length * r, a.y - (next.x - prior.x) / length * r))
            }
            close()
        }
    }

    fun draw(theme: MixTheme, color: RGB, context: Gfx) {
        val path = ribbon
        context.fill(path, theme.illustrationPaper.mix(color, 0.76).color)
        context.stroke(path, theme.inkSoft.opacity(0.48 * stream.strength), 0.42)
        // Short travelling highlights read as moving liquid, without turning the stream into a rope.
        for (i in 0 until 2) {
            val phase = (stream.elapsed * 2.8 + i * 0.5) % 1
            val a = max(tail, phase)
            val b = min(head, phase + 0.20)
            if (b <= a) continue
            val shine = Path()
            for (n in 0..5) {
                val t = a + (b - a) * n / 5
                val pt = point(t)
                if (n == 0) shine.move(pt) else shine.line(pt)
            }
            context.stroke(shine, theme.shine.opacity(0.8 * stream.strength), 0.65, StrokeCap.Round)
        }
        // Surface tension gathers the last narrow section into a separated bead as the wrist closes.
        if (tail > 0 && tail < head) {
            val pt = point(max(0.0, tail - 0.07))
            val r = max(0.35, radius(tail) * 1.1)
            context.fill(ellipsePath(Rct(pt.x - r, pt.y - r * 1.6, r * 2, r * 3.2)), theme.illustrationPaper.mix(color, 0.80).color)
        }
    }

    fun impact(theme: MixTheme, color: RGB, context: Gfx) {
        if (head < 1) return
        val energy = stream.strength * min(1.0, max(0.15, (end.y - stream.from.y) / 65))
        val age = max(0.0, stream.elapsed - flight)
        // Incoming liquid briefly folds below the surface before blending into the drink.
        val depth = 9 + energy * 13
        val fold = Path()
        fold.move(Pt(end.x - 1.4, end.y))
        fold.curve(Pt(end.x + 4, end.y + depth), Pt(end.x - 4, end.y + depth * 0.45), Pt(end.x + 7, end.y + depth * 0.6))
        context.stroke(fold, theme.illustrationPaper.mix(color, 0.8).color.opacity(energy * 0.24), 3.0, StrokeCap.Round)
        for (i in 0 until 3) {
            val phase = (age * 2.6 + i / 3.0) % 1
            val radius = 2.5 + phase * 14
            val opacity = (1 - phase) * energy
            val ring = ellipsePath(Rct(end.x - radius, end.y - radius * 0.17, radius * 2, radius * 0.34))
            context.stroke(ring, theme.shine.opacity(opacity * 0.7), 0.75)
            context.stroke(ring, theme.inkSoft.opacity(opacity * 0.17), 0.35)
        }
        // Tiny entrained bubbles remain inside the receiver, not a decorative spray outside it.
        for (i in 0 until 3) {
            val phase = (age * 2.1 + i * 0.31) % 1
            val x = end.x + sin(i * 3.0 + age * 4) * (2 + phase * 4)
            val y = end.y + 2 + (1 - phase) * 7
            val r = 0.55 + phase * 0.45
            context.stroke(ellipsePath(Rct(x - r, y - r * 0.7, 2 * r, 1.4 * r)), theme.shine.opacity(energy * (1 - phase) * 0.6), 0.55)
        }
    }
}
