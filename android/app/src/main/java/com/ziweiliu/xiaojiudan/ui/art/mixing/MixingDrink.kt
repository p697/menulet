package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.geometry.Size
import com.ziweiliu.xiaojiudan.core.Method
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.core.RecipeSource
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.art.artGrain
import com.ziweiliu.xiaojiudan.ui.art.glassGeometry
import com.ziweiliu.xiaojiudan.ui.art.paintDrink
import com.ziweiliu.xiaojiudan.ui.art.paintDrinkShadow

/**
 * The finished glass inside the film, painted by the same Android drink renderer as every recipe page (iOS
 * `DrinkRenderer`). It draws in the 100 × 140 design space; the overrides replace the liquid or ice layer while the
 * glass walls, rim and reflections stay this renderer's own.
 */
internal class DrinkPainter(val spec: DrinkSpec, val theme: MixTheme) {
    private val recipe = Recipe(
        id = "mixing", name = "", items = emptyList(), method = Method.build, glass = spec.glass, ice = spec.ice,
        garnish = spec.garnish, steps = emptyList(), look = spec.look, source = RecipeSource.classic,
    )

    fun draw(
        context: Gfx, revealInterior: Boolean = false, castsShadow: Boolean = true,
        liquidOverride: ((Gfx) -> Unit)? = null, iceOverride: ((Gfx) -> Unit)? = null,
    ) {
        val colors = spec.look.colors.map { artColor(it) }.ifEmpty { listOf(artColor("#D8C69A")) }
        val geometry = glassGeometry(spec.glass.name).let { if (revealInterior) it.preparation() else it }
        val cache = context.inkCache
        context.paint(DESIGN) {
            // The overrides draw in this same local space, nested inside the drink's own layers.
            fun nested(block: (Gfx) -> Unit): androidx.compose.ui.graphics.drawscope.DrawScope.() -> Unit = { block(Gfx(this, cache)) }
            paintDrink(
                recipe, geometry, colors, grain(spec.seed), spec.pour.toFloat(), theme.watercolor, theme.ink, theme.isNight,
                canvasSize = Size(100f, 140f), drawGarnish = spec.garnish.isNotEmpty(), reserveGarnishHeadroom = false,
                layerWeights = spec.layerWeights ?: spec.look.layerWeights, revealInterior = revealInterior,
                contactShadow = castsShadow, liquid = liquidOverride?.let(::nested), ice = iceOverride?.let(::nested),
            )
        }
    }

    fun drawShadow(context: Gfx) {
        val signature = artColor(spec.look.colors.firstOrNull() ?: "#D8C69A")
        context.paint(DESIGN) { paintDrinkShadow(theme.ink, signature, theme.isNight) }
    }

    private companion object {
        val DESIGN = Rct(-40, -40, 180, 220)
        private val grains = mutableMapOf<Long, List<com.ziweiliu.xiaojiudan.ui.art.Grain>>()
        fun grain(seed: Long) = synchronized(grains) { grains.getOrPut(seed) { artGrain(seed.toInt()) } }
    }
}

/**
 * Pre-rendered pieces the renderer stamps every frame (iOS Canvas `symbols`): each ingredient's uncapped bottle in its
 * 60 × 100 drawing space, and its shelf label in two colours.
 */
internal interface MixingSymbols {
    /** The bottle drawing centred on `center`, as SwiftUI `context.draw(symbol, at:)`. */
    fun bottle(context: Gfx, index: Int, center: Pt)
    /** The shelf label hanging from `top` (its top-centre); `accent` is the highlighted copy. */
    fun label(context: Gfx, index: Int, accent: Boolean, top: Pt)
}
