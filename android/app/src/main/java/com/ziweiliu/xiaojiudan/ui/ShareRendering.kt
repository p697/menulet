package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.*
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import com.ziweiliu.xiaojiudan.ui.coast.CoastPrint
import com.ziweiliu.xiaojiudan.ui.coast.fitPrint
import kotlin.math.*
import kotlin.random.Random

internal data class PreparedSharePage(val layout: ShareCardPage, val texts: List<Pair<ShareText, TextLayoutResult>>, val captions: Map<Int, TextLayoutResult>,
    val portrait: ImageBitmap? = null, val ingredients: Map<String, ImageBitmap> = emptyMap(),
    val methodArt: ImageBitmap? = null, val iceArt: ImageBitmap? = null)

/** Text is shaped once at a fixed design density. Preview and PNG draw these exact glyph layouts. */
internal class ShareTypography(private val context: Context, val words: L10n, resolver: FontFamily.Resolver) : ShareTextMeasure {
    private val fonts = mapOf(
        ShareFont.title to if (words.isChinese) FontFamily(Font("Fonts/LXGWWenKaiGB-Regular.ttc", context.assets)) else FontFamily(Font("Fonts/InstrumentSerif-Regular.ttf", context.assets)),
        ShareFont.body to if (words.isChinese) FontFamily(Font("Fonts/LXGWWenKaiGB-Regular.ttc", context.assets)) else FontFamily(Font("Fonts/InstrumentSans-Regular.ttf", context.assets)),
        ShareFont.english to FontFamily(Font("Fonts/InstrumentSerif-Regular.ttf", context.assets)),
        ShareFont.hand to FontFamily(Font("Fonts/Caveat-VF.ttf", context.assets)))
    private val measurer = TextMeasurer(resolver, Density(1f, 1f), if (words.isRTL) LayoutDirection.Rtl else LayoutDirection.Ltr, cacheSize = 128)
    fun layout(request: ShareTextRequest): TextLayoutResult = measurer.measure(AnnotatedString(request.text), TextStyle(
        fontFamily = fonts[request.font], fontSize = request.size.sp, lineHeight = (request.size * 1.25 + request.lineSpacing).sp,
        textDirection = if (words.isRTL) TextDirection.ContentOrRtl else TextDirection.ContentOrLtr,
        textAlign = when (request.alignment) { ShareAlignment.start -> TextAlign.Start; ShareAlignment.center -> TextAlign.Center; ShareAlignment.end -> TextAlign.End }),
        constraints = floor(request.width).toInt().coerceAtLeast(1).let { Constraints(minWidth = it, maxWidth = it) },
        softWrap = true, overflow = TextOverflow.Visible)
    override fun measure(request: ShareTextRequest): ShareTextMetrics = layout(request).let { text ->
        ShareTextMetrics(text.size.height.toDouble(), (0 until text.lineCount).map { text.getLineEnd(it) }, (0 until text.lineCount).map { ceil(text.getLineBottom(it).toDouble()) })
    }
    /** `original`: the classic whose painting stands for a glass that was finished exactly as written. */
    fun prepare(content: ShareCardContent, style: ShareCardStyle, paper: SharePaper, catalog: Catalog, original: Recipe? = null): List<PreparedSharePage> {
        val planned = ShareCardPlanner(this).plan(content, style, paper, catalog, words)
        val portrait = (original ?: content.snapshot?.recipe)?.let { CoastPrint.load(context, it) }
        val illustrations = planned.asSequence().flatMap { it.illustrations }.mapNotNull { it.ingredient }
            .distinctBy { it.id }.take(12).mapNotNull { ingredient ->
                CoastArt.load(context, "Coast/" + ingredient.shelfArt(), 2)?.let { ingredient.id to it }
            }.toMap()
        return planned.map { page ->
            val captions = page.illustrations.withIndex().filter { it.value.kind == ShareIllustrationKind.photo }
                .associate { (index, art) -> index to layout(ShareTextRequest(art.caption, art.bounds.width * .65, 16.0, ShareFont.hand)) }
            // At most one method and one ice marker, on the recipe board only. No decoding while drawing.
            val method = page.illustrations.firstOrNull { it.kind == ShareIllustrationKind.method }
                ?.recipe?.let { CoastArt.load(context, it.workingTool.plate(it), 2) }
            val ice = page.illustrations.firstOrNull { it.kind == ShareIllustrationKind.ice }
                ?.ice?.let { CoastArt.load(context, icePlate(it), 2) }
            PreparedSharePage(page, page.texts.map { it to layout(it.request) }, captions, portrait, illustrations, method, ice)
        }
    }
}

@Composable internal fun ShareCardArtwork(page: PreparedSharePage, photo: ImageBitmap?, modifier: Modifier = Modifier) {
    Canvas(modifier) { paintShareCard(page, photo) }
}

