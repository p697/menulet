package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.*
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*
import kotlin.math.*

/** Prints 孟菲斯: the shapes as `MemphisPage` cut them, and the glasses in flat inks with a black line. By the processor, so it looks the same on every device. */
internal object MemphisEasel {
    /** The yellow head of a page, over everything else. */
    private const val HEAD = 2

    /** `cup` lends one drink's picture at a time, with where the whole of it lies in page widths. */
    fun paint(job: PrintJob.Memphis, width: Int, keep: () -> Unit = {}, cup: (Int) -> Pair<Bitmap, RectF>): Bitmap {
        val page = createBitmap(width, (width * job.height).roundToInt()); val canvas = Canvas(page); canvas.drawColor(job.ground.argb()); val scale = width / 1080f
        fun lay(marks: List<MemphisMark>) { canvas.save(); canvas.scale(scale, scale); marks.forEach { lay(canvas, it) }; canvas.restore() }
        lay(job.marks.dropLast(HEAD))
        for (i in job.cups.indices) {
            keep()
            // Only the painted part of the picture is printed, with film around it for the line and the shadow.
            val (picture, at) = cup(i); val body = job.cups[i]; val air = MemphisGlass.AIR * scale; val left = floor(body.x * width - air).toInt(); val top = floor(body.y * width - air).toInt()
            val film = createBitmap(ceil(body.right * width + air).toInt() - left, ceil(body.bottom * width + air).toInt() - top); val w = film.width; val h = film.height
            Canvas(film).drawBitmap(picture, null, RectF(at.left * width - left, at.top * width - top, at.right * width - left, at.bottom * width - top), Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
            val pixels = IntArray(w * h); film.getPixels(pixels, 0, w, 0, 0, w, h); keep(); MemphisGlass.print(pixels, w, h, scale.toDouble()); film.setPixels(pixels, 0, w, 0, 0, w, h)
            canvas.drawBitmap(film, left.toFloat(), top.toFloat(), null); film.recycle()
        }
        lay(job.marks.takeLast(HEAD))
        return page
    }

    /** One shape or squiggle, on a canvas that counts in 1/1080 of the page's width. */
    fun lay(canvas: Canvas, mark: MemphisMark) {
        val pen = Paint(Paint.ANTI_ALIAS_FLAG)
        fun path(points: List<Spot>, closed: Boolean) = Path().apply { points.forEachIndexed { i, p -> if (i == 0) moveTo(p.x.toFloat(), p.y.toFloat()) else lineTo(p.x.toFloat(), p.y.toFloat()) }; if (closed) close() }
        fun line(points: List<Spot>, weight: Double) { pen.style = Paint.Style.STROKE; pen.strokeCap = Paint.Cap.ROUND; pen.strokeJoin = Paint.Join.ROUND; pen.strokeWidth = weight.toFloat(); canvas.drawPath(path(points, false), pen); pen.style = Paint.Style.FILL }
        when (mark) {
            is MemphisMark.Worm -> { pen.color = mark.color.argb(); line(mark.line, mark.weight) }
            is MemphisMark.Shape -> {
                val outline = path(mark.outline, true); pen.color = mark.color.argb(); canvas.drawPath(outline, pen)
                if (mark.pattern.isEmpty()) return
                canvas.save(); canvas.clipPath(outline); pen.color = mark.ink.argb()
                for (print in mark.pattern) when (print) {
                    is MemphisMark.Block -> print.box.let { canvas.drawRect(it.x.toFloat(), it.y.toFloat(), it.right.toFloat(), it.bottom.toFloat(), pen) }
                    is MemphisMark.Dot -> canvas.drawCircle(print.at.x.toFloat(), print.at.y.toFloat(), print.radius.toFloat(), pen)
                    is MemphisMark.Curl -> line(print.line, print.weight)
                }
                canvas.restore()
            }
        }
    }
}
