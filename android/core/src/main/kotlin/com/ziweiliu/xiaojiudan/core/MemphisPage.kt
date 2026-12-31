package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.MemphisBrush.*
import kotlin.math.*

/**
 * 孟菲斯 (iOS `MemphisSheet`). A loud flat shape behind every glass, a plinth of mismatched blocks under it, and the glass itself printed in a
 * few flat inks with a black line round it. In 1/1080 of the page's width.
 */
object MemphisPage {
    val ground = Pigment.of("#FCE4E0")
    internal val ink = Pigment.of("#14121A"); private val white = Pigment.of("#FFFDF8"); private val yellow = Pigment.of("#FFC93C")
    private val coral = Pigment.of("#FF5A4E"); private val teal = Pigment.of("#14B5A5"); private val blue = Pigment.of("#3D5AF1"); private val pink = Pigment.of("#FF7FB1"); private val mint = Pigment.of("#7FDFC4")
    private val hues = listOf(coral, yellow, teal, pink, blue, mint)
    /** How far the teeth of the head hang down, and how much of a head a page without a title has, in points. */
    internal const val TEETH = 11.0
    private const val HEM = 6.0
    private const val GAP = 26.0

    /**
     * The measures of a page, by how many stand on it. `type` is the largest a name is set, `plate` how wide it may be, `low` the least height
     * of a plinth; `fill` how much of its share a glass fills, `tallest` how tall a highball gets, `reach` how far a shape goes into its
     * neighbour's share; `grain` the size of the patterns, and `spare` how much taller a plinth may grow where there is room.
     */
    private class Look(val type: Double, val plate: Double, val low: Double, val fill: Double, val tallest: Double, val reach: Double, val grain: Double, val spare: Double)
    private fun look(n: Int) = when (n) {
        1 -> Look(88.0, 680.0, 180.0, .8, 1040.0, .5, 54.0, 120.0); 2 -> Look(64.0, 450.0, 120.0, .95, 860.0, .55, 40.0, 200.0)
        4 -> Look(58.0, 440.0, 80.0, .88, 760.0, .52, 36.0, 160.0); else -> Look(50.0, 400.0, 92.0, .88, 700.0, .5, 32.0, 150.0)
    }

    /** One drink: its glass, the middle and the width of its foot, half the width of the shape behind it, and the room for the name under its plinth. */
    private class Stand(val place: MenuPictures.Place, val x: Double, val stance: Double, val reach: Double, val plate: MenuRect)

    internal fun plan(order: PrintOrder): PrintPlan {
        val drinks = order.drinks; val n = drinks.size; val look = look(n); val counts = MenuPictures.shape(n); val top = order.head * 1080 + 22; val bottom = order.height * 1080 - 8
        fun rows(caption: Double) = MenuPictures.Rows(top, bottom, caption, listOf(30.0 to 1050.0), look.fill, look.tallest)
        val plates = if (n == 3) listOf(300.0, 340.0, 340.0) else counts.flatMapIndexed { row, count -> List(count) { min(look.plate, rows(0.0).cell(row, count) - GAP) } }
        // One size for all names; a long one is set a little smaller, and only then on two lines.
        val least = max(38.0, look.type * .72); val wanted = drinks.zip(plates) { drink, plate -> min(look.type, (plate - 32) / max(.1, BoldType.ems(drink.name) * 1.02)) }; val types = wanted.map { max(least, it) }
        // The plates of one row are alike; only a row with a name on two lines has tall ones.
        var start = 0
        val talls = counts.map { count -> look.type * (if (wanted.subList(start, start + count).any { it < least }) 2.2 else 1.55).also { start += count } }
        val stands = if (n == 3) trio(drinks, top, bottom, look, plates, talls.max(), order.mirrored) else lines(drinks, ::rows, look, plates, talls, order.mirrored)

        val brush = MemphisBrush(); scene(brush, drinks, stands, look, order.mirrored)
        val room = MemphisRoom(order.height * 1080)
        brush.marks.forEach { if (it is MemphisMark.Shape) room.take(it.outline) }
        stands.forEach { s -> room.take(CupOutline.of(drinks[s.place.drink]), box(s.place)); room.take(MenuRect(s.plate.x - 20, s.plate.y - 20, s.plate.width + 40, s.plate.height + 40)) }
        val marks = strew(room, order.head * 1080 + 24, order.height * 1080) + brush.marks + listOf(5.0 to ink, 0.0 to yellow).map { (lower, color) -> MemphisMark.Shape(edge(max(HEM, order.head * 440 - TEETH) + lower), color) }
        val cups = stands.map { it.place.body }
        return PrintPlan(stands.map { s -> MenuPictures.mark(s.place.drink, s.plate.x + s.plate.width / 2, s.plate.y + s.plate.height / 2, s.plate.width, s.plate.height, types[s.place.drink], color = ink) },
            stands.map { it.place.plate(drinks[it.place.drink]) }, PrintJob.Memphis(drinks, cups, ground, marks, order.height))
    }
    private fun box(p: MenuPictures.Place) = MenuRect(p.x - p.width / 2, p.foot - p.height, p.width, p.height)