internal fun DrawScope.paintShareCard(page: PreparedSharePage, photo: ImageBitmap?) {
    val layout = page.layout; val night = layout.paper == SharePaper.chalkboard
    val paper = if (night) Color(0xFF191F1C) else Color(0xFFFAF7F0)
    val ink = if (night) Color(0xFFECE6D8) else Color(0xFF282D27)
    val soft = if (night) Color(0xFFBCC3B5) else Color(0xFF6E7164)
    val faint = if (night) Color(0xFF596256) else Color(0xFFC6C5B5)
    val signature = layout.illustrations.firstNotNullOfOrNull { it.recipe?.look?.colors?.lastOrNull() }?.let(::artColor) ?: Color(0xFF738D68)
    var accent = signature
    repeat(8) { if (if (night) accent.luminance() < .5 else accent.luminance() > .32) accent = lerp(accent, if (night) Color(0xFFFFF4DD) else Color(0xFF281D16), .18f) }
    val factor = size.width / layout.width.toFloat()
    withTransform({ scale(factor, factor, Offset.Zero) }) {
        drawRect(paper, size = Size(layout.width.toFloat(), layout.height.toFloat()))
        val random = Random(layout.title.hashCode())
        repeat((layout.height * 1.8).toInt()) {
            val at = Offset(random.nextFloat() * 360, random.nextFloat() * layout.height.toFloat())
            drawCircle(ink.copy(alpha = if (night) .024f else .035f), .1f + random.nextFloat() * .3f, at)
        }
        if (layout.style == ShareCardStyle.classic) {
            val frame = Path().apply { moveTo(12f, 12.4f); lineTo(347.5f, 12f); lineTo(348f, layout.height.toFloat() - 12.5f); lineTo(12.5f, layout.height.toFloat() - 12); close() }
            drawPath(frame, ink.copy(alpha = .62f), style = Stroke(.65f))
        }
        layout.arrows.forEach { arrow ->
            val start = Offset(arrow.startX.toFloat(), arrow.startY.toFloat()); val end = Offset(arrow.endX.toFloat(), arrow.endY.toFloat())
            val control = Offset((start.x + end.x) / 2, start.y - 8)
            drawPath(Path().apply { moveTo(start.x, start.y); quadraticTo(control.x, control.y, end.x, end.y) }, soft.copy(alpha = .7f), style = Stroke(.8f, cap = StrokeCap.Round))
            val angle = atan2(end.y - control.y, end.x - control.x)
            listOf(-.5f, .5f).forEach { a -> drawLine(soft.copy(alpha = .7f), end, end - Offset(cos(angle + a), sin(angle + a)) * 4.3f, .8f, StrokeCap.Round) }
        }
        layout.illustrations.forEachIndexed { index, art ->
            val rect = art.bounds
            translate(rect.x.toFloat(), rect.y.toFloat()) {
                val box = Size(rect.width.toFloat(), rect.height.toFloat())
                when (art.kind) {
                    ShareIllustrationKind.drink -> art.recipe?.let { recipe ->
                        if (page.portrait == null) drawOval(signature.copy(alpha = if (night) .1f else .09f), Offset(box.width * .04f, box.height * .48f), Size(box.width * .92f, min(box.width * .9f, box.height * .45f)))
                        if (page.portrait != null) fitPrint(page.portrait, box)
                    }
                    ShareIllustrationKind.ingredient -> art.ingredient?.let { ingredient ->
                        val image = page.ingredients[ingredient.id]
                        if (image != null) fitPrint(image, box)
                    }
                    ShareIllustrationKind.ice -> if (page.iceArt != null) fitPrint(page.iceArt, box)
                    ShareIllustrationKind.method -> if (page.methodArt != null) fitPrint(page.methodArt, box)
                    ShareIllustrationKind.photo -> if (photo != null) rotate(art.rotation.toFloat(), Offset(box.width / 2, box.height / 2)) {
                        val inset = 7f; val side = box.width - inset * 2
                        drawRect(Color.Black.copy(alpha = .1f), Offset(2f, 3f), box)
                        drawRect(Color(0xFFFFFCF4), size = box)
                        val crop = min(photo.width, photo.height)
                        drawImage(photo, srcOffset = IntOffset((photo.width - crop) / 2, (photo.height - crop) / 2), srcSize = IntSize(crop, crop), dstOffset = IntOffset(inset.roundToInt(), inset.roundToInt()), dstSize = IntSize(side.roundToInt(), side.roundToInt()), filterQuality = FilterQuality.High)
                        page.captions[index]?.let { drawText(it, Color(0xFF484239), Offset(inset + 2, side + 13)) }
                        page.portrait?.let { translate(box.width * .73f, side + 9) { fitPrint(it, Size(box.width * .2f, box.height - side - 14)) } }
                        drawRect(Color(0xFFBDB69D).copy(alpha = .5f), Offset(box.width * .3f, -5f), Size(box.width * .4f, 13f))
                    }
                }
            }
        }
        page.texts.forEach { (text, glyphs) -> drawText(glyphs, when (text.ink) { ShareInk.primary -> ink; ShareInk.soft -> soft; ShareInk.faint -> faint; ShareInk.accent -> accent }, Offset(text.bounds.x.toFloat(), text.bounds.y.toFloat())) }
        layout.rules.forEach { drawLine(faint, Offset(it.x.toFloat(), it.y.toFloat()), Offset(it.right.toFloat(), it.y.toFloat() + .3f), it.height.toFloat()) }
        layout.ratings.forEach { rating -> repeat(5) { index ->
            val radius = 8f; val center = Offset(rating.bounds.x.toFloat() + radius + index * 21, rating.bounds.y.toFloat() + radius)
            val star = Path().apply { repeat(10) { point -> val a = -PI / 2 + point * PI / 5; val r = if (point % 2 == 0) radius else radius * .45f; val p = center + Offset((cos(a) * r).toFloat(), (sin(a) * r).toFloat()); if (point == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) }; close() }
            if (index < rating.rating) drawPath(star, ink.copy(alpha = .8f))
            drawPath(star, if (index < rating.rating) ink else faint, style = Stroke(.8f))
        } }
    }
}
