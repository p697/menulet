package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.core.Ice
import kotlin.math.max
import kotlin.math.min

/**
 * The same crystals as the detail illustration, with dry contact positions for preparation.
 * Nothing is replaced at serving time: each piece retains its size, angle and identity.
 */
internal object MixingServingIce {
    data class Crystal(
        val center: Pt,
        val dry: Pt,
        val size: Double,
        val angle: Double,
        val variant: Int,
        val depth: Double,
    ) {
        fun position(fill: Double): Pt {
            val surface = depth * (1 - min(1.0, max(0.0, fill)))
            val travel = max(0.0, dry.y - center.y)
            // Stay supported until the liquid approaches the final ice position, then lift
            // continuously. At full volume this is exactly the detail illustration's layout.
            val liftRange = max(0.001, min(depth, travel + size * 0.75))
            val lift = MixingStoryboard.ease(1 - surface / liftRange)
            return Pt(dry.x + (center.x - dry.x) * lift, dry.y + (center.y - dry.y) * lift)
        }
    }

    private val cache = HashMap<DrinkSpec, List<Crystal>>()

    fun crystals(spec: DrinkSpec): List<Crystal> = synchronized(cache) {
        cache.getOrPut(spec) { make(spec) }
    }

    private fun make(spec: DrinkSpec): List<Crystal> {
        // Swift clears `opaqueBody` on the preparation interior; `opaque = false` below does the same for layout.
        val geometry = MixGlass.make(spec.glass).preparation
        val surface = DrinkIce.restingSurface(spec, geometry) ?: return emptyList()
        val pieces = DrinkIce.layout(spec, geometry, surface, opaque = false)
        val dry = MixingIceRest.positions(pieces, geometry, crushed = spec.ice == Ice.crushed)
        return pieces.zip(dry).map { (piece, rest) ->
            Crystal(
                Pt(piece.center.x - 50, piece.center.y - 134),
                Pt(rest.x - 50, rest.y - 134), piece.side,
                piece.angle * 180 / Math.PI, piece.variant,
                geometry.liquidBottom - surface.center.y,
            )
        }
    }
}
