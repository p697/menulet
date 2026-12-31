package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.*
import androidx.compose.ui.graphics.asImageBitmap
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*
import kotlin.math.*

/**
 * The four wet paintings without a graphics device: the same places, the same colours, laid flat with soft edges instead of
 * running. Nobody should see it on a sound phone, and a page is never blank on any other.
 */
internal object PlainPaint {
    fun paint(order: PrintOrder, plan: PrintPlan, width: Int): PigmentPress.Sheet {
        val height = (width * order.height).toInt(); val image = createBitmap(width, height); val page = Canvas(image)
        val inks = when (val job = plan.job) {
            is PrintJob.Dusk -> { sky(image, order, plan); order.drinks.indices.map { i -> plan.marks[i].let { ink(image, it) } } }
            is PrintJob.Swatch -> { drops(page, order, plan, width.toFloat()); emptyList() }
            is PrintJob.Light -> { shadows(page, order, plan, width.toFloat()); emptyList() }
            is PrintJob.Room -> { room(page, job, width.toFloat(), height.toFloat()); emptyList() }
            else -> emptyList()
        }
        return PigmentPress.Sheet(image.asImageBitmap(), inks, plain = true)
    }

    private fun tones(drink: PrintDrink) = MenuPigments.pigment(drink.colors.last(), drink) to MenuPigments.pigment(drink.colors.first(), drink)

    private fun ink(image: Bitmap, mark: PrintMark): Pigment {
        val c = image.getPixel(image.width / 3, (mark.y * image.width).toInt().coerceIn(0, image.height - 1))
        val light = Pigment((c shr 16 and 255) / 255.0, (c shr 8 and 255) / 255.0, (c and 255) / 255.0).relativeLuminance
        return if (light > .3) MenuPigments.ink else Pigment.of("#FFFCF0")
    }

    /** Bands of colour one over the other, each edge a slow wave. */
    private fun sky(image: Bitmap, order: PrintOrder, plan: PrintPlan) {
        val w = image.width; val h = image.height; val dice = PigmentDice(order.seed); val turn = DoubleArray(4) { dice.next() * 6.28 }
        val stops = plan.marks.sortedBy { it.y }.flatMap { mark ->
            val (high, low) = tones(order.drinks[mark.drink]); val half = mark.height * .32
            listOf((mark.y - half) * w to high, (mark.y + half) * w to low)
        }
        val row = IntArray(w)
        for (y in 0 until h) {
            for (x in 0 until w) {
                val u = x / w.toDouble(); val at = y + w * (.016 * sin(u * 5 + turn[0] + y * 6.0 / h) + .008 * sin(u * 13 + turn[1]) + .004 * sin(u * 31 + turn[2]))
                val next = stops.indexOfFirst { it.first > at }
                val color = when (next) {
                    -1 -> stops.last().second
                    0 -> stops.first().second
                    else -> { val (a, from) = stops[next - 1]; val (b, to) = stops[next]; val t = ((at - a) / max(1.0, b - a)).coerceIn(0.0, 1.0); from.mix(to, t * t * (3 - 2 * t)) }
                }
                row[x] = color.argb()
            }
            image.setPixels(row, 0, w, 0, y, w, 1)
        }
    }

