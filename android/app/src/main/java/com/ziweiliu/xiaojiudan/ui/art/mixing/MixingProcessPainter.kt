package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import com.ziweiliu.xiaojiudan.ui.ink.Pen
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

/**
 * Small process props share the counter's ink and contact scale. Long kitchen waits are shown
 * explicitly as compressed time; they never masquerade as a three-second cooking instruction.
 */
internal class MixingProcessPainter(val theme: MixTheme) {
    private fun line(p: Path, c: Gfx) {
        c.ink(p, linePen, theme.inkSoft, 2520)
    }

    fun whisk(c: Gfx) {
        c.fill(whiskHandle, theme.paperShade)
        line(whiskHandle, c)
        for (loop in whiskLoops) line(loop, c)
    }

    fun fineStrainer(c: Gfx) {
        c.fill(fineMesh, theme.shine.opacity(0.12))
        line(fineMesh, c)
        for (wire in fineSpokes) line(wire, c)
        for (wire in fineRings) c.stroke(wire, theme.inkSoft.opacity(0.4), 0.4)
        line(fineHandle, c)
    }

    fun rimDish(point: Pt, progress: Double, c: Gfx) {
        val local = c.copy()
        local.translateBy(point.x, point.y)
        local.fill(rimDishShape, theme.paperShade.opacity(0.6))
        line(rimDishShape, local)
        val grains = theme.inkFaint.opacity(0.7)
        for (speck in rimSpecks) local.fill(speck, grains)
    }

    fun chill(center: Pt, progress: Double, warm: Boolean, c: Gfx) {
        val local = c.copy()
        local.opacity *= sin(progress * PI)
        if (warm) {
            for (i in 0 until 3) {
                val p = Path()
                p.move(Pt(center.x + (i - 1) * 12.0, center.y))
                p.quad(Pt(center.x + (i - 1) * 12.0 + 3, center.y - 24), Pt(center.x + (i - 1) * 12.0 - 7, center.y - 12))
                line(p, local)
            }
        } else {
            for (i in 0 until 4) {
                val x = center.x + (if (i % 2 == 0) -1.0 else 1.0) * 31
                val y = center.y + (i / 2) * 22.0
                val p = Path()
                p.move(Pt(x - 4, y))
                p.line(Pt(x + 4, y))
                p.move(Pt(x, y - 4))
                p.line(Pt(x, y + 4))
                line(p, local)
            }
        }
    }

    fun clock(point: Pt, progress: Double, c: Gfx) {
        val local = c.copy()
        local.translateBy(point.x, point.y)
        local.opacity *= min(1.0, progress * 7) * min(1.0, (1 - progress) * 7)
        local.fill(clockFace, theme.illustrationPaper.color)
        line(clockFace, local)
        val hands = Path()
        hands.move(Pt(-6, -6))
        hands.line(Pt.zero)
        hands.line(Pt(sin(progress * PI * 4) * 12, -cos(progress * PI * 4) * 12))
        line(hands, local)
        for (tick in clockTicks) local.fill(tick, theme.inkSoft)
    }

