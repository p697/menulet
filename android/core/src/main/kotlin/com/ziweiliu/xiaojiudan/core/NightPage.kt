package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * 夜场 (iOS `NightSheet`). The end of the evening: the drinks stand together on the counter for one photograph, tall ones at the back, with
 * the last lamp behind them. Their names are its caption, row for row as they stand. In 1/1080 of the page's width.
 */
object NightPage {
    val ground = Pigment.of("#081A16")
    val ivory = Pigment.of("#F6EBD2")
    val gold = Pigment.of("#DDBF85")
    /** One point of a page 440 wide, and the width its words keep to. */
    private const val POINT = 1080 / 440.0
    const val MEASURE = 392.0

    internal fun plan(order: PrintOrder): PrintPlan {
        val drinks = order.drinks; val rows = lineup(drinks)
        val (marks, below) = captions(drinks, rows, max(order.head * 1080 + 7, 40.0), order.mirrored)
        val seats = seats(drinks, rows, below + if (drinks.size > 6) 34 else 44, order.height * 1080 - 88, order.mirrored)
        val far = seats.first(); val crown = seats.minOf { it.place.foot - it.place.height }; val edge = far.place.foot - far.scale * .1
        // The arc rises over the tallest of them, but never into the names.
        val radius = min(500.0, max(390.0, (edge - crown) * 1.04)); val summit = max(below + 16, min(crown - 14, edge - radius * 1.2))
        val bodies = seats.sortedBy { it.place.drink }.map { it.place.body }
        return PrintPlan(marks, bodies.mapIndexed { i, body -> MenuPictures.square(body, drinks[i].box) },
            PrintJob.Night(drinks, bodies, ground, seats.map { NightRoom.Seat(it.place.drink, 1 - .1 * it.depth) }, edge, summit, radius, edge - (edge - crown) * .42, order.height))
    }

    /** The original names share one size, or all stay away where the captions have no room for them. Null then; in the units of `type`. */
    fun echo(high: Double, type: Double): Double? = max(13.0, type * .66).takeIf { high > type * 1.2 + it * 1.1 }

    /** Who stands in which row, the back one first. The tall ones go to the back; otherwise everyone keeps the menu's order. */
    private fun lineup(drinks: List<PrintDrink>): List<List<Int>> {
        if (drinks.size <= 3) return listOf(drinks.indices.toList())
        val order = drinks.indices.sortedByDescending { MenuPigments.stature(drinks[it].glass) }; var start = 0
        return MenuPictures.shape(drinks.size).map { count -> order.subList(start, min(order.size, start + count)).sorted().also { start += count } }
    }

    /** One line of names for every row of glasses, each name in the same place in its line as the glass in its row. */
    private fun captions(drinks: List<PrintDrink>, rows: List<List<Int>>, top: Double, mirrored: Boolean): Pair<List<PrintMark>, Double> {
        val n = drinks.size; val type = listOf(34.0, 28.0, 23.0, 24.0, 20.5, 20.5).getOrElse(n - 1) { 18.5 }; val least = max(16.0, type * .78)
        // Names that are the original ones already need no second line for them.
        val plain = drinks.all { drink -> drink.name.all { it.code < 0x250 || it.code in 0x2000..0x20CF } }
        val echo = if (plain) .0 else max(13.0, type * .66) * 1.22; val pad = if (n > 6) 10 else 13
        var y = top; val marks = mutableListOf<PrintMark>()
        for (row in rows) {
            val ems = row.map { max(.5, drinks[it].ems) }; val cell = MEASURE / row.size; val longest = ems.max(); val sum = ems.sum()
            // Even places while the longest name fits its own; then each as wide as its name needs, a little smaller if it must be;
            // and only then two lines.
            var size = type; var wides = ems.map { cell }
            if (longest * type > cell - 14) {
                size = min(type, (MEASURE - 22 * row.size) / sum)
                if (size >= least) wides = ems.map { it * size + (MEASURE - sum * size) / row.size } else size = max(least, min(type, (cell - 14) / longest))
            }
            val wraps = longest * size > wides.max() - 8; val high = (size * (if (wraps) 2.36 else 1.26) + echo + pad) * POINT
            var along = 24.0
            row.forEachIndexed { k, drink ->
                val x = (along + wides[k] / 2) * POINT
                marks += MenuPictures.mark(drink, if (mirrored) 1080 - x else x, y + high / 2, (wides[k] - 8) * POINT, high - 6, size * POINT, color = ivory)
                along += wides[k]
            }
            y += high
        }
        return marks to y
    }

