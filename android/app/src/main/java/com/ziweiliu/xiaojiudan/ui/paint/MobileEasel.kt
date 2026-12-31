package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.*
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*
import kotlin.math.*

/** Prints 悬: the wire and the leaves as `MobilePage` bent them, and the glasses in front. By the processor, so it looks the same on every device. */
internal object MobileEasel {
    /** `cup` lends one drink's picture at a time, with where the whole of it lies in page widths. */
    fun paint(job: PrintJob.Mobile, width: Int, keep: () -> Unit = {}, cup: (Int) -> Pair<Bitmap, RectF>): Bitmap {
        val page = createBitmap(width, (width * job.height).roundToInt()); val canvas = Canvas(page); val pen = Paint(Paint.ANTI_ALIAS_FLAG).apply { strokeCap = Paint.Cap.ROUND }
        canvas.drawColor(job.ground.argb())
        canvas.save(); (width / 1080f).let { canvas.scale(it, it) }
        for (mark in job.marks) {
            pen.color = mark.color.argb(); pen.style = Paint.Style.FILL
            when (mark) {
                is MobileMark.Blade -> canvas.drawPath(Path().apply { mark.outline.forEachIndexed { i, p -> if (i == 0) moveTo(p.x.toFloat(), p.y.toFloat()) else lineTo(p.x.toFloat(), p.y.toFloat()) }; close() }, pen)
                is MobileMark.Line -> { pen.color = mark.color.argb(mark.alpha); pen.strokeWidth = mark.weight.toFloat(); canvas.drawLine(mark.from.x.toFloat(), mark.from.y.toFloat(), mark.to.x.toFloat(), mark.to.y.toFloat(), pen) }
                is MobileMark.Dot -> canvas.drawCircle(mark.at.x.toFloat(), mark.at.y.toFloat(), mark.radius.toFloat(), pen)
                is MobileMark.Eye -> { pen.style = Paint.Style.STROKE; pen.strokeWidth = mark.weight.toFloat(); canvas.drawCircle(mark.at.x.toFloat(), mark.at.y.toFloat(), mark.radius.toFloat(), pen) }
            }
        }
        canvas.restore()
        val smooth = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG); val unit = width.toFloat()
        for (i in job.cups.indices) { keep(); val (picture, at) = cup(i); canvas.drawBitmap(picture, null, RectF(at.left * unit, at.top * unit, at.right * unit, at.bottom * unit), smooth) }
        return page
    }
}
