package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import com.ziweiliu.xiaojiudan.core.Garnish
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/**
 * A shallow ceramic dish. Resting food is supported by its well, not by the glass-rim anchor
 * used at the other end of the animation. All dimensions are in the stage's design space.
 */
internal object MixingGarnishDish {
    val center = Pt(75.0, MixingStage.counter - 8)
    val rim = Rct(center.x - 27, center.y - 7, 54.0, 14.0)
    val well = Rct(center.x - 22, center.y - 4, 44.0, 8.0)

    fun holds(garnish: Garnish): Boolean = garnish != Garnish.saltRim && garnish != Garnish.sugarRim

    fun pickHalfWidth(geometry: MixGlass, progress: Double): Double {
        val full = geometry.rim.rx * 1.08
        val resting = min(full, 21.0)
        return resting + (full - resting) * lift(progress)
    }

    fun lift(progress: Double): Double = MixingStoryboard.ease(MixingStoryboard.unit(progress, 0.0, 0.35))

    /**
     * Long stems lie along the plate; cut fruit shows its face at the plate's viewing angle.
     * Round fruit on a pick keeps its volume. Unfold the same drawing smoothly during pickup.
     */
    fun presentation(garnish: Garnish, progress: Double): Affine {
        val remaining = 1 - lift(progress)
        val angle = when (garnish) {
            Garnish.rosemary, Garnish.cinnamon, Garnish.celery, Garnish.chili, Garnish.umbrella -> 75.0
            Garnish.lemonTwist, Garnish.limeTwist, Garnish.orangeTwist, Garnish.grapefruitTwist -> -70.0
            else -> 0.0
        }
        val depth = when (garnish) {
            Garnish.olive, Garnish.onion, Garnish.berries, Garnish.lychee, Garnish.grapes, Garnish.candiedGinger,
            Garnish.cherry, Garnish.passionFruit -> 1.0
            else -> 0.6
        }
        return Affine.scale(1.0, 1 - (1 - depth) * remaining).rotated(angle * remaining * PI / 180)
    }

