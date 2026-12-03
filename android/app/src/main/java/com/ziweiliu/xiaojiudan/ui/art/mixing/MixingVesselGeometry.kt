package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/**
 * Visible contour and liquid interior are different paths. As in GlassGeometry, the rim
 * is an ellipse, the floor is a shallow curve, and no closing chord is ever inked across the mouth.
 */
internal data class MixingVesselGeometry(val vessel: Vessel) {
    val mouthY: Double get() =
        if (vessel == Vessel.saucepan || vessel == Vessel.bowl) -35.0 else (if (vessel == Vessel.mixingGlass) -72.0 else -85.0)
    val halfWidth: Double get() =
        if (vessel == Vessel.saucepan || vessel == Vessel.bowl) 48.0 else (if (vessel == Vessel.mixingGlass) 39.0 else 35.0)
    val heelWidth: Double get() = when (vessel) {
        Vessel.mixingGlass, Vessel.pitcher -> 31.0
        Vessel.saucepan, Vessel.bowl -> 33.0
        else -> 24.0
    }
    val heelY: Double get() = if (vessel == Vessel.blender) 20.0 else 48.0
    val bottomY: Double get() = heelY + 5
    val outlet: Pt get() = Pt(-halfWidth, mouthY)
    val rim: Ellipse get() = Ellipse(Pt(0.0, mouthY), halfWidth, if (vessel == Vessel.mixingGlass) 5.7 else 4.5)
    val frontRim: Path get() = path {
        val ry = rim.ry
        for (i in 0..24) {
            val angle = i / 24.0 * PI
            val point = Pt(cos(angle) * halfWidth, mouthY + sin(angle) * ry)
            if (i == 0) move(point) else line(point)
        }
    }

    fun frontRimBand(height: Double): Path {
        val path = frontRim
        val ry = rim.ry
        for (i in (0..24).reversed()) {
            val angle = i / 24.0 * PI
            path.line(Pt(cos(angle) * (halfWidth - 1), mouthY + sin(angle) * ry + height))
        }
        path.close()
        return path
    }

    val outline: Path get() = path {
        move(Pt(-halfWidth, mouthY))
        line(Pt(-heelWidth, heelY))
        quad(Pt(heelWidth, heelY), Pt(0.0, heelY + 10))
        line(Pt(halfWidth, mouthY))
    }
    val body: Path get() = outline.also { it.close() }
    val interior: Path get() = path {
        move(Pt(-halfWidth + 1.5, mouthY))
        line(Pt(-heelWidth + 1.8, heelY - 7))
        quad(Pt(heelWidth - 1.8, heelY - 7), Pt(0.0, heelY + 1))
        line(Pt(halfWidth - 1.5, mouthY))
        close()
    }

    /** A small analytic polygon follows the inner floor, leaving the glass heel empty. */
    val polygon: List<Pt> get() {
        val width = heelWidth - 1.8
        return listOf(Pt(-halfWidth + 1.5, mouthY), Pt(-width, heelY - 7)) +
            (1..4).map { i ->
                val t = i / 4.0
                Pt(-width + width * 2 * t, heelY - 7 + 16 * t * (1 - t))
            } + listOf(Pt(halfWidth - 1.5, mouthY))
    }

    /** The upper metal tin continues the lower chamber when the Boston shaker is sealed. */
    val sealedPolygon: List<Pt> get() = polygon + listOf(Pt(27.0, -159.0), Pt(-27.0, -159.0))
}
