package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import com.ziweiliu.xiaojiudan.ui.ink.Pen
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin

/**
 * Vessel-specific construction around a shared physical mouth and base. Motion clips operate on
 * contact points; switching from a mixing glass to a blender does not fork the timeline engine.
 */
internal class MixingVesselPainter(val vessel: Vessel, val theme: MixTheme) {
    private val geometry = MixingVesselGeometry(vessel)
    // The geometry is fixed per vessel; iOS rebuilds these on every access.
    val polygon: List<Pt> by lazy(LazyThreadSafetyMode.NONE) { geometry.polygon }
    val body: Path by lazy(LazyThreadSafetyMode.NONE) { geometry.body }
    val interior: Path by lazy(LazyThreadSafetyMode.NONE) { geometry.interior }
    val outline: Path by lazy(LazyThreadSafetyMode.NONE) { geometry.outline }
    val mouthY: Double get() = geometry.mouthY
    val bottomY: Double get() = geometry.bottomY

    fun details(active: Double, time: Double, c: Gfx) {
        fun detailLine(p: Path, pen: Pen = detailPen) {
            c.ink(p, pen, theme.inkSoft, 2450)
        }
        c.ink(geometry.rim.path, if (theme.watercolor) Pens.nib else Pens.regular, theme.ink, 2450)
        if (vessel == Vessel.shaker || vessel == Vessel.mixingGlass || vessel == Vessel.pitcher) {
            val floor = Path()
            floor.move(Pt(-geometry.heelWidth + 1.8, geometry.heelY - 7))
            floor.quad(Pt(geometry.heelWidth - 1.8, geometry.heelY - 7), Pt(0.0, geometry.heelY + 2))
            c.ink(floor, floorPen, theme.inkSoft.opacity(0.5), 2451)
        }
        when (vessel) {
            Vessel.shaker -> c.stroke(innerLip, theme.inkSoft.opacity(0.45), 0.55)
            Vessel.mixingGlass -> {
                // Keep the mouth a single open ellipse; a separate folded lip looked like a loose ring.
                for (i in 0 until 5) {
                    c.ink(facets[i], facetPen, theme.inkFaint.opacity(0.55), 2455L + i)
                }
            }
            Vessel.blender -> {
                detailLine(blenderHandle, handlePen)
                if (active > 0) {
                    detailLine(blades)
                    for (i in 0 until 3) {
                        val start = (time * 600 + i * 80.0) * PI / 180
                        val end = (time * 600 + i * 80.0 + 220) * PI / 180
                        val vortex = path { arc(Pt.zero, (12 + i * 6).toDouble(), start, end, clockwise = false) }
                            .applying(Affine.scale(1.0, 0.24)).applying(Affine.translation(0.0, -12 - i * 14.0))
                        c.stroke(vortex, theme.shine.opacity(active * 0.7), 1.0)
                    }
                }
            }
            Vessel.saucepan -> {
                detailLine(saucepanHandle, saucepanPen)
                if (active > 0) {
                    steam(Pt(0.0, -40.0), active, time, c)
                }
            }
            Vessel.bowl -> detailLine(bowlLip)
            Vessel.pitcher -> detailLine(pitcherHandle, handlePen)
            else -> Unit
        }
    }

    /**
     * The front rim passes in front of an inserted spring. A light glass tint lets the lower
     * turns remain visible inside the bowl instead of looking bolted onto its outside.
     */
    fun strainerSeat(c: Gfx) {
        c.fill(geometry.frontRimBand(10.0), theme.shine.opacity(if (theme.isNight) 0.12 else 0.24))
        c.fill(geometry.frontRimBand(1.5), theme.paper)
        c.ink(geometry.frontRim, Pens.regular, theme.ink, 2450)
    }