    /** A round drop behind every name, a little darker where it dried last. */
    private fun drops(page: Canvas, order: PrintOrder, plan: PrintPlan, w: Float) {
        order.ground?.let { page.drawColor(it.argb()) }
        val dice = PigmentDice(order.seed); val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        for (mark in plan.marks) {
            val (high, low) = tones(order.drinks[mark.drink]); val r = (max(mark.width, mark.height * 1.6) * .62).toFloat() * w; val x = mark.x.toFloat() * w; val y = mark.y.toFloat() * w
            val a = dice.next() * 6.28; val b = dice.next() * 6.28
            val drop = Path()
            for (i in 0 until 90) {
                val t = i / 90.0 * 2 * PI; val reach = r * (1 + .035 * sin(t * 3 + a) + .022 * sin(t * 5 + b)).toFloat()
                val px = x + cos(t).toFloat() * reach; val py = y + sin(t).toFloat() * reach * .92f
                if (i == 0) drop.moveTo(px, py) else drop.lineTo(px, py)
            }
            drop.close()
            paint.style = Paint.Style.FILL; paint.shader = LinearGradient(x, y - r, x, y + r, high.argb(.8), low.argb(.88), Shader.TileMode.CLAMP); page.drawPath(drop, paint)
            paint.style = Paint.Style.STROKE; paint.shader = null; paint.color = low.argb(.35); paint.strokeWidth = w * .004f; page.drawPath(drop, paint)
        }
    }

    /** The colour of a drink falling across a cloth, away from the foot of its glass. */
    private fun shadows(page: Canvas, order: PrintOrder, plan: PrintPlan, w: Float) {
        page.drawColor(Pigment.of("#F7F1E3").argb())
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        plan.marks.forEachIndexed { i, mark ->
            val (high, low) = tones(order.drinks[mark.drink]); val box = order.drinks[mark.drink].box; val plate = plan.plates[i]
            val fromX = (plate.x + plate.width * box.cx).toFloat() * w; val fromY = (plate.y + plate.height * box.foot).toFloat() * w
            val toX = mark.x.toFloat() * w; val toY = mark.y.toFloat() * w; val long = hypot(toX - fromX, toY - fromY) + mark.width.toFloat() * w * .62f
            val near = (plate.width * (box.right - box.left)).toFloat() * w * .3f; val far = max(near, mark.height.toFloat() * w * .75f)
            page.save()
            page.translate(fromX, fromY); page.rotate(Math.toDegrees(atan2(toY - fromY, toX - fromX).toDouble()).toFloat())
            paint.shader = LinearGradient(0f, 0f, long, 0f, intArrayOf(low.argb(.75), low.argb(.6), high.argb(.45), high.argb(.0)), floatArrayOf(0f, .4f, .85f, 1f), Shader.TileMode.CLAMP)
            page.drawPath(Path().apply { moveTo(0f, -near); lineTo(long, -far); lineTo(long, far); lineTo(0f, near); close() }, paint)
            page.restore()
        }
    }

    /** A wall, a table, and something dark right under every glass. */
    private fun room(page: Canvas, job: PrintJob.Room, w: Float, h: Float) {
        val a = job.values; fun color(from: Int, alpha: Double = 1.0) = Pigment(a[from].toDouble(), a[from + 1].toDouble(), a[from + 2].toDouble()).argb(alpha)
        val horizon = a[1] * w; val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        page.drawColor(color(15))
        paint.color = color(12); page.drawRect(0f, 0f, w, horizon, paint)
        paint.shader = RadialGradient(if (a[3] > 0) w * .1f else w * .9f, horizon * .35f, w * .9f, color(18, .6), color(18, 0.0), Shader.TileMode.CLAMP); page.drawRect(0f, 0f, w, horizon, paint)
        paint.shader = LinearGradient(0f, horizon, 0f, h, color(12, .28), color(12, 0.0), Shader.TileMode.CLAMP); page.drawRect(0f, horizon, w, h, paint)
        job.seats.forEachIndexed { i, seat ->
            val box = job.drinks[i].box; val r = ((box.right - box.left) * seat.side).toFloat() * w * (if (seat.stem) .3f else .42f); val x = seat.x.toFloat() * w; val y = seat.foot.toFloat() * w
            page.save(); page.translate(x, y); page.scale(1f, .24f)
            paint.shader = RadialGradient(0f, 0f, r * 1.5f, 0x66334440, 0x00334440, Shader.TileMode.CLAMP); page.drawCircle(0f, 0f, r * 1.5f, paint)
            page.restore()
        }
    }
}
