package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.*
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*

/** Prints 一笔. The paint is `ThickPaint`; here the glasses are set in front of it, with a thin shadow on it. By the processor, so it looks the same on every device. */
internal object ImpastoEasel {
    /** `cup` lends one drink's picture at a time, with where the whole of it lies in page widths. */
    fun paint(job: PrintJob.Impasto, width: Int, hurry: Boolean = false, keep: () -> Unit = {}, cup: (Int) -> Pair<Bitmap, RectF>): Bitmap {
        val table = ThickPaint(width, job.height * 1080, hurry, keep); job.paint.forEach(table::lay)
        val page = createBitmap(width, table.height); page.setPixels(table.dry(job.ground), 0, width, 0, 0, width, table.height)
        val canvas = Canvas(page); val smooth = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG); val unit = width.toFloat()
        val shade = Paint(smooth).apply { colorFilter = PorterDuffColorFilter(0xFF2E1A12.toInt(), PorterDuff.Mode.SRC_IN); alpha = 51 }
        for (i in job.cups.indices) {
            keep()
            val (picture, at) = cup(i); val frame = RectF(at.left * unit, at.top * unit, at.right * unit, at.bottom * unit)
            canvas.drawBitmap(picture, null, RectF(frame).apply { offset(7 * unit / 1080, 9 * unit / 1080) }, shade); canvas.drawBitmap(picture, null, frame, smooth)
        }
        return page
    }
}
