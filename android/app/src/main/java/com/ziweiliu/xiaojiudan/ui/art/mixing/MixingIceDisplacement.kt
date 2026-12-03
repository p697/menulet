package com.ziweiliu.xiaojiudan.ui.art.mixing

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Displacement starts with actual contact, not with the clock of the scoop action.
 * The small cross-section solver uses the same ice poses and gravity plane as the drawing.
 */
internal object MixingIceDisplacement {
    fun fraction(
        base: Double, maximum: Double, polygon: List<Pt>,
        vessel: MixingMotion.Pose, ice: List<MixingMotion.Particle>,
        gravityAngle: Double? = null, referenceAreaRatio: Double = 1.0,
    ): Double {
        val clamped = min(0.82 * referenceAreaRatio, max(0.0, base))
        if (!(clamped > 0.001 && maximum > 0)) return clamped
        val angle = gravityAngle ?: vessel.rotation
        val rotation = Affine.rotation(angle * PI / 180)
        val inertia = Affine.rotation((angle - vessel.rotation) * PI / 180)
        val container = polygon.map { it.applying(rotation) }
        val orientation = if (container.indices.fold(0.0) { sum, i ->
                val b = container[(i + 1) % container.size]
                val a = container[i]
                sum + a.x * b.y - b.x * a.y
            } >= 0) 1.0 else -1.0
        val pieces = ice.filter { it.target == "shaker" }.mapNotNull { particle ->
            val r = particle.size / 2
            var shape = listOf(Pt(-r, -r), Pt(r, -r), Pt(r, r), Pt(-r, r)).map { point ->
                val world = particle.pose.point(point)
                Pt((world.x - vessel.x) / vessel.scale, (world.y - vessel.y) / vessel.scale).applying(inertia)
            }
            val whole = MixingLiquidSurface.area(shape)
            for (i in container.indices) {
                val a = container[i]
                val b = container[(i + 1) % container.size]
                val normal = Pt((a.y - b.y) * orientation, (b.x - a.x) * orientation)
                shape = MixingLiquidSurface.clip(shape, normal, a.x * normal.x + a.y * normal.y)
            }
            if (shape.isEmpty()) null else shape to whole
        }
        if (pieces.isEmpty()) return clamped
        var fill = clamped
        // Each full-size mixing cube contributes one fifth of the established full-ice allowance.
        // Starting at the undisplaced plane prevents ice still in the air from raising the surface.
        repeat(6) {
            val level = MixingLiquidSurface(polygon, angle, fill).level
            val immersed = pieces.fold(0.0) { sum, piece ->
                val wet = MixingLiquidSurface.clip(piece.first, Pt(0.0, 1.0), level)
                sum + MixingLiquidSurface.area(wet) / max(0.001, piece.second) / 5
            }
            val next = min(0.82 * referenceAreaRatio, clamped + min(maximum, 0.11 * referenceAreaRatio * immersed))
            if (abs(next - fill) < 0.000001) return next
            fill = next
        }
        return fill
    }
}