    /** The outline of a head that ends at `y`, before its teeth; in points. */
    private fun edge(y: Double): List<Spot> {
        val point = 1080 / 440.0; val step = 440 / 14.0
        return (listOf(Spot(0.0, 0.0), Spot(0.0, y)) + (0 until 14).flatMap { listOf(Spot((it + .5) * step, y + TEETH), Spot((it + 1) * step, y)) } + Spot(440.0, 0.0)).map { Spot(it.x * point, it.y * point) }
    }

    /** The shapes behind the glasses and the plinths under them. */
    private fun scene(brush: MemphisBrush, drinks: List<PrintDrink>, stands: List<Stand>, look: Look, mirrored: Boolean) {
        val n = drinks.size; val colors = colors(drinks, stands.map { it.reach }); val forms = forms(n)
        scenery(stands, colors, mirrored).forEach { (outline, fill) -> brush.lay(outline, fill) }
        stands.forEachIndexed { i, s ->
            // Behind the drink itself, not behind the stem; a triangle turns over to hold a bowl.
            val p = s.place; val stem = s.stance < p.width * .7; val form = forms[i % forms.size]
            fun shape(reach: Double) = MemphisBrush.shape(if (form == Form.triangle && stem) Form.funnel else form, Spot(s.x, p.foot - max(p.height * (if (stem) .64 else .56), reach * .86)), reach, p.foot - p.height * 1.08, p.foot, if (i % 2 == 0) -1.0 else 1.0)
            // As large as it can be without running into a name of the row above.
            var reach = s.reach
            fun meets() = MemphisBrush.around(shape(reach)).let { b -> stands.any { it.place.row < p.row && b.x < it.plate.right && b.right > it.plate.x && b.y < it.plate.bottom - 8 && b.bottom > it.plate.y + 8 } }
            while (reach > 100 && meets()) reach *= .96
            brush.lay(shape(reach), Flat(colors[i]))
        }
        var cap = ground
        stands.forEachIndexed { i, s ->
            // A cap keeps clear of the colours beside it.
            val near = colors.subList(max(0, i - 1), min(n, i + 2)) + cap; val others = hues.filter { it !in near }; cap = others[(i * 2 + 1) % others.size]
            val p = s.place; val second = listOf(blue, coral, teal).firstOrNull { it != cap && it != colors[i] } ?: pink
            val (plinth, fills) = plinths(n, look.grain, second, colors[i]).let { it[i % it.size] }
            brush.plinth(plinth, s.x, p.foot, s.plate.y - 8, min(max(s.stance * 1.3, p.cell * .56), s.plate.width - 24), s.stance, cap, fills)
        }
    }

    /** A glass at `foot`, moved so that it stands on the middle of its share, whatever hangs over its rim. */
    private fun stand(p: MenuPictures.Place, drink: PrintDrink, foot: Double, reach: Double, plate: MenuRect): Stand {
        val cup = CupOutline.of(drink); val aside = (cup.axis - .5) * p.width; val room = max(0.0, (p.cell - p.width) / 2 - 4); val x = p.x - aside.coerceIn(-room, room)
        return Stand(MenuPictures.Place(p.drink, p.row, p.column, p.count, x, foot, p.width, p.height, p.cell), x + aside, cup.stance * p.width, reach, plate)
    }

