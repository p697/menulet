package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import com.ziweiliu.xiaojiudan.ui.ink.InkGeometry
import com.ziweiliu.xiaojiudan.ui.ink.InkRandom
import com.ziweiliu.xiaojiudan.ui.ink.Pen

/**
 * Inks `paths` once, as the iOS painters' static `ink` helpers do: one random sequence across every contour of every
 * path, each contour stroked with the next seed.
 */
internal fun inkOnce(paths: List<Path>, pen: Pen, seed: Long): Path {
    val random = InkRandom(seed)
    val output = Path()
    for (path in paths) {
        for ((points, closed) in path.polylines()) {
            val next = random.next()
            InkGeometry.stroke(points.map { it.offset }, closed, pen, next)?.let { output.addPath(it) }
        }
    }
    return output
}

internal fun inkOnce(path: Path, pen: Pen, seed: Long): Path = inkOnce(listOf(path), pen, seed)

/**
 * The fixed bar in the illustration's own hand: the back-bar shelf on its brackets with the tool hooks under it, the
 * wooden counter, and the garnish dish. Its outlines never move, so they are inked once.
 */
internal class MixingStagePainter(val theme: MixTheme) {
    private val ceramic: Color
        get() = theme.illustrationPaper.mix(RGB("#FFFCED"), if (theme.isNight) 0.2 else 0.82).color

    /** The near lip overlaps food resting in the well, completing the shallow bowl's depth. */
    fun dishFront(context: Gfx) {
        context.fill(frontLip, ceramic)
        context.fill(if (theme.watercolor) watercolorFrontOutline else frontOutline, theme.ink.opacity(0.5))
    }

    fun draw(garnishDish: Boolean, context: Gfx) {
        val paper = theme.illustrationPaper
        val wood = paper.mix(RGB("#B98552"), if (theme.isNight) 0.7 else 0.85).color
        for ((printed, bounds) in printedWood) {
            context.fill(printed, wood)
            context.grain(printed, bounds, 0.5, theme.isNight)
        }
        context.fill(front, paper.mix(RGB("#B98552"), if (theme.isNight) 0.26 else 0.27).color)
        context.grain(front, frontBounds, 0.55, theme.isNight)
        context.fill(if (theme.watercolor) watercolorDetails else details, theme.ink.opacity(0.4))
        context.fill(if (theme.watercolor) watercolorOutlines else outlines, theme.ink)
        if (!garnishDish) return
        context.fill(dishShadow, theme.ink.opacity(0.12))
        context.fill(foot, ceramic)
        context.fill(if (theme.watercolor) watercolorFootOutline else footOutline, theme.ink.opacity(0.5))
        context.fill(dishSide, paper.mix(RGB("#BEB8A7"), 0.45).color)
        context.fill(if (theme.watercolor) watercolorSideOutline else sideOutline, theme.ink.opacity(0.65))
        context.fill(dish, ceramic)
        context.fill(well, paper.mix(RGB("#D7D1BD"), if (theme.isNight) 0.13 else 0.24).color)
        context.fill(if (theme.watercolor) watercolorDishOutline else dishOutline, theme.ink.opacity(0.8))
        context.fill(if (theme.watercolor) watercolorWellOutline else wellOutline, theme.ink.opacity(0.38))
    }

