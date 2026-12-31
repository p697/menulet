package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.*
import androidx.core.graphics.createBitmap
import androidx.core.graphics.scale
import com.ziweiliu.xiaojiudan.core.*
import kotlin.math.*

/** Prints 色幕. The dye is `CurtainPaint`; here the glasses are looked at for the light they let through, and set in front of it. By the processor, so it looks the same on every device. */
internal object CurtainEasel {
    /** `cup` lends one drink's picture at a time, with where the whole of it lies in page widths. */
    fun paint(job: PrintJob.Curtain, width: Int, hurry: Boolean = false, keep: () -> Unit = {}, cup: (Int) -> Pair<Bitmap, RectF>): Bitmap {
        val smooth = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
        /** The painted part of a drink's picture alone, `w` by `h`. */
        fun glass(i: Int, w: Int, h: Int): Bitmap {
            keep()
            val (picture, at) = cup(i); val body = job.cups[i]; val x = (w / body.width).toFloat(); val y = (h / body.height).toFloat(); val left = body.x.toFloat(); val top = body.y.toFloat()
            return createBitmap(w, h).also { Canvas(it).drawBitmap(picture, null, RectF((at.left - left) * x, (at.top - top) * y, (at.right - left) * x, (at.bottom - top) * y), smooth) }
        }
        val glasses = job.cups.indices.map { glass(it, max(1, (job.cups[it].width * width).roundToInt()), max(1, (job.cups[it].height * width).roundToInt())) }
        val n = CurtainPaint.FINE
        val films = glasses.map { whole ->
            // Halved step by step, or most of the picture would be passed over.
            var small = whole.scale(n * 4, n * 4); for (side in listOf(n * 2, n)) small = small.scale(side, side)
            IntArray(n * n).also { small.getPixels(it, 0, n, 0, 0, n, n) }
        }
        val height = (width * job.height).roundToInt(); val page = createBitmap(width, height)
        page.setPixels(CurtainPaint.hang(job, width, films, hurry, keep), 0, width, 0, 0, width, height)
        val canvas = Canvas(page)
        glasses.forEachIndexed { i, glass -> val body = job.cups[i]; canvas.drawBitmap(glass, null, RectF((body.x * width).toFloat(), (body.y * width).toFloat(), (body.right * width).toFloat(), (body.bottom * width).toFloat()), smooth); glass.recycle() }
        return page
    }
}