    /** Rows of glasses. Their plates lie on one line, and a short glass gets a taller plinth. */
    private fun lines(drinks: List<PrintDrink>, rows: (Double) -> MenuPictures.Rows, look: Look, plates: List<Double>, talls: List<Double>, mirrored: Boolean): List<Stand> {
        val least = look.low + talls.max() + GAP; val band = rows(least); val first = band.stand(drinks, false); val count = first.last().row + 1
        val high = List(count) { row -> first.filter { it.row == row }.maxOf { it.height } }
        // What the glasses leave of the height goes into the plinths.
        val caption = least + min(look.spare, max(0.0, (band.bottom - band.top - high.sum()) / count - least) * .7)
        return rows(caption).stand(drinks, mirrored).map { p ->
            val wide = plates[p.drink]; val tall = talls[p.row]
            stand(p, drinks[p.drink], p.foot - min(150.0, (high[p.row] - p.height) * .42), min(p.cell * look.reach, high[p.row] * .72), MenuRect(p.x - wide / 2, p.foot + caption - GAP - tall, wide, tall))
        }
    }

    /** Three: the first on a tower between the other two, high enough to clear them, so all of them can be larger than in rows. */
    private fun trio(drinks: List<PrintDrink>, top: Double, bottom: Double, look: Look, plates: List<Double>, tall: Double, mirrored: Boolean): List<Stand> {
        val highs = drinks.map { MenuPigments.stature(it.glass) / MenuPictures.cup(it).body }; val wides = drinks.mapIndexed { i, it -> highs[i] * MenuPictures.cup(it).aspect }
        val sides = max(highs[1], highs[2]); val room = bottom - top - look.low - tall; val scale = minOf(look.tallest, room / (highs[0] + sides), minOf(560 / wides[0], 376 / max(wides[1], wides[2])))
        val spare = max(0.0, room - scale * (highs[0] + sides)); val low = look.low + min(look.spare, spare * .5); val floor = bottom - tall - max(0.0, spare - look.spare) * .3
        return drinks.indices.map { i ->
            val along = listOf(540.0, 200.0, 880.0)[i]; val x = if (mirrored) 1080 - along else along; val height = highs[i] * scale
            val foot = if (i == 0) floor - low - sides * scale else floor - low - (sides * scale - height) * .42
            stand(MenuPictures.Place(i, if (i == 0) 0 else 1, max(0, i - 1), if (i == 0) 1 else 2, x, foot, wides[i] * scale, height, if (i == 0) 400.0 else 392.0), drinks[i], foot,
                if (i == 0) min(300.0, height * .72) else min(206.0, height * .6), MenuRect(x - plates[i] / 2, floor, plates[i], tall))
        }
    }

    /** Black squiggles and a few scraps of colour where the page is still bare, well away from everything that stands on it. */
    private fun strew(room: MemphisRoom, top: Double, tall: Double): List<MemphisMark> {
        val step = 108.0; val dice = PigmentDice(77); val laid = mutableListOf<Spot>(); val marks = mutableListOf<MemphisMark>()
        for (row in 0 until ((tall - top) / step + 1).toInt()) for (column in 0 until 9) {
            // Three tries for each spot.
            for (t in 0 until 3) {
                val at = Spot((column + (if (row % 2 == 0) .4 else .9) + dice.next() * .4 - .2) * step, top + (row + .3 + dice.next() * .4) * step)
                val line = MemphisBrush.squiggle(at, 58.0, dice.next() * 6.28)
                val bare = laid.all { hypot(it.x - at.x, it.y - at.y) > 98 } && line.all { p ->
                    p.x > 14 && p.x < 1066 && p.y > top && p.y < tall - 14 && (0 until 8).all { val a = it * PI / 4; room.free(p.x + cos(a) * 21, p.y + sin(a) * 21) }
                }
                if (!bare) continue
                laid += at
                if (laid.size % 5 == 3) {
                    val r = 17.0; val color = listOf(coral, blue, teal)[laid.size / 5 % 3]
                    marks += MemphisMark.Shape(if (laid.size % 2 == 0) MemphisBrush.oval(at.x, at.y, r) else { val turn = dice.next() * 6.28; List(3) { Spot(at.x + cos(turn + it * 2.094) * r * 1.4, at.y + sin(turn + it * 2.094) * r * 1.4) } }, color)
                } else marks += MemphisMark.Worm(line, 9.5, ink)
                break
            }
        }
        return marks
    }

    // Colours and shapes

