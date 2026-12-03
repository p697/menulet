package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import com.ziweiliu.xiaojiudan.core.VesselShape
import com.ziweiliu.xiaojiudan.ui.ink.Pen
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/**
 * Small prepared ingredients drawn in the same ink as the glass: pieces stay identifiable while
 * travelling, instead of disguising every non-liquid ingredient as a mint leaf or a bottle.
 */
internal class MixingIngredientPainter(val theme: MixTheme) {
    fun draw(ingredient: MixingStoryboard.Ingredient, size: Double, c: Gfx) {
        val id = ingredient.identity
        val fill = theme.illustrationPaper.mix(RGB(ingredient.color), 0.78).color
        val shape: Path
        if (id in scoops) {
            val scoop = path {
                move(Pt(-size, 3.0))
                curve(Pt(size, 3.0), Pt(-size * 1.2, -size * 1.4), Pt(size * 1.2, -size * 1.4))
                quad(Pt(-size, 3.0), Pt(0.0, size * 0.8))
                close()
            }
            c.fill(scoop, theme.illustrationPaper.mix(RGB("#EFE0B8"), 0.55).color)
            c.ink(scoop, theme.line, theme.inkSoft, 2340)
            val specks = theme.inkFaint.opacity(0.6)
            for (speck in scoopSpecks) c.fill(speck, specks)
            return
        }
        if (id in spices) {
            val spice: Path
            when (id) {
                "cinnamon" -> {
                    spice = roundedPath(Rct(-size * 0.27, -size, size * 0.54, size * 2), 2.0)
                    c.fill(spice, fill)
                    c.ink(spice, theme.line, theme.inkSoft, 2320)
                    val seam = Path()
                    seam.move(Pt(0.0, -size + 2))
                    seam.line(Pt(1.0, size - 1))
                    c.stroke(seam, theme.inkSoft.opacity(0.5), 0.6)
                    return
                }
                "clove" -> {
                    spice = path {
                        move(Pt(-3.0, -size * 0.4))
                        line(Pt(0.0, size))
                        line(Pt(3.0, -size * 0.4))
                        close()
                    }
                    c.fill(spice, fill)
                    c.fill(ellipsePath(Rct(-4.0, -size * 0.7, 8.0, 6.0)), fill)
                    return
                }
                "star_anise" -> spice = path {
                    for (i in 0 until 16) {
                        val angle = i * PI / 8
                        val radius = size * (if (i % 2 == 0) 1.0 else 0.32)
                        val point = Pt(cos(angle) * radius, sin(angle) * radius)
                        if (i == 0) move(point) else line(point)
                    }
                    close()
                }
                else -> spice = ellipsePath(Rct(-size * 0.45, -size * 0.5, size * 0.9, size))
            }
            c.fill(spice, fill)
            c.ink(spice, spicePen, theme.inkSoft, 2322)
            return
        }
        if (ingredient.vessel == VesselShape.leaf) {
            shape = path {
                move(Pt(0.0, size))
                curve(Pt(0.0, -size), Pt(-size * 0.95, size * 0.25), Pt(-size * 0.62, -size * 0.55))
                curve(Pt(0.0, size), Pt(size * 0.86, -size * 0.4), Pt(size * 0.65, size * 0.5))
            }
        } else if (id in sugars) {
            for (i in 0 until 8) {
                val x = (((i * 7) % 13) / 13.0 - 0.5) * size * 1.8
                val y = (((i * 11) % 17) / 17.0 - 0.5) * size
                val speck = roundedPath(Rct(x, y, 1.6, 1.4), 0.5)
                c.fill(speck, theme.shine.opacity(0.9))
                c.stroke(speck, theme.inkSoft.opacity(0.4), 0.4)
            }
            return
        } else if (id in citrus) {
            val wedge = path {
                move(Pt(-size, -size * 0.25))
                quad(Pt(size, -size * 0.25), Pt(0.0, size * 1.3))
                line(Pt(size * 0.05, -size * 0.6))
                close()
            }
            c.fill(wedge, fill)
            c.ink(wedge, wedgePen, theme.inkSoft, 2310)
            val flesh = wedge.applying(Affine.scale(0.77, 0.72))
            c.fill(flesh, theme.illustrationPaper.mix(RGB(ingredient.color), 0.30).color)
            for (x in listOf(-0.48, 0.1, 0.55)) {
                val segment = Path()
                segment.move(Pt(0.0, -size * 0.35))
                segment.line(Pt(x * size, size * 0.25))
                c.stroke(segment, theme.shine.opacity(0.9), 0.6)
            }
            return
        } else if (id == "cucumber") {
            shape = ellipsePath(Rct(-size, -size * 0.68, size * 2, size * 1.36))
            c.fill(shape, fill)
            c.ink(shape, theme.line, theme.inkSoft, 2310)
            val inner = ellipsePath(Rct(-size * 0.77, -size * 0.48, size * 1.54, size * 0.96))
            c.fill(inner, theme.illustrationPaper.mix(RGB(ingredient.color), 0.32).color)
            for (i in 0 until 6) {
                val a = i * PI / 3
                val line = Path()
                line.move(Pt.zero)
                line.line(Pt(cos(a) * size * 0.72, sin(a) * size * 0.45))
                c.stroke(line, theme.inkSoft.opacity(0.45), 0.5)
            }
            return
        } else if (ingredient.vessel == VesselShape.egg || id.contains("egg")) {
            val white = ellipsePath(Rct(-size * 1.4, -size * 0.8, size * 2.8, size * 1.6))
            c.fill(white, theme.shine.opacity(0.35))
            c.ink(white, theme.line, theme.inkFaint, 2350)
            if (!id.contains("white")) {
                val yolk = ellipsePath(Rct(-size * 0.62, -size * 0.55, size * 1.24, size * 1.1))
                c.fill(yolk, theme.illustrationPaper.mix(RGB("#E9B850"), 0.9).color)
                c.ink(yolk, theme.line, theme.inkSoft, 2351)
            }
            return
        } else {
            shape = roundedPath(Rct(-size * 0.75, -size * 0.65, size * 1.5, size * 1.3), size * 0.4)
        }
        c.fill(shape, fill)
        c.ink(shape, shapePen, theme.inkSoft, 2301)
        if (ingredient.vessel == VesselShape.leaf) {
            val vein = Path()
            vein.move(Pt(0.0, size * 0.8))
            vein.line(Pt(0.0, -size * 0.75))
            c.stroke(vein, theme.shine.opacity(0.45), 0.6)
        }
    }

    companion object {
        private val scoops = setOf("vanilla_ice_cream", "ice_cream", "lemon_sorbet")
        private val spices = setOf("cinnamon", "clove", "star_anise", "allspice", "cardamom", "black_pepper", "nutmeg")
        private val sugars = setOf("sugar", "salt", "vanilla_sugar", "brown_sugar")
        private val citrus = setOf("lemon", "lime", "orange")
        private val spicePen = Pen(width = 0.6f, wobble = 0.2f)
        private val wedgePen = Pen(width = 0.65f, wobble = 0.15f)
        private val shapePen = Pen(width = 0.6f, wobble = 0.3f)
        private val scoopSpecks = (0 until 5).map { i ->
            ellipsePath(Rct(((i * 7) % 13) - 6.0, ((i * 3) % 9) - 5.0, 1.0, 1.0))
        }
    }
}