    fun reflections(c: Gfx) {
        val glass = c.copy()
        glass.clip(body)
        val left = -geometry.halfWidth + 6
        val top = mouthY + 14
        val bottom = bottomY - 8
        val reflection = path {
            move(Pt(left, top))
            line(Pt(left + 2.6, top + 9))
            line(Pt(left + 8, bottom))
            line(Pt(left + 4.8, bottom - 7))
            close()
        }
        glass.fill(reflection, theme.shine.opacity(if (theme.isNight) 0.46 else 0.78))
        val glint = Path()
        glint.move(Pt(geometry.halfWidth - 6.5, top + 17))
        glint.line(Pt(geometry.halfWidth - 9.5, top + 47))
        glass.ink(glint, glintPen, theme.shine.opacity(0.65), 2453)
    }

    /** Stationary appliances are separate from their removable jar/pan. */
    fun appliance(active: Double, c: Gfx) {
        if (vessel == Vessel.blender) {
            c.fill(blenderBase, theme.paperShade)
            c.ink(blenderBase, theme.line, theme.inkSoft, 2460)
            c.fill(blenderButton, if (active > 0.01) theme.accent else theme.inkFaint)
            c.ink(blenderButton, theme.line, theme.inkSoft, 2461)
        } else if (vessel == Vessel.saucepan) {
            c.fill(stove, theme.paperShade)
            c.ink(stove, theme.line, theme.inkSoft, 2462)
            c.stroke(burner, theme.accent.opacity(active * 0.55), 2.0)
        }
    }

    fun steam(origin: Pt, amount: Double, time: Double, c: Gfx) {
        for (i in 0 until 4) {
            val t = (time * 0.45 + i * 0.25) % 1
            val x = origin.x + (i - 2) * 13.0
            val y = origin.y - t * 47
            val p = Path()
            p.move(Pt(x, y))
            p.curve(Pt(x + 3, y - 20), Pt(x - 7, y - 6), Pt(x + 10, y - 13))
            c.stroke(p, theme.inkFaint.opacity(amount * sin(t * PI) * 0.65), 1.2, StrokeCap.Round)
        }
    }

    companion object {
        private val detailPen = Pen(width = 0.8f, wobble = 0.3f)
        private val handlePen = Pen(width = 2f, wobble = 0.3f)
        private val saucepanPen = Pen(width = 1.8f, wobble = 0.3f)
        private val floorPen = Pen(width = 0.7f, wobble = 0.2f)
        private val facetPen = Pen(width = 0.55f, wobble = 0.12f)
        private val glintPen = Pen(width = 0.7f, wobble = 0.13f, taper = 3f, overshoot = 0f)

        private val innerLip = ellipsePath(Rct(-32.7, -87.7, 65.4, 5.4))
        private val facets = (0 until 5).map { i ->
            val x = (i - 2) * 10.0
            path {
                move(Pt(x, 10 + abs((i - 2).toDouble()) * 3))
                line(Pt(x * 0.86, 39 + (1 - abs((i - 2).toDouble()) / 2) * 3))
            }
        }
        private val blenderHandle = path {
            move(Pt(34, -63))
            curve(Pt(29, 1), Pt(65, -70), Pt(67, 6))
        }
        private val blades = path {
            move(Pt(-18, 11))
            line(Pt(18, 5))
            move(Pt(-18, 5))
            line(Pt(18, 11))
        }
        private val saucepanHandle = path {
            move(Pt(43, -19))
            line(Pt(92, -27))
            quad(Pt(94, -18), Pt(101, -24))
            line(Pt(42, -8))
        }
        private val bowlLip = path { ellipse(Rct(-48.0, -41.0, 96.0, 12.0)) }
        private val pitcherHandle = path {
            move(Pt(34, -65))
            curve(Pt(31, 28), Pt(76, -68), Pt(76, 31))
        }
        private val blenderBase = roundedPath(Rct(-35.0, 22.0, 70.0, 35.0), 7.0)
        private val blenderButton = ellipsePath(Rct(-5.0, 35.0, 10.0, 10.0))
        private val stove = roundedPath(Rct(-50.0, 51.0, 100.0, 11.0), 4.0)
        private val burner = ellipsePath(Rct(-30.0, 48.0, 60.0, 6.0))
    }
}
