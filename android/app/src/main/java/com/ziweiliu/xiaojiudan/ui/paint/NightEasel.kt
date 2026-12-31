package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.*
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*
import kotlin.math.*

/** Prints 夜场. The photograph is put together by `NightRoom`; here its glasses are cut to size. By the processor, so it looks the same on every device. */
internal object NightEasel {
    /** Air around a glass, in 1/1080 of the page's width. */
    private const val AIR = 8

    /** `cup` lends one drink at a time, with where it lies in page widths. */
    fun paint(job: PrintJob.Night, width: Int, hurry: Boolean = false, keep: () -> Unit = {}, cup: (Int) -> PigmentPlates.Lit): Bitmap {
        val smooth = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG); val pad = AIR * width / 1080.0
        val page = NightRoom.paint(job, width, hurry, keep) { i ->
            val body = job.cups[i]; val left = floor(body.x * width - pad).toInt(); val top = floor(body.y * width - pad).toInt()
            val w = ceil(body.width * width + pad * 2).toInt() + 1; val h = ceil(body.height * width + pad * 2).toInt() + 1; val lit = cup(i); val area = lit.area
            val at = RectF(area.left * width - left, area.top * width - top, area.right * width - left, area.bottom * width - top); val film = createBitmap(w, h); val canvas = Canvas(film)
            fun cut(from: Bitmap): IntArray { film.eraseColor(0); canvas.drawBitmap(from, null, at, smooth); return IntArray(w * h).also { film.getPixels(it, 0, w, 0, 0, w, h) } }
            val ink = cut(lit.ink); val cover = if (lit.cover === lit.ink) ink else cut(lit.cover); film.recycle()
            NightRoom.Glass(left, top, w, h, ink, cover)
        }
        return createBitmap(width, page.size / width).also { it.setPixels(page, 0, width, 0, 0, width, page.size / width) }
    }
}