    private class Seat(val place: MenuPictures.Place, val depth: Int, val scale: Double)

    /** From the back to the front, all on one scale but for what distance takes off it. */
    private fun seats(drinks: List<PrintDrink>, rows: List<List<Int>>, top: Double, foot: Double, mirrored: Boolean): List<Seat> {
        val statures = drinks.map { MenuPigments.stature(it.glass) }
        val sizes = drinks.mapIndexed { i, drink -> val cup = MenuPictures.cup(drink); val tall = statures[i] / cup.body; tall * cup.aspect to tall }
        val n = drinks.size; val last = rows.lastIndex; val room = foot - top
        fun near(depth: Int) = .94.pow(depth)
        /** Two or three stand in one line, some of them half a step back. */
        fun back(i: Int): Double = when (n) {
            2 -> if (i == (if (sizes[0].second >= sizes[1].second) 0 else 1)) .13 else .0
            3 -> if ((i == 1) == (sizes[1].second > min(sizes[0].second, sizes[2].second) * .85)) .24 else .0
            else -> .0
        }
        // A row is raised until it looks over the shoulders of the one before it.
        var lift = .0
        for (r in 0 until last) lift = max(lift, rows[r + 1].maxOf { statures[it] } * near(last - r - 1) - rows[r].minOf { statures[it] } * near(last - r) * if (last > 1) .74 else .6)
        lift = lift.coerceIn(.28, .52)
        fun height(lift: Double) = rows.withIndex().maxOf { (r, row) -> row.maxOf { back(it) + lift * (last - r) + near(last - r) * sizes[it].second } }
        // Rows of the same length stand in each other's gaps.
        val staggered = rows.indices.map { r -> r > 0 && rows[r - 1].size == rows[r].size || r < last && rows[r + 1].size == rows[r].size }
        val lap = if (n == 3) .84 else if (n == 2) .97 else .92
        val spans = rows.indices.map { r -> val count = rows[r].size; if (count == 1) 800.0 else if (staggered[r]) (if (count == 2) 880.0 else 920.0) else if (count == 2 && last > 0) 880.0 else 1016.0 }
        var scale = min(1050.0, room / height(lift))
        rows.forEachIndexed { r, row -> val wide = row.sumOf { sizes[it].first } * near(last - r); scale = min(scale, spans[r] / if (row.size > 2 || last == 0) wide * lap else wide) }
        while (lift < .56 && height(lift + .02) * scale < room) lift += .02
        // A lower group stands a little further into the room.
        val floor = foot - min(60.0, (room - height(lift) * scale) * .4)
        return rows.flatMapIndexed { r, row ->
            val depth = last - r; val size = scale * near(depth); val widths = row.map { sizes[it].first * size }; val sum = widths.sum()
            // Two between rows of three look through their gaps.
            val span = if (row.size == 1) sum else if (row.size == 2 && last > 1) sum / 2 + max(350.0, sum * .52) else min(spans[r], sum * if (last > 1) 1.3 else 1.12)
            val gap = if (row.size > 1) (span - sum) / (row.size - 1) else .0
            val step = min((1040 - span) / 2, span / row.size * if (row.size == 2) .16 else .22); val aside = if (!staggered[r]) .0 else if (depth % 2 == 0) -step else step
            var x = 540 - span / 2 + aside
            row.mapIndexed { column, i ->
                val along = x + widths[column] / 2
                x += widths[column] + gap
                Seat(MenuPictures.Place(i, r, column, row.size, if (mirrored) 1080 - along else along, floor - (lift * depth + back(i)) * scale, widths[column], sizes[i].second * size, span / row.size), depth, size)
            }
        }.sortedBy { it.place.foot }
    }
}
