package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.*
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*
import kotlin.math.*

/** Prints 色域. The paint itself is `ColourField`; here it is spread over the page and the glasses are set into it. By the processor, so it looks the same on every device. */
internal object FieldEasel {
    /** How far the light of a glass reaches past its picture, in 1/1080 of the page's width. */
    private const val AIR = 40

    /** `cup` lends one drink's picture at a time, with where the whole of it lies in page widths. */
    fun paint(job: PrintJob.Field, width: Int, hurry: Boolean = false, keep: () -> Unit = {}, cup: (Int) -> Pair<Bitmap, RectF>): Pair<Bitmap, List<Pigment>> {
        val height = (width * job.height).roundToInt(); val field = ColourField(job, width, hurry, keep)
        val page = createBitmap(width, height); val canvas = Canvas(page); val smooth = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
        val film = createBitmap(field.width, field.height).also { it.setPixels(field.pixels(), 0, field.width, 0, 0, field.width, field.height) }
        canvas.drawBitmap(film, null, RectF(0f, 0f, width.toFloat(), height.toFloat()), smooth); film.recycle()
        keep()
        if (!hurry) IntArray(width * height).let { all ->
            page.getPixels(all, 0, width, 0, 0, width, height); ColourField.tooth(all, width, job.calm); page.setPixels(all, 0, width, 0, 0, width, height)
        }
        val scale = width / 1080f; val pad = AIR * scale
        job.cups.forEachIndexed { i, body ->
            keep()
            val left = (body.x * width - pad).toFloat(); val top = (body.y * width - pad).toFloat(); val w = ceil(body.width * width + pad * 2).toInt(); val h = ceil(body.height * width + pad * 2).toInt()
            val (picture, at) = cup(i); val glass = createBitmap(w, h)
            Canvas(glass).drawBitmap(picture, null, RectF(at.left * width - left, at.top * width - top, at.right * width - left, at.bottom * width - top), smooth)
            val ink = IntArray(w * h); glass.getPixels(ink, 0, w, 0, 0, w, h)
            ColourField.shine(ink, w, h, scale)
            glass.setPixels(ink, 0, w, 0, 0, w, h); canvas.drawBitmap(glass, left, top, smooth); glass.recycle()
        }
        return page to field.inks()
    }
}
