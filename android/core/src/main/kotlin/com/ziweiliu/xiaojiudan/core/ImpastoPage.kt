package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * 一笔 (iOS `ImpastoSheet`). One stroke of a dry brush for every drink, in the one colour of that drink, swept across cream paper; the glass
 * stands in front of it and the name is on a black slip pasted askew. In 1/1080 of the page's width.
 */
object ImpastoPage {
    val ground = Pigment.of("#F3EDE1")
    private val pale = Pigment.of("#FFF8EA")
    private val tilts = listOf(-2.0, 2.4, -1.6, 1.8, -2.2, 1.4)
    /** The ways a brush can go, first to last, around the middle of a glass. */
    private val sweeps = listOf(
        listOf(-1.0 to .42, -.62 to -.28, .0 to -.58, .6 to -.3, 1.0 to .34), listOf(1.0 to -.5, .55 to -.42, .0 to .05, -.5 to .42, -1.0 to .36),
        listOf(-1.0 to -.42, -.5 to .32, .1 to .5, .62 to .2, 1.0 to -.42), listOf(-1.0 to .55, -.45 to .3, .05 to -.12, .5 to -.42, 1.0 to -.5),
        listOf(1.0 to .45, .55 to -.3, .0 to -.5, -.55 to -.2, -1.0 to .42), listOf(-1.0 to -.3, -.5 to -.5, .0 to -.05, .5 to .45, 1.0 to .3))
    /** One drink has the whole page to itself: down in two great bends, in shares of the page below the title. */
    private val bends = listOf(.065 to .06, .39 to -.03, .79 to .03, .833 to .24, .52 to .36, .185 to .48, .176 to .76, .52 to .95, .954 to .8)

    /** A slip as it lay before it was turned by `angle`, from the box around it. */
    fun slip(box: MenuRect, angle: Double): MenuRect {
        val turn = Math.toRadians(abs(angle)); val c = cos(turn); val s = sin(turn); val whole = c * c - s * s
        val wide = (box.width * c - box.height * s) / whole; val high = (box.height * c - box.width * s) / whole
        return MenuRect(box.x + (box.width - wide) / 2, box.y + (box.height - high) / 2, wide, high)
    }

    internal fun plan(order: PrintOrder): PrintPlan {
        val drinks = order.drinks; val n = drinks.size; val top = order.head * 1080 + 8; val bottom = (order.height - order.tail) * 1080 - 26
        val group = Group(drinks, top, bottom); fun turned(box: MenuRect) = if (order.mirrored) box.copy(x = 1080 - box.right) else box
        val glasses = group.glasses.map(::turned); val slips = group.slips.map(::turned)
        // In two full rows the strokes meet, so the middle ones go down last and are not lost under both neighbours.
        val paint = (if (n == 6) listOf(0, 2, 1, 3, 5, 4) else drinks.indices.toList()).flatMap { sweep(it, n, glasses[it], colors(drinks[it]), top, bottom, order.mirrored) }
        val cups = glasses.map { MenuRect(it.x / 1080, it.y / 1080, it.width / 1080, it.height / 1080) }
        return PrintPlan(slips.mapIndexed { i, slip -> MenuPictures.mark(i, slip.x + slip.width / 2, slip.y + slip.height / 2, slip.width, slip.height, group.type, tilts[i % 6], pale) },
            cups.mapIndexed { i, cup -> MenuPictures.square(cup, drinks[i].box) }, PrintJob.Impasto(drinks, cups, ground, paint, order.height))
    }

    /** The stroke behind one glass, and what flew off the brush at the end of it. */
    private fun sweep(i: Int, n: Int, glass: MenuRect, colors: List<Pigment>, top: Double, bottom: Double, mirrored: Boolean): List<ThickPaint.Mark> {
        fun side(x: Double) = if (mirrored) 1080 - x else x
        if (n == 1) {
            val half = 172.0; val run = bottom - top - half * 2 - 16
            return listOf(ThickPaint.Stroke(bends.map { (x, y) -> Spot(side(x * 1080), top + half + 8 + y * run) }, half, 15.0, colors, 5, full = .35))
        }
        // Two or three strokes cross the whole page, more of them stay around their own glass.
        val few = n < 4; val half = if (few) min(190.0, glass.height * .25) else min(185.0, glass.height * .32); val middle = glass.x + glass.width / 2
        val wide = if (few) 510.0 else min(350.0, glass.width * .5 + if (n == 6) 118 else 140); val high = glass.height * if (few) .3 else .42; val x = if (few) 540.0 else side(middle)
        val y = max(top + half + high * .6, glass.y + glass.height * if (n == 2) .45 else if (few) .4 else .42); val sweep = sweeps[(i + n) % 6]
        val stroke = ThickPaint.Stroke(sweep.map { (dx, dy) -> Spot(side(x + dx * wide), y + dy * high) }, half, half * .075 + 1, colors, i * 7 + n * 3 + 1)
        val dice = PigmentDice(i * 13 + n * 5 + 2); val end = sweep[4]; val before = sweep[3]
        return listOf(stroke) + (0 until 9).mapNotNull { k ->
            val away = 20 + dice.next() * 90; val radius = 2 + dice.next().pow(3) * 11
            val at = Spot(side(x + end.first * wide + (end.first - before.first) * away * .9 + (dice.next() - .5) * half * 1.7), y + end.second * high + (end.second - before.second) * away + (dice.next() - .5) * half * 1.7)
            // One that the edge of the page would cut in half fell beside it.
            if (at.x < radius * 1.5 + 6 || at.x > 1074 - radius * 1.5) null else ThickPaint.Drip(at, radius, colors[k % 3], i * 31 + k)
        }
    }

