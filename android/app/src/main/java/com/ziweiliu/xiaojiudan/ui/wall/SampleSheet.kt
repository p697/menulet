package com.ziweiliu.xiaojiudan.ui.wall

import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import com.ziweiliu.xiaojiudan.core.MenuPosterStyle
import com.ziweiliu.xiaojiudan.core.MobileLeaf
import com.ziweiliu.xiaojiudan.core.Spot
import com.ziweiliu.xiaojiudan.ui.art.artColor

/** The samples of the paintings that bring their own ground, 78 by 100 (iOS `PictureThumbnail` and each sheet's `thumbnail`). */
internal class SampleSheet(private val page: DrawScope) {
    private fun fill(path: Path, color: String, alpha: Float = 1f) = page.drawPath(path, artColor(color), alpha)
    private fun block(x: Float, y: Float, w: Float, h: Float, color: String, alpha: Float = 1f) = page.drawRect(artColor(color), Offset(x, y), Size(w, h), alpha)
    private fun card(x: Float, y: Float, w: Float, h: Float, round: Float, color: String, alpha: Float) = page.drawRoundRect(artColor(color), Offset(x, y), Size(w, h), CornerRadius(round), alpha = alpha)
    private fun ground(color: String) = block(0f, 0f, 78f, 100f, color)
    private fun stroke(path: Path, color: String, width: Float) = page.drawPath(path, artColor(color), style = Stroke(width, cap = StrokeCap.Round, join = StrokeJoin.Round))
    private fun line(x0: Float, y0: Float, x1: Float, y1: Float, color: String, width: Float) = page.drawLine(artColor(color), Offset(x0, y0), Offset(x1, y1), width, StrokeCap.Round)
    private fun shape(vararg points: Pair<Float, Float>) = Path().apply { points.forEachIndexed { i, (x, y) -> if (i == 0) moveTo(x, y) else lineTo(x, y) }; close() }
    private fun bowl(x: Float, y: Float, scale: Float) = Path().apply { moveTo(x - 7 * scale, y); quadraticTo(x, y + 15 * scale, x + 7 * scale, y); close() }
    /** A coupe. `y` is the rim. */
    private fun glass(x: Float, y: Float, scale: Float, color: String, ink: String, width: Float) {
        fill(bowl(x, y, scale), color); stroke(bowl(x, y, scale), ink, width)
        line(x, y + 7.5f * scale, x, y + 16 * scale, ink, width)
        line(x - 4 * scale, y + 16 * scale, x + 4 * scale, y + 16 * scale, ink, width)
    }

    fun draw(style: MenuPosterStyle) = when (style) {
        MenuPosterStyle.field -> field()
        MenuPosterStyle.night -> night()
        MenuPosterStyle.curtain -> curtain()
        MenuPosterStyle.mobile -> mobile()
        MenuPosterStyle.impasto -> impasto()
        MenuPosterStyle.memphis -> memphis()
        else -> Unit
    }

    private class Band(val y: Float, val tall: Float, val color: String, val light: String)
    private fun field() {
        ground("#2A0E1E")
        for (band in listOf(Band(6f, 38f, "#B3282C", "#C94438"), Band(48f, 20f, "#A06C12", "#B88428"), Band(71f, 15f, "#34603A", "#4A7A4C"))) {
            for ((out, alpha) in listOf(2.5f to .25f, 1.2f to .35f, 0f to .6f, -1.2f to 1f)) card(7 - out, band.y - out, 64 + out * 2, band.tall + out * 2, 4 + out, band.color, alpha)
            for (inset in listOf(4f, 7f)) card(7 + inset * 1.6f, band.y + inset * .7f, 64 - inset * 3.2f, band.tall - inset * 1.4f, 5f, band.light, .35f)
        }
        glass(39f, 13f, 1.7f, "#FBE3A6", "#FFF1DC", 1.3f)
        block(9f, 91f, 26f, 3.4f, "#FFF1DC")
    }

    private fun night() {
        page.drawRect(Brush.verticalGradient(listOf(artColor("#0A2A22"), artColor("#0C2A22"), artColor("#061410")), 0f, 100f), size = Size(78f, 100f))
        val lamp = artColor("#C08A3C")
        page.drawRect(Brush.radialGradient(listOf(lamp.copy(alpha = .55f), lamp.copy(alpha = 0f)), Offset(39f, 58f), 40f), size = Size(78f, 100f))
        stroke(Path().apply { arcTo(Rect(Offset(39f, 60f), 31f), 158f, 224f, true) }, "#DDBF85", .8f)
        line(24f, 10f, 54f, 10f, "#F6EBD2", 2.6f); line(24f, 17f, 54f, 17f, "#DDBF85", 1f)
        block(0f, 72f, 78f, 28f, "#061410", .75f)
        glass(27f, 41f, 1.75f, "#C9D27A", "#F6EBD2", .8f); glass(54f, 41f, 1.75f, "#8E4A1E", "#F6EBD2", .8f)
        block(31f, 61f, 17f, 20f, "#143029"); block(32f, 66f, 15f, 12f, "#E04A22")
        stroke(shape(31f to 61f, 48f to 61f, 48f to 81f, 31f to 81f), "#F6EBD2", .8f)
    }

