package com.ziweiliu.xiaojiudan.widget

import android.content.Context
import android.content.res.Configuration
import android.graphics.*
import android.graphics.text.LineBreaker
import android.graphics.drawable.Icon
import android.os.Build
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.R
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import com.ziweiliu.xiaojiudan.ui.coast.CoastPrint
import com.ziweiliu.xiaojiudan.ui.coast.LampPlate
import com.ziweiliu.xiaojiudan.ui.ink.InkType
import com.ziweiliu.xiaojiudan.ui.showsEnglishEcho
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** How the day's glass lies on a widget of a size: over its name, over all its words, or beside them. */
internal enum class GlassPlace { Small, Tall, Wide;
    companion object {
        fun of(width: Float, height: Float): GlassPlace = when {
            width >= 200 && width > height * 1.25f -> Wide
            width >= 220 && height >= 240 -> Tall
            else -> Small
        }
    }
}

/**
 * The day's glass on the home screen (iOS `DailyGlassContent`): empty until it is poured in the app. The words are set in the
 * app's own type, which a launcher cannot do, and printed white so that the launcher can ink them for day or night.
 */
internal class DayGlassViews(private val context: Context, private val snapshot: WidgetSnapshot) {
    private val metrics = context.resources.displayMetrics
    private val density = metrics.density
    private val words = snapshot.words
    private val drink = snapshot.glass.drink
    private val isFull = snapshot.glass.isFull
    private val prints = HashMap<String, Bitmap>()

    // The app's own choice of day or night stands. Left to the phone, Android 12 can carry both and turn with it.
    private val nightNow = when (snapshot.theme) {
        "dark" -> true; "light" -> false
        else -> context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    }
    private val turns = snapshot.theme != "dark" && snapshot.theme != "light" && Build.VERSION.SDK_INT >= 31

    fun of(width: Float, height: Float): RemoteViews {
        val place = GlassPlace.of(width, height)
        val wide = place == GlassPlace.Wide
        return RemoteViews(context.packageName, if (wide) R.layout.menulet_widget else R.layout.menulet_widget_compact).apply {
            setInt(R.id.widget_root, "setLayoutDirection", if (words.isRTL) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR)
            setInt(R.id.widget_root, "setBackgroundResource", if (turns) R.drawable.widget_background else if (nightNow) R.drawable.widget_background_dark else R.drawable.widget_background_light)
            val page = height - 2 * PADDING
            val column = if (wide) (width - 2 * PADDING - GAP) * 5 / 8 else width - 2 * PADDING
            val lines = lines(place, column, if (wide) page else page * .5f)
            // A launcher lays these over the last ones, so whatever they showed and this does not has to be put away.
            setViewVisibility(R.id.widget_art, View.VISIBLE)
            if (!wide) setViewVisibility(R.id.widget_message, View.GONE)
            for (id in LINES) if (id !in lines) setViewVisibility(id, View.GONE)
            for ((id, line) in lines) {
                setViewVisibility(id, View.VISIBLE)
                setImageViewBitmap(id, line.print)
                ink(id, line.day, line.night)
            }
            val room = if (wide) min(page, (width - 2 * PADDING - GAP) * 3 / 8) else min(column, page - lines.values.sumOf { it.print.height } / density)
            val side = (room.coerceIn(40f, 170f) * density).toInt().coerceAtMost(LARGEST)
            if (turns) setIcon(R.id.widget_art, "setImageIcon", Icon.createWithBitmap(glass(false, side)), Icon.createWithBitmap(glass(true, side)))
            else setImageViewBitmap(R.id.widget_art, glass(nightNow, side))
            val name = drink?.let(words::recipeName) ?: words.tr("今晚喝点什么？")
            setContentDescription(R.id.widget_root, listOfNotNull(words.tr("今天这杯"), name, words.tr("今天还没倒").takeIf { drink != null && !isFull }).joinToString(words.listSeparator))
        }
    }

    private class Line(val print: Bitmap, val day: Int, val night: Int)

    /** The words there is room for. The line about the drink goes first, then its English name; its own name always stays. */
    private fun lines(place: GlassPlace, width: Float, height: Float): Map<Int, Line> {
        val small = place == GlassPlace.Small; val center = place != GlassPlace.Wide
        val name = drink?.let(words::recipeName) ?: words.tr("今晚喝点什么？")
        fun set(id: Int, text: String, size: Float, face: Typeface, day: Int, night: Int, lines: Int = 1) = id to Line(print(text, size, face, width, lines, center), day, night)
        val latin = words.language in InkType.latinLanguages
        val title = R.id.widget_name to Line(name(name, (if (small) 16f else 23f) * if (latin) InkType.serifScale else 1f, width, center, two = drink == null), INK, INK_NIGHT)
        if (small) return mapOf(title)
        val label = set(R.id.widget_label, words.tr("今天"), 12f, body, ACCENT, ACCENT_NIGHT)
        val english = drink?.nameEn?.takeIf { it.isNotEmpty() && words.showsEnglishEcho(it, name) }?.let { set(R.id.widget_english, it, 14f, face("InstrumentSerif-Italic.ttf", Typeface.SERIF), SOFT, SOFT_NIGHT) }
        val about = drink?.let { words.recipeContent(it, it.tagline) }?.takeIf(String::isNotBlank)
        val choices = buildList {
            if (about != null) for (lines in listOf(3, 2)) add(listOfNotNull(label, title, english, set(R.id.widget_tagline, about, 13f, body, SOFT, SOFT_NIGHT, lines)))
            add(listOfNotNull(label, title, english)); add(listOf(label, title)); add(listOf(title))
        }
        return (choices.firstOrNull { lines -> lines.sumOf { it.second.print.height } / density + 3 * lines.size + 5 <= height } ?: choices.last()).toMap()
    }

