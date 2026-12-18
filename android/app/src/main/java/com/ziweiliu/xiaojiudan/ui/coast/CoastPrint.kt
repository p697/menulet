package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import androidx.core.graphics.createBitmap
import androidx.compose.runtime.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import com.ziweiliu.xiaojiudan.core.*
import kotlinx.coroutines.withContext
import kotlin.math.*

/**
 * A personal recipe stores a DrinkLook, never a flattened screenshot. Rebuild its plate from that exact look,
 * including user edits. Unsupported compositions keep the exact vessel cutout.
 */
internal object CoastPrint {
    fun supports(recipe: Recipe): Boolean {
        if (CoastArt.original(recipe) != null) return true
        val look = recipe.look
        return BarGlass.entries.any { it.glass == recipe.glass } &&
            ((!look.straw && look.foamRise == 0.0) || look.foamRise > 0 &&
                recipe.glass in setOf(Glassware.highball, Glassware.collins)) && look.colors.size in 1..2 &&
            (!look.layered || look.colors.size == 2) && look.colors.all { it.removePrefix("#").toIntOrNull(16) != null } &&
            recipe.ice in setOf(Ice.cubes, Ice.none, Ice.bigCube, Ice.crushed) && recipe.garnish.size <= BarCup.MAX_GARNISH &&
            recipe.garnish.all { it in barGarnish }
    }

    /** Worker-thread only. A full single plate is less than 1.1 MiB. Personal menu plates use 520, 220 or 110 pixels per side. */
    fun load(context: Context, recipe: Recipe, small: Boolean = false, dense: Boolean = false): ImageBitmap? {
        if (!supports(recipe)) return CoastArt.load(context, "Coast/glass-${recipe.glass.name}.webp", if (dense) 4 else if (small) 2 else 1)
        CoastArt.original(recipe)?.let { path -> return CoastArt.load(context, path, if (dense) 8 else if (small) 4 else 1) }
        val glass = BarGlass.entries.first { it.glass == recipe.glass }
        val look = recipe.look
        val top = look.colors.last().removePrefix("#").toIntOrNull(16) ?: return null
        val base = look.colors.first().removePrefix("#").toIntOrNull(16) ?: return null
        val lower = if (look.layered) look.layerWeights?.firstOrNull()?.coerceIn(.05, .95) ?: .5 else 0.0
        val pigment = BarPigment(top, base, lower, look.fill.coerceIn(.01, .92), look.bubbles, look.opacity,
            (look.foamRise / 16.0).coerceIn(0.0, 1.0))
        val mint = recipe.items.firstOrNull { it.ingredient == "mint" }?.amount?.value?.toInt()?.coerceIn(0, 12) ?: 0
        val sugar = recipe.items.firstNotNullOfOrNull(BarSugar::of)?.takeIf { it.accepts(glass) }
        val cup = BarCup(glass, recipe.ice, garnish = recipe.garnish,
            garnishSides = look.garnishSides.forGarnish(recipe.garnish), mintLeaves = mint, sugar = sugar,
            pressed = recipe.method == Method.muddle || sugar != null && recipe.method == Method.stir)
        return cupArt(context, cup, pigment, small, look.straw, look.foam,
            look.foam && recipe.items.any { it.ingredient in BarCup.coffees }, dense = dense)
    }

    /** Reuse the same projection for an earned reply without creating a personal recipe. */
    fun cupArt(context: Context, cup: BarCup, pigment: BarPigment, small: Boolean = false,
        straw: Boolean = pigment.crown > .35, foam: Boolean = cup.shaken, coffee: Boolean = cup.shaken && cup.coffee, dense: Boolean = false,
    ): ImageBitmap? {
        val glass = cup.glass
        val body = CoastArt.load(context, "CoastBar/$glass.webp") ?: return null
        val wash = CoastArt.load(context, "CoastBar/$glass-wash.webp") ?: return null
        val materials = StageMaterials(body, wash, if (cup.iced) CoastArt.load(context, "Coast/i19.webp") else null,
            if (coffee) CoastArt.load(context, "Coast/i18.webp") else null,
            cup.garnish.associateWith { item -> CoastArt.garnishPath(item)?.let { CoastArt.load(context, it) } },
            if (cup.mint) CoastArt.load(context, "Coast/tool-mintLeaves.webp") else null,
            crown = if (pigment.crown > 0) CoastArt.load(context, "CoastBar/foam.webp")?.let(::FizzHead) else null,
            sugar = cup.sugar?.let { CoastArt.load(context, "Coast/tool-${it.key}.webp") })
        val p = GlassProfile(glass)
        val size = if (dense) 110 else if (small) 220 else 520
        val image = createBitmap(size, size).asImageBitmap()
        CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, Canvas(image), Size(size.toFloat(), size.toFloat())) {
            scale(size / 480f, pivot = Offset.Zero) {
                // The live stage has extra headroom. On a square plate the full glow must fade
                // before reaching the image boundary, particularly on a dark share card.
                scale(.68f, pivot = Offset(240f, 315f)) { Bloom.shared.draw(this, rgb(pigment.base), rgb(pigment.top), 1f) }
                val scale = when {
                    straw -> .76f
                    Garnish.mint in cup.garnish || Garnish.pineapple in cup.garnish -> .88f
                    p.rim < 90f && cup.garnish.any { it.canPlace } -> .94f
                    else -> 1f
                }
                scale(scale, pivot = Offset(240f, 435f)) {
                    paintBarGlass(p, IceCuts(p, cup.ice), materials, cup, pigment, pigment, BarFrame(if (straw) Motion.Reveal else Motion.Still), foam = foam)
                }
            }
        }
        return image
    }
}

@Composable
internal fun rememberPrint(recipe: Recipe, small: Boolean): ImageBitmap? {
    val context = LocalContext.current.applicationContext
    // Renaming a draft or writing instructions must not re-render its 520px plate on every keystroke.
    return key(recipe.id, small) {
        val hasCoffee = remember(recipe.items) { recipe.items.any { it.ingredient in BarCup.coffees } }
        val bitmap by produceState<ImageBitmap?>(null, recipe.look, recipe.glass, recipe.ice, recipe.garnish, hasCoffee, recipe.items, recipe.method) {
            value = withContext(CoastArt.worker) { CoastPrint.load(context, recipe, small) }
        }
        bitmap
    }
}

internal fun DrawScope.fitPrint(image: ImageBitmap, box: Size) {
    // Wide vessels such as the teacup must fit including the handle.
    val s = min(box.width / image.width, box.height / image.height)
    if (s <= 0f || !s.isFinite()) return
    clipRect(0f, 0f, box.width, box.height) {
        withTransform({
            translate((box.width - s * image.width) * .5f, (box.height - s * image.height) * .5f)
            scale(s, s, Offset.Zero)
        }) { drawImage(image, filterQuality = FilterQuality.Medium) }
    }
}