    /** Every glass before the colour that is furthest from its own, and no colour twice. */
    private fun colors(drinks: List<PrintDrink>, reach: List<Double>): List<Pigment> {
        fun far(a: Pigment, b: Pigment) = (a.lab - b.lab).let { sqrt(it.x * it.x + it.y * it.y + it.z * it.z) }
        // Far from the page as well, the largest shapes most of all: a clear glass shows best against something deep.
        val worth = drinks.zip(reach) { drink, r -> val own = MenuPictures.voice(drink); hues.map { min(.4, far(it, own)) + far(it, ground) * r / 480 } }
        var best = -1.0; var chosen = emptyList<Int>()
        fun pick(taken: List<Int>, sum: Double) {
            if (taken.size == min(hues.size, drinks.size)) { if (sum > best) { best = sum; chosen = taken }; return }
            for (c in hues.indices) if (c !in taken) pick(taken + c, sum + worth[taken.size][c])
        }
        pick(emptyList(), 0.0)
        return drinks.indices.map { hues[chosen[it % chosen.size]] }
    }

    private fun forms(n: Int) = when (n) {
        1 -> listOf(Form.disc); 2 -> listOf(Form.triangle, Form.disc); 3 -> listOf(Form.burst, Form.disc, Form.arch); 4 -> listOf(Form.disc, Form.triangle, Form.square, Form.arch)
        5 -> listOf(Form.disc, Form.triangle, Form.square, Form.arch, Form.burst); else -> listOf(Form.arch, Form.disc, Form.square, Form.burst, Form.diamond, Form.bloom)
    }

    /** Different blocks under every glass. Black and white carry the patterns; `one` and `two` are the colours between them. */
    private fun plinths(n: Int, grain: Double, one: Pigment, two: Pigment): List<Pair<Plinth, List<Fill>>> {
        val plain = Plinth.drum to listOf(Flat(one)); val stripes = Plinth.drum to listOf(Pattern(Kind.stripes, white, ink, grain * .8)); val checks = Plinth.box to listOf(Pattern(Kind.checks, white, ink, grain))
        if (n == 3) return listOf(Plinth.tower to listOf(Pattern(Kind.stripes, white, ink, grain), Flat(one), Pattern(Kind.dots, white, ink, grain * 1.3), Flat(two), Flat(yellow)), plain, checks)
        val foot = Plinth.foot to listOf(Pattern(Kind.dots, one, white, grain * 1.2))
        return listOf(stripes, if (n == 4) plain else Plinth.bowl to listOf(Flat(one)), checks, if (n == 4) foot else Plinth.box to listOf(Pattern(Kind.squiggles, yellow, ink, grain * 1.5)), Plinth.steps to listOf(Flat(two), Flat(one)), foot)
    }

    /** What fills the page around one, two or three drinks: large pieces in the colours no glass took, running off its sides. */
    private fun scenery(stands: List<Stand>, taken: List<Pigment>, mirrored: Boolean): List<Pair<List<Spot>, Fill>> {
        val free = hues.filter { it !in taken }; val tops = stands.map { it.place.foot - it.place.height }; val floor = stands.last().plate.y
        // They stand on one line with the plinths, so no name lies half on a colour.
        val low = floor - 8
        fun across(x: Double) = if (mirrored) 1080 - x else x
        fun disc(x: Double, y: Double, r: Double) = MemphisBrush.oval(across(x), y, r)
        fun wedge(vararg points: Pair<Double, Double>) = points.map { Spot(across(it.first), it.second) }
        return when (stands.size) {
            1 -> listOf(disc(1040.0, tops[0] + 40, 210.0) to Pattern(Kind.dots, white, ink, 52.0), wedge(-40.0 to floor - 420, 430.0 to low, -40.0 to low) to Flat(free[0]), disc(1050.0, min(floor, low - 170), 170.0) to Flat(free[1]))
            2 -> {
                // One looks out over the shorter glass, where there is most room, and stays clear of what hangs on its rim.
                val short = if (tops[0] > tops[1]) 0 else 1; val x = across(stands[short].x)
                listOf(disc(x + if (x > 540) 90 else -90, tops[short] - 200, 190.0) to Pattern(Kind.dots, white, ink, 44.0), disc(20.0, min(floor, low - 170), 170.0) to Flat(free[0]), wedge(1100.0 to low - 390, 1100.0 to low, 820.0 to low) to Flat(free[1]))
            }
            3 -> { val y = stands[0].place.foot - stands[0].place.height * .6; listOf(disc(10.0, y, 180.0) to Pattern(Kind.dots, white, ink, 44.0), wedge(1100.0 to y - 190, 1100.0 to y + 170, 850.0 to y + 170) to Flat(free[0])) }
            else -> emptyList()
        }
    }
}
