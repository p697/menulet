package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * The spring compresses to the receiving mouth and extends below its rim. The plate stays just
 * above the opening; the vessel's near rim is drawn over the inserted turns.
 */
internal class MixingStrainerGeometry(openness: Double, mouthRadius: Double, mouthDepth: Double) {
    val depth: Double
    val lift: Double
    val plateThickness: Double
    val springHeight: Double
    val radius: Double

    init {
        val seated = 1 - min(1.0, max(0.0, openness))
        depth = 1 - (1 - mouthDepth / mouthRadius) * seated
        lift = 2 * seated
        val fittedRadius = min(freeSpringRadius, mouthRadius - 2)
        radius = freeSpringRadius + (fittedRadius - freeSpringRadius) * seated
        plateThickness = 1.8 * seated
        springHeight = 7 * seated
    }

    val faceTransform: Affine get() = Affine.scale(1.0, depth).concatenating(Affine.translation(0.0, -lift))
    private val springTop: Double get() = -lift + plateThickness

    private fun point(radius: Double, angle: Double, top: Double): Pt =
        Pt(cos(angle) * radius, sin(angle) * radius * depth + top)

    private fun frontBand(radius: Double, top: Double, height: Double): Path {
        if (height <= 0.001) return Path()
        return path {
            for (i in 0..24) {
                val q = point(radius, i / 24.0 * PI, top)
                if (i == 0) move(q) else line(q)
            }
            for (i in (0..24).reversed()) {
                line(point(radius, i / 24.0 * PI, top + height))
            }
            close()
        }
    }

    val plateEdge: Path get() = frontBand(32.4, -lift, plateThickness)
    val springWall: Path get() = frontBand(radius, springTop, springHeight)

    /** Vertical turns around the near half of the spring, kept out of the perforated plate above. */
    val coils: Path get() {
        if (springHeight <= 0.001) return Path()
        return path {
            for (i in 1 until 18) {
                val angle = i / 18.0 * PI
                val centre = point(radius, angle, springTop + springHeight / 2)
                val width = 1.1 + sin(angle) * 2.4
                ellipse(Rct(centre.x - width / 2, centre.y - springHeight / 2, width, springHeight))
            }
        }
    }

    val contactEdge: Path get() = path {
        for (i in 0..24) {
            val q = point(radius, i / 24.0 * PI, springTop + springHeight)
            if (i == 0) move(q) else line(q)
        }
    }

    companion object {
        const val freeSpringRadius = 38.0
    }
}