    fun preparation(technique: Technique, progress: Double, time: Double, c: Gfx) {
        val local = c.copy()
        local.translateBy(178.0, 188.0)
        local.opacity *= min(1.0, progress * 7) * min(1.0, (1 - progress) * 7)
        when (technique) {
            Technique.whipCream, Technique.whipEggWhite -> {
                val bowl = Path()
                bowl.move(Pt(-29, 15))
                bowl.quad(Pt(29, 15), Pt(0, 65))
                line(bowl, local)
                local.translateBy(sin(time * 18) * 7, 20.0)
                local.scaleBy(0.65, 0.65)
                whisk(local)
            }
            Technique.coffeeFilter, Technique.coffeeDrip -> {
                val top = roundedPath(Rct(-23.0, -8.0, 46.0, 30.0), 3.0)
                local.fill(top, theme.paperShade)
                line(top, local)
                val lip = Path()
                lip.move(Pt(-29, 23))
                lip.line(Pt(29, 23))
                line(lip, local)
                val dropY = 24 + (time * 40) % 25
                local.fill(ellipsePath(Rct(-1.5, dropY, 3.0, 5.0)), theme.illustrationPaper.mix(RGB("#613A25"), 0.8).color)
            }
            Technique.simmerSpices, Technique.warmMilk -> {
                val pot = Path()
                pot.roundedRect(Rct(-29.0, 3.0, 58.0, 33.0), 6.0)
                line(pot, local)
                MixingVesselPainter(Vessel.saucepan, theme).steam(Pt.zero, 1.0, time, local)
            }
            Technique.coolAndStrain, Technique.strainSolids -> {
                val mesh = Path()
                mesh.move(Pt(-30, 0))
                mesh.quad(Pt(30, 0), Pt(0, 32))
                mesh.close()
                line(mesh, local)
                for (i in 0 until 5) {
                    val p = Path()
                    p.move(Pt(-20 + i * 10.0, 0.0))
                    p.line(Pt(-13 + i * 6.0, 12.0))
                    line(p, local)
                }
            }
            Technique.cutFruit -> {
                val board = roundedPath(Rct(-50.0, 25.0, 100.0, 8.0), 4.0)
                local.fill(board, theme.illustrationPaper.mix(RGB("#B89467"), 0.4).color)
                line(board, local)
                for (i in 0 until 3) {
                    val fruit = ellipsePath(Rct(-22 + i * 14.0, 7.0, 17.0, 18.0))
                    local.fill(fruit, theme.illustrationPaper.mix(RGB("#ACBD66"), 0.75).color)
                    line(fruit, local)
                }
                val blade = Path()
                val drop = (1 - cos(progress * PI * 6)) * 8
                blade.move(Pt(-22.0, -12 + drop))
                blade.line(Pt(22.0, -4 + drop))
                blade.line(Pt(22.0, 9 + drop))
                blade.line(Pt(-22.0, 4 + drop))
                blade.close()
                local.fill(blade, theme.paperShade)
                line(blade, local)
                val handle = roundedPath(Rct(22.0, -4 + drop, 26.0, 9.0), 3.0)
                local.fill(handle, theme.inkSoft.opacity(0.75))
            }
            Technique.peel -> {
                val fruit = ellipsePath(Rct(-20.0, -8.0, 40.0, 44.0))
                local.fill(fruit, theme.illustrationPaper.mix(RGB("#DBBD55"), 0.72).color)
                line(fruit, local)
                val peel = Path()
                peel.move(Pt(17, 5))
                for (i in 0..45) {
                    val t = i / 45.0 * progress
                    peel.line(Pt(17 + sin(t * PI * 6) * 12, 5 + t * 66))
                }
                local.stroke(peel, theme.illustrationPaper.mix(RGB("#DDB74D"), 0.85).color, 5.0, StrokeCap.Round)
                line(peel, local)
                val blade = Path()
                blade.move(Pt(4, 5))
                blade.line(Pt(29, 5))
                line(blade, local)
            }
            Technique.clapHerb -> {
                val approach = sin(progress * PI)
                for (side in listOf(-1.0, 1.0)) {
                    val palm = local.copy()
                    palm.translateBy(side * (39 - approach * 22), 10.0)
                    palm.rotate(side * 90)
                    palm.fill(palmShape, theme.illustrationPaper.mix(RGB("#DBB294"), 0.58).color)
                    line(palmShape, palm)
                    for (crease in palmCreases) line(crease, palm)
                }
                val herb = ellipsePath(Rct(-6.0, -2.0, 12.0, 22.0))
                local.fill(herb, theme.illustrationPaper.mix(RGB("#6B934E"), 0.8).color)
                line(herb, local)
            }
            Technique.straw -> Unit // Inserted into the actual serving glass by the shared choreography.
            Technique.rinseTool -> {
                val jar = Path()
                jar.lines(listOf(Pt(-23, -15), Pt(-18, 31), Pt(18, 31), Pt(23, -15)))
                line(jar, local)
                for (i in 0 until 5) {
                    val y = (time * 45 + i * 7.0) % 43 - 15
                    local.fill(ellipsePath(Rct((i - 2) * 4.0, y, 1.7, 4.0)), theme.inkFaint)
                }
            }
            Technique.returnPulp -> {
                val mesh = local.copy()
                mesh.translateBy(-15.0, -5.0)
                mesh.rotate(progress * 65)
                fineStrainer(mesh)
                for (i in 0 until 5) {
                    val y = MixingStoryboard.ease(MixingStoryboard.unit(progress, i * 0.07, 0.6 + i * 0.07)) * 48
                    local.fill(ellipsePath(Rct((i - 2) * 5.0, y, 4.0, 3.0)), theme.illustrationPaper.mix(RGB("#A2B875"), 0.8).color)
                }
            }
            Technique.swirlGlass, Technique.discardMeltwater -> Unit // The full-size glass performs these clips in MixingMotion.
            Technique.taste -> {
                val spoon = Path()
                spoon.move(Pt(0.0, 30 - progress * 50))
                spoon.line(Pt(0.0, -25 - progress * 50))
                line(spoon, local)
                line(ellipsePath(Rct(-5.0, 24 - progress * 50, 10.0, 6.0)), local)
            }
            Technique.cool, Technique.refrigerate, Technique.simmer, Technique.soak, Technique.steep, Technique.chillGlass,
            Technique.warmGlass, Technique.doubleStrain, Technique.alongSpoon, Technique.swizzle, Technique.caramelize ->
                Unit // These modifiers are rendered by their owning action, never by a generic placeholder.
        }
    }