    // Built lazily: the stage geometry reads MixingStage and MixingGarnishDish, whose own statics read the painters.
    companion object {
        private val plank by lazy(LazyThreadSafetyMode.PUBLICATION) {
            roundedPath(Rct(MixingStage.bounds.minX - 2, MixingStage.shelf, MixingStage.bounds.width + 4, 7.0), 1.5)
        }
        private val brackets by lazy(LazyThreadSafetyMode.PUBLICATION) {
            listOf(-4.0, 364.0).map { x ->
                val toward = if (x < 180) 1.0 else -1.0
                val top = MixingStage.shelf + 7
                path {
                    move(Pt(x, top))
                    line(Pt(x, top + 18))
                    quad(Pt(x + toward * 17, top), Pt(x + toward * 4, top + 3))
                    close()
                }
            }
        }
        private val hooks by lazy(LazyThreadSafetyMode.PUBLICATION) {
            val hooks = Path()
            for (x in listOf(MixingStage.hooks.strainer, MixingStage.hooks.spoon, MixingStage.hooks.muddler)) {
                hooks.move(Pt(x, MixingStage.shelf + 7))
                hooks.line(Pt(x, MixingStage.hookY - 1.5))
                hooks.quad(Pt(x + 4, MixingStage.hookY - 3), Pt(x + 2, MixingStage.hookY + 1.5))
            }
            hooks
        }
        private val dish by lazy(LazyThreadSafetyMode.PUBLICATION) { ellipsePath(MixingGarnishDish.rim) }
        private val well by lazy(LazyThreadSafetyMode.PUBLICATION) { ellipsePath(MixingGarnishDish.well) }
        private val foot by lazy(LazyThreadSafetyMode.PUBLICATION) {
            roundedPath(Rct(MixingGarnishDish.center.x - 14, MixingStage.counter - 3.5, 28.0, 3.5), 1.7)
        }
        private val dishSide by lazy(LazyThreadSafetyMode.PUBLICATION) {
            val r = MixingGarnishDish.rim
            val c = MixingGarnishDish.center
            path {
                move(Pt(r.minX, c.y))
                curve(Pt(r.maxX, c.y), Pt(c.x - 22, c.y + 12), Pt(c.x + 22, c.y + 12))
                curve(Pt(r.minX, c.y), Pt(c.x + 27, c.y + 9.3), Pt(c.x - 27, c.y + 9.3))
                close()
            }
        }
        private val frontLip by lazy(LazyThreadSafetyMode.PUBLICATION) {
            val c = MixingGarnishDish.center
            path {
                move(Pt(c.x - 27, c.y))
                curve(Pt(c.x + 27, c.y), Pt(c.x - 27, c.y + 9.3), Pt(c.x + 27, c.y + 9.3))
                line(Pt(c.x + 22, c.y))
                curve(Pt(c.x - 22, c.y), Pt(c.x + 22, c.y + 5.3), Pt(c.x - 22, c.y + 5.3))
                close()
            }
        }
        private fun ink(path: Path, pen: Pen, seed: Long): Path = inkOnce(path, pen, seed)

        private val outlines by lazy(LazyThreadSafetyMode.PUBLICATION) { makeOutlines(Pens.regular) }
        private val watercolorOutlines by lazy(LazyThreadSafetyMode.PUBLICATION) { makeOutlines(Pens.nib) }
        private fun makeOutlines(pen: Pen): Path {
            val all = ink(plank, pen.scaled(0.95f), 3000)
            for ((i, bracket) in brackets.withIndex()) all.addPath(ink(bracket, pen.scaled(0.95f), 3001L + i))
            all.addPath(ink(hooks, pen.scaled(0.8f), 3004))
            val top = Path()
            top.move(Pt(MixingStage.bounds.minX - 2, MixingStage.counter))
            top.line(Pt(MixingStage.bounds.maxX + 2, MixingStage.counter + 0.4))
            all.addPath(ink(top, pen, 3010))
            return all
        }
        private val details by lazy(LazyThreadSafetyMode.PUBLICATION) { makeDetails(Pens.fine) }
        private val watercolorDetails by lazy(LazyThreadSafetyMode.PUBLICATION) { makeDetails(Pens.hairline) }
        private fun makeDetails(pen: Pen): Path {
            val grain = Path()
            grain.move(Pt(40.0, MixingStage.shelf + 3.6))
            grain.line(Pt(150.0, MixingStage.shelf + 3.3))
            grain.move(Pt(210.0, MixingStage.shelf + 3.8))
            grain.line(Pt(318.0, MixingStage.shelf + 3.5))
            grain.move(Pt(MixingStage.bounds.minX - 2, MixingStage.counter + 6))
            grain.line(Pt(MixingStage.bounds.maxX + 2, MixingStage.counter + 6.4))
            return ink(grain, pen, 3005)
        }
        private val dishOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(dish, Pens.fine, 3020) }
        private val watercolorDishOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(dish, Pens.hairline.scaled(1f), 3020) }
        private val wellOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(well, Pens.fine.scaled(0.65f), 3021) }
        private val watercolorWellOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(well, Pens.hairline.scaled(0.65f), 3021) }
        private val frontOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(frontLip, Pens.fine.scaled(0.75f), 3024) }
        private val watercolorFrontOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(frontLip, Pens.hairline.scaled(0.75f), 3024) }
        private val sideOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(dishSide, Pens.fine.scaled(0.8f), 3022) }
        private val watercolorSideOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(dishSide, Pens.hairline.scaled(0.8f), 3022) }
        private val footOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(foot, Pens.fine.scaled(0.7f), 3023) }
        private val watercolorFootOutline by lazy(LazyThreadSafetyMode.PUBLICATION) { ink(foot, Pens.hairline.scaled(0.7f), 3023) }

        // iOS builds these per frame; they never change, so they are built once here.
        private val printedWood by lazy(LazyThreadSafetyMode.PUBLICATION) {
            (listOf(plank) + brackets).map { shape ->
                val printed = shape.offsetBy(1.1, 0.9)
                printed to printed.boundingRect.insetBy(-3.0, -3.0)
            }
        }
        private val front by lazy(LazyThreadSafetyMode.PUBLICATION) {
            rectPath(Rct(MixingStage.bounds.minX - 2, MixingStage.counter, MixingStage.bounds.width + 4,
                MixingStage.bounds.maxY - MixingStage.counter + 6))
        }
        private val frontBounds by lazy(LazyThreadSafetyMode.PUBLICATION) { front.boundingRect }
        private val dishShadow by lazy(LazyThreadSafetyMode.PUBLICATION) {
            ellipsePath(Rct(MixingGarnishDish.center.x - 22, MixingStage.counter - 2, 44.0, 3.0))
        }
    }
}
