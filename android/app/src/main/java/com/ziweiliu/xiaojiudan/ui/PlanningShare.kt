package com.ziweiliu.xiaojiudan.ui

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.FileProvider
import com.ziweiliu.xiaojiudan.core.L10n
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.File
import java.util.UUID
import kotlin.math.min
import kotlin.math.sqrt

@Composable internal fun PlanningShareButton(note: PlanningNote, enabled: Boolean = true) {
    val words = LocalWords.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var sharing by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    IconButton(enabled = enabled && !sharing, onClick = {
        sharing = true
        scope.launch {
            try {
                val file = PlanningNoteExporter.export(context, note, words)
                val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"; putExtra(Intent.EXTRA_STREAM, uri); putExtra(Intent.EXTRA_TEXT, note.text)
                    clipData = ClipData.newUri(context.contentResolver, note.title, uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                context.startActivity(Intent.createChooser(send, words.tr("分享")))
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { failed = true }
            finally { sharing = false }
        }
    }) { if (sharing) CircularProgressIndicator() else Icon(Icons.Outlined.Share, words.tr("分享")) }
    if (failed) AlertDialog(onDismissRequest = { failed = false }, title = { Text(words.tr("分享失败，请重试。")) },
        confirmButton = { TextButton(onClick = { failed = false }) { Text(words.tr("好")) } })
}

/** Complete, measured long-image export. The note never crops to the screen's scroll position. */
internal object PlanningNoteExporter {
    private val mutex = Mutex()
    private const val cacheBudget = 32L * 1024 * 1024
    internal data class MeasuredRow(val row: PlanningNoteRow, val title: StaticLayout, val detail: StaticLayout?, val height: Float)
    internal data class Layouts(val title: StaticLayout, val subtitle: StaticLayout, val rows: List<MeasuredRow>, val height: Float)
    private const val width = 440
    private const val margin = 28f
    internal fun layout(context: Context, note: PlanningNote, words: L10n): Layouts {
        val face = runCatching { Typeface.createFromAsset(context.assets, if (words.isChinese) "Fonts/LXGWWenKaiGB-Regular.ttc" else "Fonts/InstrumentSans-Regular.ttf") }.getOrDefault(Typeface.DEFAULT)
        fun measure(text: String, size: Float, bold: Boolean = false, available: Int = 384): StaticLayout {
            val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textSize = size; typeface = if (bold) Typeface.create(face, Typeface.BOLD) else face; color = Color.rgb(39, 47, 40) }
            return StaticLayout.Builder.obtain(text, 0, text.length, paint, available).setIncludePad(false)
                .setLineSpacing(3f, 1.08f).setTextDirection(if (words.isRTL) TextDirectionHeuristics.RTL else TextDirectionHeuristics.FIRSTSTRONG_LTR)
                .setAlignment(Layout.Alignment.ALIGN_NORMAL).build()
        }
        val title = measure(note.title, 34f, true)
        val subtitle = measure(note.subtitle, 17f)
        val rows = note.rows.map { row ->
            val inset = if (row.checkID == null) 0 else 28
            val main = measure(row.title, if (row.heading) 22f else 17f, row.heading, 384 - inset)
            val detail = row.detail?.let { measure(it, 15f, available = 384 - inset) }
            MeasuredRow(row, main, detail, main.height + (detail?.height?.plus(5) ?: 0) + if (row.heading) 26f else 16f)
        }
        return Layouts(title, subtitle, rows, margin * 2 + title.height + subtitle.height + 36 + rows.sumOf { it.height.toDouble() }.toFloat() + 34)
    }
    suspend fun export(context: Context, note: PlanningNote, words: L10n): File = mutex.withLock { withContext(Dispatchers.Default) {
        val directory = File(context.cacheDir, "exports/planning").apply { check(isDirectory || mkdirs()) }
        val now = System.currentTimeMillis()
        directory.listFiles().orEmpty().filter { it.isFile && it.name.startsWith("Menulet-plan-") && now - it.lastModified() > 86_400_000 }.forEach(File::delete)
        val remaining = cacheBudget - directory.listFiles().orEmpty().sumOf(File::length)
        check(remaining > 0)
        val layouts = layout(context, note, words)
        val scale = min(2f, min(sqrt(16_000_000.0 / (width * layouts.height)).toFloat(), 16000f / layouts.height))
        val bitmap = Bitmap.createBitmap((width * scale).toInt().coerceAtLeast(1), (layouts.height * scale).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        val file = File(directory, "Menulet-plan-${UUID.randomUUID()}.png")
        try {
            val canvas = Canvas(bitmap); canvas.scale(scale, scale); canvas.drawColor(Color.rgb(250, 247, 240))
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(47, 84, 61) }
            var y = margin
            fun text(layout: StaticLayout, x: Float, top: Float) { canvas.save(); canvas.translate(x, top); layout.draw(canvas); canvas.restore() }
            text(layouts.title, margin, y); y += layouts.title.height + 12
            text(layouts.subtitle, margin, y); y += layouts.subtitle.height + 24
            canvas.drawLine(margin, y - 12, width - margin, y - 12, paint)
            for (measured in layouts.rows) {
                currentCoroutineContext().ensureActive()
                if (measured.row.heading) y += 10
                val check = measured.row.checkID
                if (check != null) {
                    val center = if (words.isRTL) width - margin - 9 else margin + 9
                    paint.style = Paint.Style.STROKE; paint.strokeWidth = 1.2f
                    canvas.drawCircle(center, y + 11, 8f, paint)
                    if (check in note.checked) { canvas.drawLine(center - 4, y + 11, center - 1, y + 14, paint); canvas.drawLine(center - 1, y + 14, center + 5, y + 7, paint) }
                    paint.style = Paint.Style.FILL
                }
                val x = margin + if (check != null && !words.isRTL) 28 else 0
                text(measured.title, x, y)
                measured.detail?.let { text(it, x, y + measured.title.height + 5) }
                y += measured.height - if (measured.row.heading) 10 else 0
            }
            paint.textSize = 13f; paint.typeface = Typeface.create("sans-serif", Typeface.NORMAL)
            canvas.drawText("Menulet", margin, layouts.height - margin, paint)
            withContext(Dispatchers.IO) { file.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) } }
            check(file.length() <= remaining)
            currentCoroutineContext().ensureActive()
            file
        } catch (error: Throwable) { file.delete(); throw error }
        finally { bitmap.recycle() }
    } }
}
