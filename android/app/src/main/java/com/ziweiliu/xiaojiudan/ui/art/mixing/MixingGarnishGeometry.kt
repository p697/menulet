package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import com.ziweiliu.xiaojiudan.core.Garnish

/**
 * The same contact point is used by choreography and GarnishPainter. Surface toppings, inserted
 * stems and rim fruit must not inherit the same offset: coffee beans belong on the foam.
 */
internal object MixingGarnishGeometry {
    fun contact(garnish: Garnish, geometry: MixGlass, surface: Double): Pt {
        val rim = geometry.rim
        val surface = if (geometry.opaqueBody == null) surface else rim.center.y
        return when (garnish) {
            Garnish.coffeeBeans, Garnish.nutmeg, Garnish.passionFruit -> Pt(rim.center.x, surface)
            Garnish.flower, Garnish.jasmine -> Pt(rim.center.x + rim.rx * 0.2, surface - 1)
            Garnish.olive, Garnish.berries, Garnish.lychee, Garnish.onion, Garnish.grapes, Garnish.candiedGinger -> rim.center
            Garnish.mint, Garnish.basil, Garnish.coriander -> Pt(rim.center.x + rim.rx * 0.35, rim.center.y + 2)
            Garnish.rosemary -> Pt(rim.center.x + rim.rx * 0.3, rim.center.y + 3)
            Garnish.cinnamon, Garnish.celery -> Pt(rim.center.x + rim.rx * 0.25, surface + 6)
            Garnish.umbrella -> Pt(rim.center.x - rim.rx * 0.38, rim.center.y + 5)
            Garnish.saltRim, Garnish.sugarRim -> rim.center
            else -> Pt(rim.center.x + rim.rx * 0.8, rim.center.y)
        }
    }

    fun isInserted(garnish: Garnish): Boolean = garnish in listOf(
        Garnish.umbrella, Garnish.passionFruit, Garnish.cinnamon, Garnish.celery, Garnish.rosemary, Garnish.mint,
        Garnish.basil, Garnish.coriander, Garnish.coffeeBeans, Garnish.nutmeg, Garnish.flower, Garnish.jasmine,
    )

    /**
     * The near wall hides inserted stems and the submerged half of floating fruit.
     * Its top follows the front ellipse, rather than cutting across the mouth's centre.
     */
    fun frontWall(geometry: MixGlass): Path? {
        val body = geometry.opaqueBody ?: return null
        val rim = geometry.rim
        val bottom = body.first.boundingRect.maxY
        return path {
            move(Pt(rim.center.x - rim.rx, rim.center.y))
            curve(
                Pt(rim.center.x + rim.rx, rim.center.y),
                Pt(rim.center.x - rim.rx, rim.center.y + rim.ry * 1.34),
                Pt(rim.center.x + rim.rx, rim.center.y + rim.ry * 1.34),
            )
            line(Pt(rim.center.x + rim.rx, bottom))
            line(Pt(rim.center.x - rim.rx, bottom)); close()
        }
    }

    fun isPerched(garnish: Garnish): Boolean = when (garnish) {
        Garnish.lemonWheel, Garnish.limeWheel, Garnish.orangeWheel, Garnish.grapefruitSlice, Garnish.lemonWedge,
        Garnish.limeWedge, Garnish.orangeSlice, Garnish.lemonTwist, Garnish.limeTwist, Garnish.orangeTwist,
        Garnish.grapefruitTwist, Garnish.cherry, Garnish.cucumber, Garnish.pineapple, Garnish.strawberry,
        Garnish.appleSlice, Garnish.chili -> true
        else -> false
    }

    /**
     * The still illustration and the moving prop share one destination. Surface fruit and
     * supported picks do not consume the two rim slots reserved for slit fruit/peels.
     */
    fun placement(garnish: Garnish, index: Int, garnishes: List<Garnish>, geometry: MixGlass, surface: Double): Pt {
        if (garnish in listOf(Garnish.mint, Garnish.basil, Garnish.coriander) && Garnish.pineapple in garnishes) {
            return Pt(geometry.rim.center.x - geometry.rim.rx * 0.32, geometry.rim.center.y + 2)
        }
        if (!isPerched(garnish)) return contact(garnish, geometry, surface)
        val ordinal = garnishes.take(index).count(::isPerched)
        val slots = listOf(0.80, -0.80, 0.25, -0.25)
        val x = slots[ordinal % slots.size]
        return Pt(
            geometry.rim.center.x + geometry.rim.rx * x,
            geometry.rim.center.y + (if (ordinal > 1) geometry.rim.ry * 0.9 else 0.0),
        )
    }

    fun paintOrder(garnishes: List<Garnish>): List<Int> {
        fun depth(g: Garnish): Int = when (g) {
            Garnish.saltRim, Garnish.sugarRim -> 0
            Garnish.umbrella, Garnish.rosemary, Garnish.celery, Garnish.cinnamon -> 1
            Garnish.olive, Garnish.onion, Garnish.berries, Garnish.lychee, Garnish.grapes, Garnish.candiedGinger -> 2
            else -> 3
        }
        return garnishes.indices.sortedWith(compareBy({ depth(garnishes[it]) }, { it }))
    }

    fun isTwist(garnish: Garnish): Boolean =
        garnish in listOf(Garnish.lemonTwist, Garnish.limeTwist, Garnish.orangeTwist, Garnish.grapefruitTwist)

    fun progress(phase: Double, index: Int, count: Int): Double {
        val n = kotlin.math.max(1, count).toDouble()
        return MixingStoryboard.unit(phase, 0.04 + index * 0.8 / n, 0.04 + index * 0.8 / n + 0.88 / n)
    }
}