    /** One line, smaller if it must be; a name too long even then takes a second. */
    private fun name(text: String, size: Float, width: Float, center: Boolean, two: Boolean): Bitmap {
        val wide = paint(size, title).measureText(text)
        val scale = if (wide <= 0) 1f else width * density / wide * .99f
        return if (scale >= .65f && !two) print(text, size * min(1f, scale), title, width, 1, center) else print(text, size * .8f, title, width, 2, center)
    }

    private val title = when {
        words.language == "zh-Hans" -> face("LXGWWenKaiGB-Medium.ttc", Typeface.SERIF)
        words.language in InkType.latinLanguages -> face("InstrumentSerif-Regular.ttf", Typeface.SERIF)
        else -> Typeface.DEFAULT
    }
    private val body = when {
        words.language == "zh-Hans" -> face("LXGWWenKaiGB-Regular.ttc", Typeface.DEFAULT)
        words.language in InkType.latinLanguages -> face("InstrumentSans-Regular.ttf", Typeface.DEFAULT)
        else -> Typeface.DEFAULT
    }
    private fun face(file: String, instead: Typeface) = runCatching { Typeface.createFromAsset(context.assets, "Fonts/$file") }.getOrDefault(instead)

    private fun paint(size: Float, face: Typeface) = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
        color = Color.WHITE; typeface = face
        // Larger with the reader's own type size, as far as a widget has room for it.
        textSize = min(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, size, metrics), size * metrics.density * 1.5f)
    }

    private fun print(text: String, size: Float, face: Typeface, width: Float, lines: Int, center: Boolean): Bitmap {
        val paint = paint(size, face); val room = max(1, (width * density).toInt())
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, room).setMaxLines(lines).setEllipsize(TextUtils.TruncateAt.END)
            .setTextDirection(if (words.isRTL) TextDirectionHeuristics.RTL else TextDirectionHeuristics.FIRSTSTRONG_LTR)
            .setAlignment(if (center) Layout.Alignment.ALIGN_CENTER else Layout.Alignment.ALIGN_NORMAL)
            .setLineSpacing(0f, 1.08f).setIncludePad(false)
            .apply { if (Build.VERSION.SDK_INT >= 28) setUseLineSpacingFromFallbacks(true) }
            .apply { if (Build.VERSION.SDK_INT >= 29) setBreakStrategy(LineBreaker.BREAK_STRATEGY_BALANCED) }.build()
        val shown = 0 until layout.lineCount
        // Slanted and Arabic letters reach a little past their own width, and below their line.
        val slack = 2 * density
        val left = max(0f, shown.minOf(layout::getLineLeft) - slack); val right = min(room.toFloat(), shown.maxOf(layout::getLineRight) + slack)
        return createBitmap(max(1, ceil(right - left).toInt()), layout.height + slack.toInt()).apply {
            density = metrics.densityDpi
            Canvas(this).apply { translate(-left, 0f); layout.draw(this) }
        }
    }

    private fun glass(night: Boolean, side: Int): Bitmap = prints.getOrPut("$night:$side") {
        val print = drink?.takeIf { isFull }?.let { recipe ->
            if (night && CoastArt.original(recipe) != null) LampPlate.load(context, recipe.id, small = side <= 300) else CoastPrint.load(context, recipe, small = side <= 220)
        } ?: CoastArt.load(context, "Coast/glass-${(drink?.glass ?: Glassware.coupe).name}.webp")
        createBitmap(side, side).apply {
            density = metrics.densityDpi
            val art = print?.asAndroidBitmap() ?: return@apply
            val brush = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            if (!isFull) { brush.colorFilter = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(0f) }); brush.alpha = if (night) 204 else 184 }
            val scale = side / max(art.width, art.height).toFloat()
            val x = (side - art.width * scale) / 2; val y = (side - art.height * scale) / 2
            Canvas(this).drawBitmap(art, null, RectF(x, y, x + art.width * scale, y + art.height * scale), brush)
        }
    }

    private fun RemoteViews.ink(id: Int, day: Int, night: Int) {
        if (turns) setColorInt(id, "setColorFilter", day, night) else setInt(id, "setColorFilter", if (nightNow) night else day)
    }

    companion object {
        val LINES = listOf(R.id.widget_label, R.id.widget_name, R.id.widget_english, R.id.widget_tagline)
        private const val PADDING = 14f
        private const val GAP = 14f
        /** Pixels a side: sharp on any phone, and well inside what a launcher may be handed. */
        private const val LARGEST = 420
        // `InkColors.day` and `InkColors.night`.
        private const val INK = 0xFF193C33.toInt(); private const val INK_NIGHT = 0xFFF4EBDD.toInt()
        private const val SOFT = 0xFF68695B.toInt(); private const val SOFT_NIGHT = 0xFFBDB8A8.toInt()
        private const val ACCENT = 0xFFAE4028.toInt(); private const val ACCENT_NIGHT = 0xFFFF9673.toInt()
    }
}
