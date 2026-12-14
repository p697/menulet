package com.ziweiliu.xiaojiudan.ui.coast

import android.content.Context
import android.graphics.*
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.core.graphics.createBitmap
import androidx.core.graphics.withRotation
import androidx.core.graphics.withTranslation
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.ink.InkType
import com.ziweiliu.xiaojiudan.ui.ink.PaperGrain
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File
import kotlin.math.max

internal data class PostcardFace(val art: Bitmap, val description: String)
internal data class Postcard(val front: PostcardFace, val back: PostcardFace?)

/**
 * A single opened letter owns the front and the measured reverse. The exact same pixels go to the
 * preview and the share target, even on a short phone where the reverse can scroll. No image is
 * generated while mixing or saved in the user's preferences.
 */
internal class ReplyPress private constructor(
    private val context: Context, private val letter: BarLetter, private val cup: BarCup?,
    private val catalog: Catalog, private val words: L10n,
) {
    private val rtl = words.isRTL
    private val guest = words.tr(guests[letter.guest])
    private val ink = Color.rgb(27, 54, 48)
    private val accent = Color.rgb(145, 61, 32)
    private val rule = Color.argb(120, 82, 75, 55)
    private val brush = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val name = when {
        words.isChinese -> face("LXGWWenKaiGB-Regular.ttc")
        words.language in InkType.latinLanguages -> face("InstrumentSerif-Italic.ttf")
        else -> Typeface.SERIF
    }
    private val body = when {
        words.isChinese -> name
        words.language in InkType.latinLanguages -> face("InstrumentSans-Regular.ttf")
        else -> Typeface.DEFAULT
    }
    private val script = face("Caveat-VF.ttf")
    private val brand = face("InstrumentSerif-Italic.ttf")
    private val stamp = CoastArt.load(context, "Coast/seal${letter.guest}.webp")?.asAndroidBitmap()
    private val miniature = cup?.let { CoastPrint.cupArt(context, it, BarPigment.of(it, catalog))?.asAndroidBitmap() }
    private fun face(file: String) =
        runCatching { Typeface.createFromAsset(context.assets, "Fonts/$file") }.getOrDefault(Typeface.SERIF)

    private fun text(value: String, width: Int, size: Float, face: Typeface = body, color: Int = ink, end: Boolean = false): StaticLayout {
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).also { it.color = color; it.textSize = size; it.typeface = face }
        return StaticLayout.Builder.obtain(value, 0, value.length, paint, width).setIncludePad(true)
            .setTextDirection(if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.FIRSTSTRONG_LTR)
            .setLineSpacing(4f, 1.08f)
            .apply {
                if (android.os.Build.VERSION.SDK_INT >= 29) setBreakStrategy(android.graphics.text.LineBreaker.BREAK_STRATEGY_BALANCED)
            }
            .setAlignment(if (end) Layout.Alignment.ALIGN_OPPOSITE else Layout.Alignment.ALIGN_NORMAL).build()
    }
    private fun Canvas.put(layout: StaticLayout, left: Int, top: Int) {
        val x = if (rtl) WIDTH - left - layout.width else left
        withTranslation(x.toFloat(), top.toFloat()) { layout.draw(this) }
    }
    private fun Canvas.square(image: Bitmap?, left: Float, top: Float, edge: Float) {
        if (image == null) return
        val x = if (rtl) WIDTH - left - edge else left
        drawBitmap(image, null, RectF(x, top, x + edge, top + edge), brush)
    }
    private fun Canvas.rule(y: Float, start: Float = 64f, end: Float = 1016f) {
        brush.color = rule
        brush.strokeWidth = 1.5f
        drawLine(start, y, end, y + .9f, brush)
        brush.color = Color.BLACK
    }

    private fun paper(height: Int, draw: Canvas.() -> Unit): Bitmap {
        val card = createBitmap(WIDTH, height)
        val page = Canvas(card)
        page.drawColor(Color.rgb(255, 249, 230))
        val paper = Paint().apply {
            shader = BitmapShader(PaperGrain.light, Shader.TileMode.REPEAT, Shader.TileMode.REPEAT)
            alpha = 45
            xfermode = PorterDuffXfermode(PorterDuff.Mode.MULTIPLY)
        }
        page.drawPaint(paper)
        val baseline = height - 58f
        page.rule(baseline - 15, 244f, 846f)
        val imprint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = brand; textSize = 53f; color = ink }
        page.drawText("Menulet", 64f, baseline, imprint)
        imprint.typeface = script
        imprint.color = accent
        imprint.textSize = 44f
        imprint.textAlign = Paint.Align.RIGHT
        page.drawText("0${letter.guest + 1} / 06", WIDTH - 66f, baseline, imprint)
        page.draw()
        return card
    }

    private fun front(): PostcardFace {
        val view = checkNotNull(CoastArt.load(context, "Coast/reply${letter.guest}.webp")?.asAndroidBitmap())
        val reply = words.tr(letter.note.ifBlank { letter.reply })
        val writing = text(reply, if (miniature == null) 922 else 568,
            if (words.language in InkType.latinLanguages) 62f else 52f, name)
        val signed = text("—  $guest", 442, 46f, name, accent)
        val height = max(1280, 790 + writing.height + max(105, signed.height) + 180)
        val art = paper(height) {
            drawBitmap(view, null, RectF(24f, 24f, 1056f, 712f), brush)
            rule(739f, 46f, 1034f)
            square(miniature, 640f, (height + 625) * .5f - 200f, 397f)
            val top = (height + 624 - writing.height - 126) / 2
            put(writing, 72, top)
            val signature = top + writing.height + 29
            withRotation(-9f, if (rtl) 956f else 124f, signature + 46f) { square(stamp, 66f, signature - 7f, 116f) }
            put(signed, 202, signature + (105 - signed.height) / 2)
        }
        return PostcardFace(art, "$reply  —  $guest")
    }

    private data class Line(val label: StaticLayout, val measure: StaticLayout) {
        val height = max(label.height, measure.height)
    }

    private fun back(served: BarCup): PostcardFace {
        val values = buildList {
            if (served.mint) add(words.tr("薄荷叶") to Serving.text(Amount(served.mintLeaves.toDouble(), AmountUnit.leaf), l10n = words))
            served.sugar?.let { add(words.tr(it.label) to it.quantity(words)) }
            for (dose in served.doses) add(words.barName(dose.id, catalog) to words.volume(dose.ml))
        }
        val steps = buildList {
            add(words.label(served.ice))
            if (served.pressed) add(words.label(Method.muddle))
            if (served.shaken) add(words.label(Method.shake))
            if (served.stirredThrough > 0) add(words.label(Method.stir))
            add(served.strengthText(catalog, words))
        }.joinToString(" · ")
        val title = words.tr("杯中配方") + "   ·   " + guest
        val heading = text(title, 748, 53f, name)
        val vessel = words.label(served.glass.glass)
        val glass = text(vessel, 472, 57f, name)
        val mix = text(steps, 472, 39f)
        val total = text(words.volume(served.ml), 472, 64f, name, accent)
        val garnish = if (served.garnish.isEmpty()) null else words.tr("装饰：{0}", served.garnish.joinToString(words.listSeparator, transform = words::label))
        val finalNote = listOfNotNull(BarCup.layerInstruction(served.layer, words), garnish).joinToString("\n")
        val finishing = finalNote.takeIf { it.isNotBlank() }?.let { text(it, 944, 40f, body, accent) }
        val rows = values.map { (item, amount) -> Line(text(item.take(80).replace('\n', ' '), 634, 43f), text(amount, 280, 43f, body, accent, end = true)) }
        val intro = max(187, heading.height + 100)
        val block = max(490, glass.height + mix.height + total.height + 88)
        val start = intro + block
        val bottom = start + rows.sumOf { it.height + 22 }
        val original = words.tr(letter.wish)
        val wish = text(original, 920, 39f, name, Color.rgb(69, 88, 78))
        val height = max(1280, bottom + (finishing?.height?.plus(36) ?: 0) + wish.height + 180)
        val art = paper(height) {
            put(heading, 66, 45)
            withRotation(10f, if (rtl) 143f else 937f, 124f) { square(stamp, 850f, 37f, 162f) }
            square(miniature, 24f, intro + (block - 460f) / 2, 460f)
            val y = intro + (block - glass.height - mix.height - total.height - 40) / 2
            put(glass, 533, y)
            put(mix, 533, y + glass.height + 8)
            put(total, 533, y + glass.height + mix.height + 40)
            var top = start
            rule(start - 2f)
            for (line in rows) {
                put(line.label, 68, top + 11)
                put(line.measure, 734, top + 11)
                top += line.height + 22
                rule(top.toFloat())
            }
            if (finishing != null) put(finishing, 68, bottom + 24)
            put(wish, 72, height - wish.height - 132)
        }
        val caption = listOfNotNull(title, vessel, steps, words.volume(served.ml),
            values.joinToString(", ") { (item, value) -> "$item $value" }, finalNote.ifBlank { null }, original).joinToString(". ")
        return PostcardFace(art, caption)
    }

    companion object {
        private const val WIDTH = 1080
        private val mutex = Mutex()
        suspend fun render(context: Context, letter: BarLetter, cup: BarCup?, catalog: Catalog, words: L10n): Postcard =
            withContext(CoastArt.worker) {
                val press = ReplyPress(context, letter, cup, catalog, words)
                Postcard(press.front(), cup?.let(press::back))
            }

        /** Only a deliberate share action writes a temporary PNG. Limit this cache to six exports. */
        suspend fun export(context: Context, side: PostcardFace): File = mutex.withLock {
            withContext(Dispatchers.IO) {
                val path = File(context.cacheDir, "exports/postcards")
                check(path.isDirectory || path.mkdirs())
                path.listFiles().orEmpty().filter { it.isFile }.sortedByDescending(File::lastModified).drop(5).forEach { check(it.delete()) }
                val file = File.createTempFile("Menulet-", ".png", path)
                try {
                    file.outputStream().use { check(side.art.compress(Bitmap.CompressFormat.PNG, 100, it)) }
                    file
                } catch (failure: Exception) {
                    file.delete()
                    throw failure
                }
            }
        }
    }
}