    private fun curtain() {
        ground("#F7F1E4")
        listOf(Triple("#F4E79C", "#DFC546", 62f), Triple("#F2836C", "#CF4634", 44f), Triple("#9BD0B8", "#4B997F", 58f)).forEachIndexed { i, (cloth, floor, y) ->
            val x = i * 26.3f
            block(x, 0f, 25.4f, 80f, cloth); block(x, y, 25.4f, 80 - y, floor)
            line(x + 12.7f, 7f, x + 12.7f, if (i == 1) 15f else 21f, "#2B2320", 3f)
        }
        glass(39f, 26f, 1.35f, "#C7301F", "#FFFBF1", 1.2f)
        line(8f, 90f, 42f, 90f, "#1D2A26", 4f)
    }

    private fun mobile() {
        ground("#F3ECDD")
        val ink = "#17171A"
        fun bow(x0: Float, y0: Float, x1: Float, y1: Float, top: Float, width: Float) = stroke(Path().apply { moveTo(x0, y0); quadraticTo((x0 + x1) / 2 - 3, top, x1, y1) }, ink, width)
        fun leaf(form: MobileLeaf, x: Double, y: Double, long: Double, degrees: Double, color: String) =
            fill(shape(*form.outline(Spot(x, y), long, degrees).map { it.x.toFloat() to it.y.toFloat() }.toTypedArray()), color)
        fun hung(x: Float, top: Float, rim: Float, half: Float, color: String) {
            line(x, top, x, rim - 6, ink, .8f); line(x - half, rim, x, rim - 6, ink, .8f); line(x + half, rim, x, rim - 6, ink, .8f)
            glass(x, rim, half / 7, color, ink, 1f)
        }
        line(34f, 0f, 34f, 9f, ink, .8f)
        bow(20f, 17f, 56f, 15f, 2f, 1.7f); bow(40f, 29f, 66f, 27f, 11f, 1.4f)
        line(56f, 15f, 55f, 19f, ink, .8f)
        leaf(MobileLeaf.fin, 58.0, 9.0, 18.0, 4.0, "#E0301E")
        hung(20f, 17f, 34f, 11f, "#D8402C"); hung(66f, 27f, 50f, 8.5f, "#E9A13B")
        line(40f, 29f, 40f, 50f, ink, .8f)
        leaf(MobileLeaf.pebble, 40.0, 49.0, 17.0, 94.0, ink); leaf(MobileLeaf.petal, 21.0, 66.0, 9.0, 172.0, "#F5B31B")
        stroke(Path().apply { moveTo(31f, 9f); cubicTo(34f, 42f, 34f, 66f, 20f, 66f) }, ink, .8f)
        block(7f, 83f, 47f, 9f, "#E0301E")
    }

    private fun impasto() {
        ground("#F3EDE1"); block(8f, 8f, 46f, 8f, "#141416")
        // Hair by hair, each running dry in its own place.
        listOf("#B8301F" to 58f, "#D2402B" to 72f, "#C93824" to 64f, "#D2402B" to 75f, "#E0604A" to 52f, "#C93824" to 68f, "#B8301F" to 56f, "#D2402B" to 73f, "#E0604A" to 60f, "#B8301F" to 70f).forEachIndexed { i, (color, end) ->
            val y = i * 3.4f - 15.5f
            stroke(Path().apply { moveTo(8 + kotlin.math.abs(y) * .35f, 64 + y); cubicTo(26f, 36 + y, 46f, 64 + y, end, 46 + y * 1.1f) }, color, 2.3f)
        }
        fill(bowl(37f, 38f, 2f), "#FFF3E2", .92f); glass(37f, 38f, 2f, "#F6C05A", "#141416", 1.3f)
        fill(shape(21f to 81f, 55f to 79f, 55.5f to 88f, 21.5f to 90f), "#141416")
    }

    private fun memphis() {
        val ink = "#14121A"
        ground("#FCE4E0"); page.drawOval(artColor("#3D5AF1"), Offset(13f, 20f), Size(52f, 52f))
        fill(shape(0f to 0f, *Array(7) { it * 13f to if (it % 2 == 0) 14f else 22f }, 78f to 0f), "#FFC93C")
        for ((x, y) in listOf(8f to 34f, 69f to 30f, 6f to 78f, 71f to 74f)) stroke(Path().apply { moveTo(x - 3, y - 5); lineTo(x + 2, y - 2); lineTo(x - 2, y + 2); lineTo(x + 3, y + 5) }, ink, 1.8f)
        glass(39f, 34f, 2f, "#F6E27A", ink, 1.4f)
        block(24f, 66f, 30f, 4f, "#FF5A4E"); block(27f, 70f, 24f, 10f, "#FFFDF8")
        for (i in 0 until 4) block(27f + i * 7, 70f, 3f, 10f, ink)
        line(26f, 87f, 52f, 87f, ink, 3f)
    }
}