    /**
     * Material extents relative to GarnishPainter's contact point, at a rim-level surface.
     * Stems may overhang their food; the lower edge of the food is the plate contact.
     */
    fun footprint(garnish: Garnish, geometry: MixGlass, onLeft: Boolean, progress: Double = 0.0): Rct {
        val rx = geometry.rim.rx
        val ry = geometry.rim.ry
        val s = min(max(rx * 0.4, 7.2), 12.5)
        val pick = pickHalfWidth(geometry, progress)
        val raw: Rct = when (garnish) {
            Garnish.lemonWheel, Garnish.limeWheel, Garnish.orangeWheel, Garnish.grapefruitSlice ->
                Rct(1 - s * 0.83, -s * 1.57, s * 1.66, s * 2)
            Garnish.cucumber -> Rct(1 - s * 0.8, -s * 1.6, s * 1.6, s * 2)
            Garnish.orangeSlice -> Rct(-s * 0.945, 1 - s * 1.05, s * 2.1, s * 1.05)
            Garnish.lemonWedge, Garnish.limeWedge ->
                // The hooked cut edge is tilted 45 degrees; its lowest end supports the slice.
                Rct(-s * 1.13, -s * 0.85 + ry * 0.55, s * 1.73, s * 1.97)
            Garnish.pineapple -> Rct(-s * 0.19, -s * 1.44 + ry * 0.55, s * 1.55, s * 1.92)
            Garnish.lemonTwist, Garnish.limeTwist, Garnish.orangeTwist, Garnish.grapefruitTwist ->
                Rct(-4.0, -5.0, 16.0, 28.0)
            Garnish.olive, Garnish.onion, Garnish.berries, Garnish.lychee, Garnish.grapes ->
                Rct(-pick, -5.0, pick * 2, 9.5)
            Garnish.candiedGinger -> Rct(-pick, -4.0, pick * 2, 8.0)
            Garnish.cherry -> Rct(-s * 0.65, -s * 1.75, s * 1.2, s * 1.98)
            Garnish.mint -> Rct(-12.0, -21.0, 26.0, 21.0)
            Garnish.basil, Garnish.coriander -> Rct(-5.0, -23.0, 19.0, 23.0)
            Garnish.rosemary -> Rct(-3.0, -25.0, 17.0, 25.0)
            Garnish.cinnamon -> Rct(-2.0, -24.0, 14.5, 24.0)
            Garnish.celery -> Rct(-13.0, -31.0, 17.0, 31.0)
            Garnish.chili -> Rct(-1.0, -28.0, 12.0, 32.0)
            Garnish.umbrella -> Rct(-25.0, -36.0, 35.0, 41.0)
            Garnish.strawberry -> Rct(-s * 0.48, -s * 1.4, s * 1.2, s * 1.64)
            Garnish.appleSlice -> Rct(-s * 0.75, -s * 1.25, s * 1.75, s * 1.25 + 2)
            Garnish.coffeeBeans -> Rct(-9.0, -3.0, 18.0, 6.0)
            Garnish.nutmeg -> Rct(-rx * 0.6 - 0.6, -2.0, rx * 1.2 + 1.2, 4.0)
            Garnish.flower -> Rct(-s * 0.58, -s * 0.36, s * 1.16, s * 0.72)
            Garnish.jasmine -> Rct(-rx * 0.4 - 4.2, -2.0, rx * 0.55 + 8.4, 6.2)
            Garnish.passionFruit -> Rct(-12.5, -9.5, 25.0, 17.0)
            Garnish.saltRim, Garnish.sugarRim -> Rct(0.0, 0.0, 0.0, 0.0)
        }
        var shape: Path = rectPath(raw)
        if (MixingGarnishGeometry.isTwist(garnish)) {
            shape = GarnishPainter.twistOutline(Pt.zero)
        } else if (garnish == Garnish.cinnamon || garnish == Garnish.celery) {
            val lean = if (garnish == Garnish.cinnamon) 10.5 else -7.5
            shape = path {
                move(Pt(-2.0, 0.0)); line(Pt(lean - 2, -24.0))
                line(Pt(lean + 2, -24.0)); line(Pt(2.0, 0.0)); close()
                if (garnish == Garnish.celery) ellipse(Rct(-13.0, -31.0, 12.0, 13.0))
            }
        } else if (garnish == Garnish.rosemary) {
            shape = path {
                move(Pt.zero); line(Pt(-2.0, -8.0))
                line(Pt(9.0, -25.0)); line(Pt(14.0, -19.0)); close()
            }
        }
        val mirrored = if (onLeft && garnish in listOf(Garnish.lemonWedge, Garnish.limeWedge, Garnish.pineapple))
            shape.applying(Affine.scale(-1.0, 1.0)) else shape
        val placed = mirrored.applying(presentation(garnish, progress))
        // CoreGraphics' `boundingBoxOfPath` excludes curve control points, Android's path bounds include them;
        // the curved outlines (the twist, the celery leaf) are measured from their sampled contour instead.
        return if (MixingGarnishGeometry.isTwist(garnish) || garnish == Garnish.celery) contourBounds(placed) else placed.boundingRect
    }

    private fun contourBounds(path: Path): Rct {
        val points = path.polylines(0.25).flatMap { it.first }
        if (points.isEmpty()) return path.boundingRect
        val minX = points.minOf { it.x }
        val maxX = points.maxOf { it.x }
        val minY = points.minOf { it.y }
        val maxY = points.maxOf { it.y }
        return Rct(minX, minY, maxX - minX, maxY - minY)
    }

    fun home(garnish: Garnish, index: Int, garnishes: List<Garnish>, geometry: MixGlass): MixingMotion.Pose {
        val contents = garnishes.indices.filter { holds(garnishes[it]) }
        val count = max(1, contents.size)
        val ordinal = contents.indexOf(index).takeIf { it >= 0 } ?: 0
        val destination = MixingGarnishGeometry.placement(garnish, index, garnishes, geometry, geometry.rim.center.y)
        val bounds = footprint(garnish, geometry, destination.x < geometry.rim.center.x)
        val slot = well.width / count
        val scale = min(0.86, (slot - 3) / max(1.0, bounds.width))
        val x = well.minX + slot * (ordinal + 0.5)
        // A slightly curved contact line follows the well rather than a floating grid.
        val y = center.y + 1.5 - ((x - center.x) / (well.width / 2)).pow(2) * 1.8
        return MixingMotion.Pose(x - bounds.midX * scale, y - bounds.maxY * scale, scale = scale)
    }
}