    companion object {
        private val linePen = Pen(width = 0.9f, wobble = 0.25f)

        private val whiskHandle = roundedPath(Rct(-4.0, -99.0, 8.0, 55.0), 3.0)
        private val whiskLoops = (0 until 4).map { i ->
            path {
                move(Pt(-2, -44))
                curve(Pt(2, -44), Pt(-22 + i * 5.0, 13.0), Pt(22 - i * 5.0, 13.0))
            }
        }
        private val fineMesh = path {
            move(Pt(-23, 0))
            quad(Pt(23, 0), Pt(0, 31))
            close()
        }
        private val fineSpokes = (-3..3).map { i ->
            val x = i * 5.0
            path {
                move(Pt(x, 0.0))
                line(Pt(x * 0.52, 12.0))
            }
        }
        private val fineRings = listOf(4.0, 8.0, 12.0).map { y ->
            path {
                move(Pt(-18 + y * 0.5, y))
                line(Pt(18 - y * 0.5, y))
            }
        }
        private val fineHandle = path {
            move(Pt(23, 0))
            line(Pt(60, -4))
            quad(Pt(60, 1), Pt(65, -1))
            line(Pt(23, 4))
        }
        private val rimDishShape = ellipsePath(Rct(-49.0, -6.0, 98.0, 12.0))
        private val rimSpecks = (0 until 55).map { i ->
            val angle = i * 2.4
            val r = 18 + (i % 5) * 5.0
            val p = Pt(cos(angle) * r, sin(angle) * r * 0.11)
            ellipsePath(Rct(p.x, p.y, 1.5, 1.0))
        }
        private val clockFace = ellipsePath(Rct(-17.0, -17.0, 34.0, 34.0))
        private val clockTicks = (0 until 12).map { i ->
            val a = i * PI / 6
            ellipsePath(Rct(sin(a) * 14 - 0.5, -cos(a) * 14 - 0.5, 1.0, 1.0))
        }
        private val palmShape = roundedPath(Rct(-15.0, -28.0, 30.0, 55.0), 13.0)
        private val palmCreases = (0 until 3).map { finger ->
            path {
                move(Pt(-9 + finger * 6.0, -20.0))
                line(Pt(-9 + finger * 6.0, -4.0))
            }
        }
    }
}