    private val taste = DrinkVoice.Taste(light = .47..(.78), lift = .05, strength = .14..(.21), gain = 1.2, dark = .34 to .06)

    /** One pigment for each drink, as thick or as thin as the brush left it. */
    private fun colors(drink: PrintDrink): List<Pigment> {
        val own = drink.voice.painted(taste)
        return listOf(own.color, own.with(light = own.light - .07, strength = own.strength * 1.04).color, own.with(light = min(.97, own.light + .07), strength = own.strength * .8).color)
    }

    /** Glasses as large as they can be without touching each other, the page's edge or a name. */
    private class Group(drinks: List<PrintDrink>, val top: Double, val bottom: Double) {
        private class Column(val drop: Double, vararg val drinks: Int)
        private class Size(val width: Double, val height: Double)
        class Stood(val glasses: List<MenuRect>, val slips: List<MenuRect>)
        val glasses: List<MenuRect>; val slips: List<MenuRect>; var type = 0.0; private set

        private val n = drinks.size
        private val outlines = drinks.map(CupOutline::of)
        /** The drinks of each column, and how far down the page each column hangs, of 1. */
        private val columns = when (n) {
            1 -> listOf(Column(.4, 0)); 2 -> listOf(Column(.0, 0), Column(1.0, 1)); 3 -> listOf(Column(.0, 0, 2), Column(.42, 1)); 4 -> listOf(Column(.0, 0, 2), Column(1.0, 1, 3))
            5 -> listOf(Column(.0, 0, 3), Column(.5, 2), Column(1.0, 1, 4)); else -> listOf(Column(.0, 0, 3), Column(1.0, 1, 4), Column(.0, 2, 5))
        }

        init {
            val statures = drinks.map { val cup = MenuPictures.cup(it); val tall = MenuPigments.stature(it.glass) / cup.body; Size(tall * cup.aspect, tall) }
            var found: Stood? = null; var last: Stood? = null
            // The largest glasses the names leave room for; names so long that glasses would get small are set smaller.
            search@ for ((shrink, least) in listOf(1.0 to 380.0, .9 to 360.0, .8 to 220.0, .66 to 110.0)) {
                type = listOf(84.0, 68.0, 58.0, 54.0, 46.0, 46.0)[min(n, 6) - 1] * shrink
                val names = drinks.map { slip(it, type) }
                // Names wider than their glasses may need the columns further apart; with four that is only so where nothing else fits.
                for (apart in if (n == 4) listOf(false, true) else listOf(n > 4)) {
                    var scale = 1100.0
                    while (scale > least) {
                        scale *= .985
                        val cups = statures.map { Size(it.width * scale, it.height * scale) }
                        found = (if (n == 4 && apart) null else stand(cups, names, false)) ?: if (apart) stand(cups, names, true) else null
                        if (found != null) break@search
                    }
                }
                // Rather a slip over the edge of a glass than no page at all.
                last = stand(statures.map { Size(it.width * least, it.height * least) }, names, n > 3, loose = true) ?: last
            }
            val stood = checkNotNull(found ?: last) { "nothing stands between $top and $bottom" }; glasses = stood.glasses; slips = stood.slips
        }

        private fun slip(drink: PrintDrink, type: Double): Size {
            val most = if (n < 4) 560.0 else if (n == 4) 440.0 else 336.0; val long = BoldType.ems(drink.name) * type * 1.06
            // A single word is set a little smaller rather than broken.
            val folds = long * (if (drink.name.any { it in " ・-" }) 1.0 else .83) > most - 54
            return Size(if (folds) min(most, max(long * .62 + 54, most * .8)) else min(most, long + 54), type * (if (folds) 2.7 else 1.4) + 14)
        }

