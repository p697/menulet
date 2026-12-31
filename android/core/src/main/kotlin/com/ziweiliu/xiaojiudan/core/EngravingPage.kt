package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * 铜版 (iOS `EngravingSheet`). A plate from an old herbal: light and dark are only thinner and thicker lines, coloured by hand afterwards, with
 * fruit and herbs all round. The ribbon at the top carries the subtitle when it is short, and otherwise says which figures are on the
 * plate. In 1/1080 of the page's width.
 */
object EngravingPage {
    val ground = Pigment.of("#EFE2C4")
    val ink = Pigment.of("#2A1C12")
    /** Where the ribbon hangs, in points of a page 440 wide, and how long a line it holds. */
    internal const val RIBBON_X = 219.0; internal const val RIBBON_Y = 23.5; internal const val RIBBON = 112.0
    /** How far a letter on the ribbon hangs down, and how far it leans, `away` points from its middle. */
    internal fun hang(away: Double) = away * away * .0024
    internal fun lean(away: Double) = Math.toDegrees(atan(away * .0048))

    private val numerals = listOf("I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX")
    /** Its full stop stays behind it on a page that runs from the right. */
    internal fun figure(i: Int) = "\u200EFig. ${numerals[i % 9]}.\u200E"
    internal fun figures(count: Int) = if (count > 1) "Fig. I – ${numerals[(count - 1) % 9]}." else "Tab. I."

    internal fun plan(order: PrintOrder): PrintPlan {
        val drinks = order.drinks; val n = drinks.size; val line = if (n > 6) 37.0 else listOf(62.0, 52.0, 46.0, 46.0, 42.0, 42.0)[n - 1]; val label = if (n > 6) 27.0 else 31.0
        // One or two drinks leave the border whole; more of them need its room.
        val foot = if (n < 3) 40.0 else if (n < 7) 90.0 else 150.0
        val sides = when (n) { 4 -> listOf(140.0 to 940.0); 5 -> listOf(160.0 to 920.0, 118.0 to 962.0); else -> listOf(118.0 to 962.0) }
        val shapes = MenuPictures.shape(n)
        fun cell(row: Int) = sides[min(row, sides.size - 1)].let { (it.second - it.first) / shapes[row] }
        /** How wide a name may run. In the last row the leaves in the corners come close. */
        fun room(row: Int, column: Int): Double {
            val count = shapes[row]; val cell = cell(row)
            return if (row != shapes.size - 1 || count != 2 && column == 1) cell - 14 else min(cell - 14, if (count == 3) 206.0 else if (count == 2) 330.0 else 560.0)
        }
        /** A name that is only just too long is set a little smaller instead. */
        fun wraps(drink: Int, room: Double) = drinks[drink].ems * line * 1.03 > room * 1.1
        var start = 0
        val long = shapes.mapIndexed { row, count -> (0 until count).any { wraps(start + it, room(row, it)) }.also { start += count } }
        // A second line under the last row alone costs the rows above it nothing.
        val one = line * 1.2; val two = line * 2.36; val most = if (long.dropLast(1).any { it }) two else one; val last = if (long.last()) two else one; val drop = if (n == 2) 70.0 else 0.0
        val top = max(order.head * 1080 + 12, 186.0); val caption = most + label + if (n > 6) 26 else 34
        val bottom = order.height * 1080 - (if (n < 3) 322 else 304) + foot - max(0.0, last - most) - drop
        // Two stand on a diagonal.
        var places = MenuPictures.Rows(top, bottom, caption, sides, if (n == 1) .68 else 1.0, if (n == 1) 1000.0 else 700.0) { _, column, _ -> if (column == 0) 0.0 else drop }.stand(drinks, order.mirrored)
        var rooms = places.map { room(it.row, it.column) }
        if (n == 3) {
            val under = two + label + 34; val group = MenuPictures.trio(drinks, top, bottom + caption - under - 20, 850.0, 26.0, .75, order.mirrored)
            if (group[0].height > places[0].height * 1.08 && group[0].foot - group[1].foot > under) {
                places = group
                rooms = group.map { if (it.column == 1) it.cell - 12 else min(330.0, 2 * min(if (it.x < 540) it.x - 90 else 990 - it.x, abs(540 - it.x) - 10)) }
            }
        }
        val words = mutableListOf<MenuRect>()
        val marks = places.map { place ->
            val drink = drinks[place.drink]; val name = drink.name; val room = rooms[place.drink]; val wraps = wraps(place.drink, room)
            // Letters that run on without spaces are parted at a dot, or in the middle; for them the leaves make a little more room.
            val parts = name.split('・').filter { it.isNotEmpty() }; val longest = if (parts.size > 1) parts.maxOf { it.length } + 1 else (name.length + 1) / 2
            val parted = wraps && !drink.latin && ' ' !in name; val wide = if (parted) max(room, min(268.0, place.cell - 14)) else room
            // Words are parted into two lines of about the same length.
            val word = name.split(' ').maxOf { it.length }; val even = if (wraps) max(word * if (drink.latin) .62 else 1.06, drink.ems * .62) * line else room
            val type = if (parted) min(line, wide / (longest * 1.05)) else line; val high = if (wraps) two else one; val y = place.foot + (if (n > 6) 14 else 18) + label
            val taken = min(room, if (parted) longest * type else if (wraps) even else drink.ems * type); words += MenuRect(place.x - taken / 2, y, taken, high)
            MenuPictures.mark(place.drink, place.x, y + high / 2, min(wide, if (parted) longest * line * 1.06 else even), high, type, color = ink)
        }
        return PrintPlan(marks, places.map { it.plate(drinks[it.drink]) },
            PrintJob.Engraving(drinks, places.map { it.body }, ground, words, foot, if (n < 3) 8.6 else if (n < 7) 7.2 else 6.4, order.height))
    }
}
