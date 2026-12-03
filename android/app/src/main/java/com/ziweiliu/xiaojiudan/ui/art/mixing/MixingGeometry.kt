package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import com.ziweiliu.xiaojiudan.core.Glassware
import com.ziweiliu.xiaojiudan.core.VesselShape
import com.ziweiliu.xiaojiudan.ui.art.GlassGeometry
import com.ziweiliu.xiaojiudan.ui.art.closed
import com.ziweiliu.xiaojiudan.ui.art.glassGeometry
import com.ziweiliu.xiaojiudan.ui.art.ingredientOutlet
import kotlin.math.cos
import kotlin.math.sin

internal data class Ellipse(val center: Pt, val rx: Double, val ry: Double) {
    val path: Path get() = ellipsePath(Rct(center.x - rx, center.y - ry, rx * 2, ry * 2))
    fun point(angle: Double) = Pt(center.x + cos(angle) * rx, center.y + sin(angle) * ry)
}

/**
 * iOS `GlassGeometry` fields, read from the Android glass outlines that also paint the finished drink, so the
 * film's liquid, ice and garnish land exactly where the static illustration puts them (100 × 140 design space).
 */
internal class MixGlass private constructor(val art: GlassGeometry, val glass: Glassware) {
    val bowl: Path get() = art.bowl
    val rim = Ellipse(Pt(art.rim.x, art.rim.y), art.radius.toDouble(), art.rimDepth.toDouble())
    val liquidBottom = art.bottom.toDouble()
    val liquidTop = art.rim.y.toDouble()
    /** Metal or ceramic vessels hide the liquid; only the surface shows. */
    val opaqueBody: Pair<Path, Color>? = art.bodyColor?.let { art.outline.closed() to it }
    val outline: Path get() = art.outline

    /** Physical interior for preparation; an opaque cup's shallow mouth is not the particle container. */
    val preparation: MixGlass by lazy(LazyThreadSafetyMode.PUBLICATION) {
        if (opaqueBody == null) this else MixGlass(art.preparation(), glass)
    }

    /** Horizontal extent of the bowl at height `y`. */
    fun width(y: Double): Pair<Double, Double>? {
        val (left, right) = art.widthAt(y.toFloat())
        return if (left <= right) left.toDouble() to right.toDouble() else null
    }

    companion object {
        private val cache = mutableMapOf<Glassware, MixGlass>()
        fun make(glass: Glassware): MixGlass = synchronized(cache) { cache.getOrPut(glass) { MixGlass(glassGeometry(glass.name), glass) } }
    }
}

/** The opening of each bottle as Android paints it, in its 60 × 100 drawing space (iOS `BottleRenderer.parts`). */
internal object BottleParts {
    fun outlet(vessel: VesselShape): Pt = ingredientOutlet(vessel).let { Pt(it.x.toDouble(), it.y.toDouble()) }

    fun openLip(vessel: VesselShape): Rct? = when (vessel) {
        VesselShape.fruit, VesselShape.leaf, VesselShape.egg -> null
        VesselShape.can -> Rct(26.5, 37.0, 7.0, 3.0)
        VesselShape.carton -> Rct(23.0, 29.0, 8.0, 3.5)
        VesselShape.jar -> Rct(15.0, 52.0, 30.0, 4.0)
        else -> {
            val top = outlet(vessel).y
            val neck = neckHalfWidth(vessel)
            Rct(29.5 - neck, top - 1.8, neck * 2 + 1, 3.6)
        }
    }

    private fun neckHalfWidth(vessel: VesselShape) = when (vessel) {
        VesselShape.roundBottle -> 4.4
        VesselShape.squareBottle -> 4.6
        VesselShape.slimBottle -> 3.6
        VesselShape.wineBottle -> 3.8
        VesselShape.squatBottle -> 4.4
        VesselShape.syrupBottle -> 3.6
        VesselShape.smallBottle -> 4.8
        VesselShape.dasher -> 3.0
        else -> 4.2
    }
}
