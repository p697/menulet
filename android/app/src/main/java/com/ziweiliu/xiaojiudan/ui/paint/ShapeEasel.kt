package com.ziweiliu.xiaojiudan.ui.paint

import android.graphics.*
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*
import kotlin.math.*

/** Draws 几何: the tiles of `ShapePage`, and in each the glass that `ShapeCup` describes (iOS `ShapeSheet.paint`, `ShapeCup.draw`). */
internal object ShapeEasel {
    fun paint(job: PrintJob.Shapes, width: Int): Bitmap {
        val image = createBitmap(width, (width * job.height).roundToInt()); val page = Canvas(image); val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        page.drawColor(ShapePage.ground.argb())
        page.scale(width / 1080f, width / 1080f)
        for (tile in job.tiles) {
            val box = tile.box.let { RectF(it.x.toFloat(), it.y.toFloat(), it.right.toFloat(), it.bottom.toFloat()) }; val wall = RectF(box.left, box.top, box.right, tile.foot.toFloat())
            fill.color = tile.ground.argb(); page.drawRect(box, fill)
            fun glass(ground: Pigment) = Glass(page, tile.cup, ground).draw(tile.axis, tile.foot, job.size)
            glass(tile.ground)
            // Across the cut every line changes from ink to cream or back. As one layer, or the edge of the cut would show
            // through the drink as a hairline.
            val cut = Path().apply {
                fillType = Path.FillType.EVEN_ODD
                tile.cuts.forEach { piece ->
                    when (piece) {
                        is ShapePage.Cut.Disc -> addCircle(piece.x.toFloat(), piece.y.toFloat(), piece.r.toFloat(), Path.Direction.CW)
                        is ShapePage.Cut.Polygon -> { piece.points.forEachIndexed { i, (x, y) -> if (i == 0) moveTo(x.toFloat(), y.toFloat()) else lineTo(x.toFloat(), y.toFloat()) }; close() }
                        is ShapePage.Cut.Niche -> {
                            val r = piece.r.toFloat(); val x = piece.x.toFloat(); val y = piece.y.toFloat()
                            moveTo(x - r, piece.foot.toFloat()); lineTo(x - r, y); arcTo(RectF(x - r, y - r, x + r, y + r), 180f, 180f); lineTo(x + r, piece.foot.toFloat()); close()
                        }
                    }
                }
            }
            page.saveLayer(wall, null)
            page.drawRect(wall, fill.apply { color = tile.cut.argb() })
            glass(tile.cut)
            val outside = Path().apply { addRect(RectF(wall).apply { inset(-4f, -4f) }, Path.Direction.CW); op(cut, Path.Op.DIFFERENCE) }
            page.drawPath(outside, Paint(Paint.ANTI_ALIAS_FLAG).apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_OUT) })
            page.restore()
            if (tile.stepped) page.drawRect(box.left, tile.foot.toFloat(), box.right, box.bottom, fill.apply { color = ShapeCup.ink.argb() })
        }
        return image
    }

    /** One drink alone on clear film, cut close: for a page that wants a picture of a drink nobody painted, seen against `behind`. */
    fun cup(drink: PrintDrink, height: Int, behind: Pigment = Pigment.of("#22338F")): Bitmap {
        val cup = ShapeCup(drink.glass, drink.ice, drink.garnish, drink.colors, drink.look)
        // Its line is drawn half outside its measure, and further where two sides meet at a point.
        val air = PEN * 1.6; val size = height / (cup.tall + cup.top + air * 2); val image = createBitmap(max(1, ((cup.half * 2 + cup.left + cup.right + air * 2) * size).roundToInt()), height)
        Glass(Canvas(image), cup, behind).draw((cup.half + cup.left + air) * size, height - air * size, size)
        return image
    }

    private const val PEN = .0135

    private class Glass(val page: Canvas, val cup: ShapeCup, val ground: Pigment) {
        private val v = cup.vessel
        private val line = ShapeCup.line(ground)
        private val pen = PEN
        private val top = -v.tall
        private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeJoin = Paint.Join.MITER; strokeCap = Paint.Cap.BUTT }
        private val body = outline()

        private fun block(x: Double, y: Double, w: Double, h: Double, color: Pigment, alpha: Double = 1.0) =
            page.drawRect(x.toFloat(), y.toFloat(), (x + w).toFloat(), (y + h).toFloat(), fill.apply { this.color = color.argb(alpha) })
        private fun disc(x: Double, y: Double, r: Double, color: Pigment, alpha: Double = 1.0) = page.drawCircle(x.toFloat(), y.toFloat(), r.toFloat(), fill.apply { this.color = color.argb(alpha) })
        private fun fill(path: Path, color: Pigment, alpha: Double = 1.0) = page.drawPath(path, fill.apply { this.color = color.argb(alpha) })
        private fun edge(path: Path, color: Pigment = line, width: Double = pen) = page.drawPath(path, stroke.apply { this.color = color.argb(); strokeWidth = width.toFloat() })
        private fun rod(x0: Double, y0: Double, x1: Double, y1: Double, width: Double, color: Pigment) =
            page.drawLine(x0.toFloat(), y0.toFloat(), x1.toFloat(), y1.toFloat(), stroke.apply { this.color = color.argb(); strokeWidth = width.toFloat() })
        private fun round(x: Double, y: Double, r: Double) = RectF((x - r).toFloat(), (y - r).toFloat(), (x + r).toFloat(), (y + r).toFloat())
        private fun circle(x: Double, y: Double, r: Double) = Path().apply { addCircle(x.toFloat(), y.toFloat(), r.toFloat(), Path.Direction.CW) }
        private fun polygon(vararg at: Pair<Double, Double>) = Path().apply { at.forEachIndexed { i, (x, y) -> if (i == 0) go(x, y) else to(x, y) }; close() }
        private fun Path.go(x: Double, y: Double) = moveTo(x.toFloat(), y.toFloat())
        private fun Path.to(x: Double, y: Double) = lineTo(x.toFloat(), y.toFloat())
        /** In degrees, clockwise from the right as the page shows it. */
        private fun Path.arc(x: Double, y: Double, r: Double, from: Double, sweep: Double) = arcTo(round(x, y, r), from.toFloat(), sweep.toFloat())
        private fun Path.curve(a: Double, b: Double, c: Double, d: Double, x: Double, y: Double) = cubicTo(a.toFloat(), b.toFloat(), c.toFloat(), d.toFloat(), x.toFloat(), y.toFloat())

        private fun outline() = Path().apply {
            /** Straight sides, wider at the rim. */
            fun tumbler(top: Double, foot: Double) { go(-top, -v.tall); to(top, -v.tall); to(foot, 0.0); to(-foot, 0.0); close() }
            /** A ball with its top cut off. */
            fun ball(r: Double, mouth: Double) { val a = Math.toDegrees(asin(mouth / r)); arc(0.0, ShapeCup.ball(r, mouth, v.tall), r, -90 + a, 360 - a * 2); close() }
            /** Straight down from the rim, then round. */
            fun bell(half: Double, straight: Double, round: Double) {
                val y = -v.tall + straight
                go(-half, -v.tall); to(half, -v.tall); to(half, y)
                arcTo(RectF(-half.toFloat(), (y - round).toFloat(), half.toFloat(), (y + round).toFloat()), 0f, 180f); close()
            }
            when (cup.glass) {
                Glassware.coupe -> bell(.33, .02, .33)
                Glassware.martini -> { go(-.36, -1.0); to(.36, -1.0); to(0.0, -.55); close() }
                Glassware.nickAndNora -> bell(.225, .16, .225)
                Glassware.margarita -> {
                    val r = .185; val inner = .165
                    go(-.365, top); to(.365, top); arc(.365 - r, top, r, 0.0, 90.0); to(inner, top + r); arc(0.0, top + r, inner, 0.0, 180.0)
                    to(-.365 + r, top + r); arc(-.365 + r, top, r, 90.0, 90.0); close()
                }
                Glassware.wine -> ball(.285, .215)
                Glassware.snifter -> ball(.315, .2)
                Glassware.flute -> bell(.125, .4, .24)
                Glassware.hurricane -> {
                    go(-.21, -1.06); to(.21, -1.06); curve(.205, -.92, .145, -.86, .145, -.72); curve(.145, -.58, .2, -.52, .2, -.38); arc(0.0, -.38, .2, 0.0, 180.0)
                    curve(-.2, -.52, -.145, -.58, -.145, -.72); curve(-.145, -.86, -.205, -.92, -.21, -1.06); close()
                }
                Glassware.rocks -> tumbler(.3, .265)
                Glassware.highball -> tumbler(.205, .18)
                Glassware.collins -> tumbler(.17, .17)
                Glassware.shot -> tumbler(.165, .12)
                Glassware.copperMug -> tumbler(.27, .27)
                Glassware.julep -> tumbler(.25, .185)
                Glassware.teacup -> bell(.32, .03, .32)
                Glassware.irishCoffee -> { go(-.19, -.92); to(.19, -.92); to(.15, -.38); arc(0.0, -.38, .15, 0.0, 180.0); close() }
                Glassware.tiki -> { go(-.2, -.88); to(.2, -.88); quadTo(.29f, -.4f, .17f, 0f); to(-.17, 0.0); quadTo(-.29f, -.4f, -.2f, -.88f); close() }
            }
        }

        fun draw(x: Double, foot: Double, size: Double) {
            page.save()
            page.translate(x.toFloat(), foot.toFloat()); page.scale(size.toFloat(), size.toFloat())
            v.ring?.let { (cx, cy, r) ->
                val loop = circle(cx, cy, r)
                edge(loop, line, .055 + pen * 2); edge(loop, v.wall?.let(ShapeCup::shade) ?: ShapeCup.clear(ground), .055)
            }
            if (v.stem) {
                block(-.0105, v.floor - .01, .021, -v.floor, line)
                fill(Path().apply { val r = v.foot.toFloat(); arcTo(RectF(-r, -r * .26f, r, r * .26f), 180f, 180f); close() }, line)
            } else if (v.foot > 0) {
                block(-v.foot, v.floor - .02, v.foot * 2, -v.floor + .02, line)
                block(-v.half - .06, -.03, v.half * 2 + .12, .03, line)
            }
            if (cup.ice == Ice.crushed && v.wall != null) for ((at, r) in listOf(-.5 to .42, .5 to .42, .0 to .5)) {
                val ball = circle(at * v.half, -v.tall + r * v.half * .38, r * v.half)
                fill(ball, Pigment.of("#E4F1F1")); edge(ball)
            }
            // Everything inside the glass twice: in the light, and again on the far side of the axis in the shade.
            for (dark in listOf(false, true)) {
                page.save()
                if (dark) page.clipRect(0f, (top - 1).toFloat(), 2f, 1f)
                page.clipPath(body)
                inside { if (dark) ShapeCup.shade(it) else it }
                page.restore()
            }
            edge(body)
            cup.hung.forEachIndexed { i, piece ->
                page.save()
                // From here on the rim's end is the origin, and right is out.
                page.scale(if (i == 0) 1f else -1f, 1f); page.translate(v.rim.toFloat(), top.toFloat())
                hang(piece)
                page.restore()
            }
            if (cup.ice == Ice.hot) steam()
            page.restore()
        }

        private fun inside(tone: (Pigment) -> Pigment) {
            fun band(from: Double, to: Double, color: Pigment) = block(-1.0, from, 2.0, to - from + .002, tone(color))
            fun flood(color: Pigment) = block(-1.0, top - .1, 2.0, v.tall + .2, tone(color))
            flood(v.wall ?: ShapeCup.clear(ground))
            if (cup.glass == Glassware.tiki) return idol(tone)
            // The drink stands inside a wall of metal or china; clear glass has none.
            if (v.wall != null) {
                val k = 1 - .045 / v.half
                page.clipPath(Path(body).apply { transform(Matrix().apply { setScale(k.toFloat(), 1f); postTranslate(0f, (if (cup.glass == Glassware.teacup) top * (1 - k) else -.045).toFloat()) }) })
                flood(ShapeCup.clear(ground))
            }
            val bottom = v.floor - v.base; val depth = bottom - top; val surface = top + ((1 - cup.fill) * .62).coerceIn(.055, .3) * depth
            val n = cup.layers.size; val shares = if (n == 3) listOf(.32, .36, .32) else List(n) { 1.0 / n }
            var y = bottom
            cup.layers.zip(shares).forEach { (layer, share) -> val next = y - (bottom - surface) * share; band(next, y, layer); y = next }
            val head = if (cup.foam == null) 0.0 else min(.07, depth * .2)
            cup.foam?.let { band(surface, surface + head, it) }
            if (v.base > 0 && v.wall == null) band(bottom, .1, ShapeCup.clear(ground))
            frozen(surface + head, bottom)
            if (cup.bubbles) {
                val half = min(v.half, .2); val deep = bottom - surface - head
                for ((bx, by, r) in listOf(Triple(.42, .86, .011), Triple(-.4, .78, .014), Triple(.2, .66, .016), Triple(.55, .46, .012), Triple(-.12, .9, .01), Triple(-.55, .5, .01)))
                    disc(bx * half, surface + head + by * deep, r, ShapeCup.milk, .8)
            }
            floating(surface)
        }

        /** Ice is a sheet of white film over the drink. */
        private fun frozen(from: Double, to: Double) {
            fun square(x: Double, y: Double, side: Double, degrees: Double, alpha: Double) {
                val r = side / sqrt(2.0); val a = Math.toRadians(degrees) + PI / 4
                fill(polygon(*Array(4) { x + cos(a + it * PI / 2) * r to y + sin(a + it * PI / 2) * r }), ShapeCup.milk, alpha)
            }
            val half = if (cup.glass == Glassware.hurricane) .16 else v.half; val deep = to - from
            when (cup.ice) {
                Ice.none, Ice.hot -> Unit
                Ice.bigCube -> { val side = min(half * 1.02, deep * .72); square(-half * .1, from + side * .56, side, 12.0, .42) }
                Ice.sphere -> { val r = min(half * .6, deep * .4); disc(0.0, from + r * 1.1, r, ShapeCup.milk, .42) }
                Ice.cubes -> {
                    val side = min(half * .86, .21)
                    if (deep > side * 3) listOf(Triple(-.34, .45, 14.0), Triple(.36, 1.12, -20.0), Triple(-.26, 1.95, 32.0)).forEachIndexed { i, (x, y, turn) -> square(x * half, from + y * side, side, turn, .46 - i * .07) }
                    else for ((x, y, turn) in listOf(Triple(-.42, .5, 14.0), Triple(.4, .78, -22.0))) square(x * half, from + y * side, side, turn, .44)
                }
                Ice.crushed -> {
                    val step = .082
                    for (row in 0 until (deep * .62 / (step / 2)).toInt().coerceIn(1, 7)) for (column in -5..5) if ((row * 2 + column + 20) % 5 != 0)
                        square((column + if (row % 2 == 0) 0.0 else .5) * step, from + row * step / 2, step * .66, 45.0, .56 - row * .055)
                }
            }
        }

        /** What lies on the drink itself. */
        private fun floating(y: Double) {
            if (Garnish.coffeeBeans in cup.garnish) for ((x, turn) in listOf(-.105 to .35, .0 to -.3, .105 to .3)) {
                page.save()
                page.translate(x.toFloat(), (y + .006).toFloat()); page.rotate(Math.toDegrees(turn).toFloat())
                page.drawOval(RectF(-.041f, -.026f, .041f, .026f), fill.apply { color = Pigment.of("#3A1D12").argb() })
                block(-.041, -.004, .082, .008, Pigment.of("#D9A566"))
                page.restore()
            }
            if (Garnish.nutmeg in cup.garnish) for (x in listOf(-.12, -.05, .03, .11)) disc(x, y + .024 + abs(x) * .1, .012, Pigment.of("#7A4420"))
        }

        /** The mug is a face, painted in the colours of the drink. */
        private fun idol(tone: (Pigment) -> Pigment) {
            val n = cup.layers.size; val ink = tone(ShapeCup.ink); val milk = tone(ShapeCup.milk)
            cup.layers.forEachIndexed { i, color -> block(-1.0, -v.tall * (i + 1) / n, 2.0, v.tall / n + .002, tone(color)) }
            block(-1.0, -.71, 2.0, .045, ink)
            for (side in listOf(-.1, .1)) { disc(side, -.532, .068, milk); disc(side, -.532, .03, ink) }
            fill(polygon(.0 to -.5, .05 to -.36, -.05 to -.36), ink)
            block(-.135, -.29, .27, .13, ink)
            for (i in 0 until 4) block(-.119 + i * .061, -.274, .054, .098, milk)
        }

        private fun steam() {
            val spots = when (cup.hung.size) { 0 -> listOf(-.1, 0.0, .1); 1 -> listOf(-.2, -.11, -.02).map { it + max(0.0, .25 - v.half) * .7 }; else -> listOf(-.08, .02) }
            for (x in spots) edge(Path().apply { val r = .028; go(x, top - .05); arc(x, top - .05 - r, r, 90.0, -180.0); arc(x, top - .05 - r * 3, r, 90.0, 180.0) }, line, .02)
        }

        /** Two arcs that meet in a point at either end. */
        private fun leaf(x: Double, y: Double, long: Double, degrees: Double, color: Pigment) {
            val a = Math.toRadians(degrees); val tx = x + cos(a) * long; val ty = y + sin(a) * long; val mx = (x + tx) / 2; val my = (y + ty) / 2; val bow = long * .52
            fun half(side: Double) = Path().apply { go(x, y); quadTo((mx - sin(a) * bow * side).toFloat(), (my + cos(a) * bow * side).toFloat(), tx.toFloat(), ty.toFloat()) }
            val whole = half(1.0).apply { quadTo((mx + sin(a) * bow).toFloat(), (my - cos(a) * bow).toFloat(), x.toFloat(), y.toFloat()); close() }
            fill(whole, color); fill(half(1.0).apply { close() }, ShapeCup.shade(color)); edge(whole)
        }

        private fun hang(piece: ShapeCup.Piece) {
            val milk = ShapeCup.milk; val rim = v.rim
            when (piece) {
                is ShapeCup.Piece.Slice -> {
                    class Form(val x: Double, val y: Double, val r: Double, val from: Double, val sweep: Double, val cuts: Int)
                    val f = when (piece.part) {
                        ShapeCup.Part.whole -> Form(-.055, -.02, .122, 22.0, 360.0, 8)
                        ShapeCup.Part.half -> Form(-.085, -pen / 2, .13, 180.0, 180.0, 3)
                        ShapeCup.Part.quarter -> Form(-.1, -pen / 2, .145, 270.0, 90.0, 1)
                    }
                    fun sector(r: Double) = if (f.sweep >= 360) circle(f.x, f.y, r) else Path().apply { go(f.x, f.y); arc(f.x, f.y, r, f.from, f.sweep); close() }
                    fill(sector(f.r), piece.rind); fill(sector(f.r * .8), milk); fill(sector(f.r * .7), piece.flesh)
                    for (k in 0 until f.cuts) {
                        val a = Math.toRadians(f.from + f.sweep * if (f.sweep >= 360) k / f.cuts.toDouble() else (k + 1) / (f.cuts + 1.0))
                        rod(f.x, f.y, f.x + cos(a) * f.r * .76, f.y + sin(a) * f.r * .76, f.r * .075, milk)
                    }
                    edge(sector(f.r))
                }
                // A spiral drawn with a pair of compasses, its tail in the drink.
                is ShapeCup.Piece.Peel -> {
                    val path = Path().apply {
                        go(-.125, .1); to(-.125, -.045); arc(-.035, -.045, .09, 180.0, 180.0); arc(-.0025, -.045, .0575, 0.0, 180.0); arc(-.035, -.045, .025, 180.0, 151.0)
                    }
                    edge(path, line, .03 + pen * 2); edge(path, piece.color, .03)
                }
                is ShapeCup.Piece.Balls -> {
                    val x = -min(rim * 1.12, .3); val dx = .045 - x; val dy = -.125 - .17; val d = hypot(dx, dy); val r = .056
                    rod(x, .17, .045, -.125, .02, line)
                    for (i in piece.colors.indices.reversed()) { val ball = circle(.045 - dx / d * i * r * 2, -.125 - dy / d * i * r * 2, r); fill(ball, piece.colors[i]); edge(ball) }
                }
                is ShapeCup.Piece.Leaves -> { leaf(-.09, .03, .17, -160.0, piece.color); leaf(-.09, .03, .2, -38.0, piece.color); leaf(-.09, .03, .26, -98.0, piece.color) }
                // Grains along the whole rim.
                ShapeCup.Piece.Crust -> {
                    val wide = rim * 2 + .03; val n = 17; val step = wide / n; val x = -rim - wide / 2
                    block(x - pen * .6, -.017 - pen * .6, wide + pen * 1.2, .034 + pen * 1.2, line); block(x, -.017, wide, .034, ShapeCup.ink)
                    for (i in 0 until n) block(x + (i + .08) * step, -.017, step * .84, .034, milk)
                }
                ShapeCup.Piece.Pineapple -> {
                    val x = -.03; val y = -.12; val rind = Pigment.of("#C9801A")
                    for ((a, long) in listOf(-128.0 to .15, -52.0 to .15, -90.0 to .18)) leaf(x, y, long, a, ShapeCup.green)
                    val body = polygon(x - .095 to y, x + .095 to y, x to .08)
                    fill(body, ShapeCup.yellow)
                    page.save(); page.clipPath(body)
                    for (i in -3..3) { val at = x + i * .055; rod(at - .1, y, at + .1, y + .2, .008, rind); rod(at + .1, y, at - .1, y + .2, .008, rind) }
                    page.restore()
                    edge(body)
                }
                ShapeCup.Piece.Umbrella -> {
                    rod(-.14, .16, .02, -.13, .016, line)
                    page.translate(.02f, -.13f); page.rotate(28.65f)
                    for (i in 0 until 4) fill(Path().apply { go(0.0, 0.0); arc(0.0, 0.0, .14, -180 + i * 45.0, 45.0); close() }, if (i % 2 == 0) ShapeCup.red else milk)
                    edge(Path().apply { arc(0.0, 0.0, .14, -180.0, 180.0); close() })
                }
                is ShapeCup.Piece.Stick -> { rod(-.12, .12, .06, -.22, .045 + pen * 2, line); rod(-.12, .12, .054, -.208, .045, piece.color) }
                is ShapeCup.Piece.Flower -> {
                    for (i in 0 until 5) { val a = i * PI * .4 - PI / 2; val petal = circle(-.03 + cos(a) * .058, -.03 + sin(a) * .058, .042); fill(petal, piece.petal); edge(petal) }
                    disc(-.03, -.03, .036, piece.heart)
                }
                ShapeCup.Piece.Berry -> {
                    val r = .062; val path = Path().apply { go(-.03 - r, -.03); arc(-.03, -.03, r, 180.0, 180.0); to(-.03, .1); close() }
                    fill(path, ShapeCup.red); edge(path)
                    leaf(-.03, -.085, .07, -150.0, ShapeCup.green); leaf(-.03, -.085, .07, -30.0, ShapeCup.green)
                }
            }
        }
    }
}