        /** Puts everything in its place; null when there is not enough room there. */
        private fun stand(sizes: List<Size>, names: List<Size>, spread: Boolean, loose: Boolean = false): Stood? {
            val margin = 24.0; val gap = 12.0; val beside = n == 2 || n == 3
            val widths = columns.map { column -> column.drinks.maxOf { if (spread) max(sizes[it].width, names[it].width) else sizes[it].width } }; val spare = 1080 - margin * 2 - widths.sum()
            if (!loose && (spare < 0 && columns.size < 3 || columns.size == 1 && widths[0] >= 830)) return null
            val glasses = arrayOfNulls<MenuRect>(n); var x = margin
            for ((c, column) in columns.withIndex()) {
                // Three wide columns may reach into each other: their glasses do not stand side by side.
                val middle = if (spread && columns.size == 2) (if (c == 0) margin + widths[0] / 2 else 1080 - margin - widths[1] / 2) else if (spread) listOf(margin + widths[0] / 2, (1080 + widths[0] - widths[2]) / 2, 1080 - margin - widths[2] / 2)[c] else if (spare > 0) x + spare / (columns.size + 1) + widths[c] / 2
                    else margin + widths[0] / 2 + (1080 - margin * 2 - (widths[0] + widths.last()) / 2) * c / max(1, columns.size - 1)
                x += spare / (columns.size + 1) + widths[c]
                val room = bottom - top - column.drinks.sumOf { sizes[it].height + if (beside) 0.0 else names[it].height + gap }; val step = if (n > 3) 26.0 else 0.0; val several = column.drinks.size - 1
                if (!loose && room < if (n > 3) step + 10 * several else 0.0) return null
                var y = top + (if (several == 0) room else min(room, step)) * column.drop
                for (i in column.drinks) {
                    glasses[i] = MenuRect(middle - sizes[i].width / 2, y, sizes[i].width, sizes[i].height)
                    y += sizes[i].height + (if (beside) 0.0 else names[i].height + gap) + if (several > 0) (room - min(room, step)) / several else 0.0
                }
            }
            val cups = glasses.map { checkNotNull(it) }
            val slips = cups.mapIndexed { i, glass ->
                val size = names[i]; val axis = glass.x + glass.width / 2; var at = axis; var y = glass.bottom + gap + size.height / 2
                if (beside) {
                    // Out in the free corner across from its glass, on its own stroke.
                    val ends = outlines[i].reach(glass, glass.y, glass.bottom) ?: glass.x..glass.right; val across = if (axis < 540) (ends.endInclusive + 1080 - margin) / 2 else (margin + ends.start) / 2
                    when {
                        n == 2 && i == 0 -> { at = across; y = top + (cups[1].y - top) * .42 }
                        n == 2 -> { at = across; y = glass.bottom - (glass.bottom - cups[0].bottom) * .42 }
                        i == 0 -> { at = across; y = top + (cups[1].y - top) * .5 }
                        i == 1 -> Unit
                        else -> {
                            // Close beside its foot: the name above it belongs to the other glass.
                            y = bottom - size.height / 2 - 10; val foot = outlines[i].reach(glass, y - size.height / 2, glass.bottom) ?: ends
                            at = if (axis < 540) foot.endInclusive + 28 + size.width / 2 else foot.start - 28 - size.width / 2
                        }
                    }
                    y = max(top + size.height / 2 + 6, y)
                }
                at = max(margin + size.width / 2, min(1080 - margin - size.width / 2, at)); y = if (loose) min(y, bottom + 6 - size.height / 2) else y
                MenuRect(at - size.width / 2, y - size.height / 2, size.width, size.height)
            }
            if (!loose) for (i in 0 until n) {
                if (slips[i].bottom > bottom + 6) return null
                for (j in 0 until n) {
                    if (i < j && (near(slips[i], slips[j], if (beside) 20.0 else 8.0) || outlines[i].touches(outlines[j], cups[i], cups[j], 14.0))) return null
                    val ends = outlines[i].reach(cups[i], slips[j].y - 4, slips[j].bottom + 4) ?: continue
                    if (ends.start < slips[j].right + 6 && ends.endInclusive > slips[j].x - 6) return null
                }
            }
            return Stood(cups, slips)
        }
        private fun near(a: MenuRect, b: MenuRect, high: Double) = a.x - 8 < b.right && a.right + 8 > b.x && a.y - high < b.bottom && a.bottom + high > b.y
    }
}
