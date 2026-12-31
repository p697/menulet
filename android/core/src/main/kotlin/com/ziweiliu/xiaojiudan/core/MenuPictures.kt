package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * What the pages made from the pictures of the drinks have in common (iOS `MenuPicture`): how large a glass stands beside
 * another, and where. Lengths are in 1/1080 of the page's width unless they say otherwise.
 */
internal object MenuPictures {
    /** The painted part of a drink's picture. `body` is the glass without its garnish, as a share of the painted height. */
    class Cup(val aspect: Double, val body: Double)

    /** How far a glass is filled, as the share its whole depth is of the drink's, and its height to its width. */
    private fun build(glass: Glassware): Pair<Double, Double> = when (glass) {
        Glassware.coupe, Glassware.margarita -> 1.16 to 1.38
        Glassware.martini -> 1.16 to 1.89
        Glassware.nickAndNora -> 1.16 to 2.2
        Glassware.flute -> 1.12 to 4.6
        Glassware.collins, Glassware.hurricane -> 1.22 to 2.9
        Glassware.highball -> 1.22 to 2.5
        Glassware.wine -> 1.22 to 1.93
        Glassware.irishCoffee -> 1.27 to 2.18
        Glassware.shot -> 1.27 to 1.44
        Glassware.rocks, Glassware.snifter -> 1.35 to 1.28
        Glassware.teacup -> 1.35 to 1.12
        Glassware.copperMug -> 1.45 to 1.45
        Glassware.julep -> 1.45 to 1.9
        Glassware.tiki -> 1.45 to 2.7
    }

    /** How far a garnish stands above the rim is not measured, but the surface and the width of the drink are. */
    fun cup(drink: PrintDrink): Cup {
        val (filled, slender) = build(drink.glass)
        val cut = drink.cut ?: run {
            // Nobody painted it, so it is built with a ruler and a pair of compasses, and those know its size.
            val built = ShapeCup(drink.glass, drink.ice, drink.garnish, drink.colors, drink.look)
            return Cup((built.half * 2 + built.left + built.right) / (built.tall + built.top), built.tall / (built.tall + built.top))
        }
        val box = drink.box; val tall = max(.01, box.foot - box.top); val depth = (box.foot - box.surface) * filled
        val widest = cut.profile.mapNotNull { it.getOrNull(1) }.maxOrNull()?.div(50)
        val body = if (widest == null) depth else sqrt(depth * widest * slender)
        return Cup((box.right - box.left) / tall, (body / tall).coerceIn(.4, 1.0))
    }

    /** One glass on the page: the middle of its share of the row, where it stands, and the painted part of its picture. */
    class Place(val drink: Int, val row: Int, val column: Int, val count: Int, val x: Double, val foot: Double, val width: Double, val height: Double, val cell: Double) {
        /** In page widths. */
        val body get() = MenuRect((x - width / 2) / 1080, (foot - height) / 1080, width / 1080, height / 1080)
        /** The square its print fills, in page widths, whether or not there is one. */
        fun plate(drink: PrintDrink): MenuRect = square(body, drink.box)
    }

    fun square(body: MenuRect, box: PlateBox): MenuRect {
        val side = body.height / (box.foot - box.top)
        return MenuRect(body.x + body.width / 2 - side * (box.left + box.right) / 2, body.bottom - side * box.foot, side, side)
    }

    private val shapes = mapOf(1 to listOf(1), 2 to listOf(2), 3 to listOf(1, 2), 4 to listOf(2, 2), 5 to listOf(2, 3), 6 to listOf(3, 3),
        7 to listOf(2, 3, 2), 8 to listOf(3, 2, 3), 9 to listOf(3, 3, 3))
    fun shape(n: Int): List<Int> = shapes[n] ?: (0 until n step 3).map { min(3, n - it) }

    /**
     * Stands up to nine drinks in rows on one scale: a coupe is a coupe beside a highball, whatever hangs on its rim. `step` is
     * how far a glass stands below its row, by row, place and how many stand there; keep it within the caption.
     */
    class Rows(val top: Double, val bottom: Double, val caption: Double, val sides: List<Pair<Double, Double>> = listOf(40.0 to 1040.0),
               val fill: Double = .84, val tallest: Double = 700.0, val step: (Int, Int, Int) -> Double = { _, _, _ -> 0.0 }) {
        fun cell(row: Int, count: Int): Double = sides[min(row, sides.size - 1)].let { (it.second - it.first) / count }

        /** Whether any name needs a second line at `type`, with `margin` kept free of its share of the row. */
        fun wraps(drinks: List<PrintDrink>, type: Double, margin: Double = 24.0): Boolean {
            var start = 0
            return shape(drinks.size).withIndex().any { (row, count) ->
                drinks.subList(start, start + count).any { it.ems * type * 1.04 > cell(row, count) - margin }.also { start += count }
            }
        }

        fun stand(drinks: List<PrintDrink>, mirrored: Boolean): List<Place> {
            val cups = drinks.map(::cup)
            val tall = DoubleArray(drinks.size) { MenuPigments.stature(drinks[it].glass) / cups[it].body }; val wide = DoubleArray(drinks.size) { tall[it] * cups[it].aspect }
            var start = 0
            val rows = shape(drinks.size).map { count -> (start until start + count).also { start += count } }
            val highest = rows.map { row -> row.maxOf { tall[it] } }
            var scale = min(tallest, (bottom - top - caption * rows.size) / highest.sum())
            rows.forEachIndexed { r, row -> row.forEach { scale = min(scale, cell(r, row.count()) * fill / wide[it]) } }
            val air = max(0.0, bottom - top - highest.sumOf { it * scale + caption }) / rows.size; val several = rows.size > 1
            var y = top; val places = mutableListOf<Place>()
            rows.forEachIndexed { r, row ->
                y += air * if (several) .5 else .7
                val foot = y + highest[r] * scale; val count = row.count(); val cell = cell(r, count); val side = sides[min(r, sides.size - 1)]
                row.forEachIndexed { c, i ->
                    val along = side.first + cell * (c + .5)
                    places += Place(i, r, c, count, if (mirrored) 1080 - along else along, foot + step(r, c, count), wide[i] * scale, tall[i] * scale, cell)
                }
                y = foot + caption + air * if (several) .5 else .3
            }
            return places
        }
    }

    /**
     * Three stand as a group, the second between the others and higher up, where each can be larger than in two rows. The outer two stand
     * no lower than `bottom`; of any height to spare, `lift` stays under them.
     */
    fun trio(drinks: List<PrintDrink>, top: Double, bottom: Double, width: Double, air: Double, lift: Double, mirrored: Boolean): List<Place> {
        val cups = drinks.map(::cup); val tall = DoubleArray(3) { MenuPigments.stature(drinks[it].glass) / cups[it].body }; val wide = DoubleArray(3) { tall[it] * cups[it].aspect }
        val room = bottom - top; val middle = tall[1]; val outer = max(tall[0], tall[2]); val scale = min((width - air * 2) / wide.sum(), room / max(outer, middle * 1.3))
        val drop = min(room - middle * scale, middle * scale * .75); val high = max(outer * scale, middle * scale + drop); val foot = top + high + (room - high) * (1 - lift)
        var x = (1080 - wide.sum() * scale - air * 2) / 2
        return drinks.indices.map { i ->
            val own = wide[i] * scale; val along = x + own / 2; x += own + air
            Place(i, 0, i, 3, if (mirrored) 1080 - along else along, foot - if (i == 1) drop else 0.0, own, tall[i] * scale, own + air * 2)
        }
    }

    /** A name's mark in 1/1080 of the page's width. */
    fun mark(drink: Int, x: Double, y: Double, width: Double, height: Double, type: Double, angle: Double = 0.0, color: Pigment = MenuPigments.ink) =
        PrintMark(drink, x / 1080, y / 1080, width / 1080, height / 1080, type / 1080, angle, color)

    /** Louder by `amount`. A pale yellow would only turn greenish, so it goes to gold instead. */
    fun rich(color: Pigment, amount: Double): Pigment {
        val grey = (color.r + color.g + color.b) / 3
        fun one(v: Double) = (grey + (v - grey) * amount).coerceIn(0.0, 1.0)
        val c = Pigment(one(color.r), one(color.g), one(color.b)); val light = c.r * .3 + c.g * .59 + c.b * .11
        return if (light > .7 && c.r > c.b + .235 && c.g > c.b + .196) c.mix(Pigment.of("#F0A400"), .42) else c
    }

    /** A drink's own colour at full voice, for things that take their colour from it. */
    fun voice(drink: PrintDrink): Pigment = rich(drink.colors.first().mix(drink.colors.last(), .4), 1.9)

    // 彩窗. Light falls through each glass and colours the panes around it.

    /** A round light, in page widths. */
    class Glow(val x: Double, val y: Double, val r: Double, val color: Pigment)

    private val panes = listOf("#2A4FC4", "#7B1FA0", "#0E8A7D", "#C2185B", "#1E6BD6", "#5A2FC0").map(Pigment::of)
    private val corners = listOf(.083 to .292, .926 to .264, .056 to .694, .963 to .736, .5 to .556, .278 to .958, .759 to .972)

    fun window(order: PrintOrder): PrintPlan {
        val drinks = order.drinks; val n = drinks.size; val H = order.height * 1080
        val sides = if (n == 5) listOf(110.0 to 970.0, 30.0 to 1050.0) else listOf(30.0 to 1050.0)
        var start = 0
        // A name too long for one line gets a taller plate, and so does every other on the page.
        val two = shape(n).withIndex().any { (row, count) ->
            val side = sides[min(row, sides.size - 1)]; val cell = (side.second - side.first) / count
            drinks.subList(start, start + count).any { it.ems * 42 > (cell - 46) * 1.3 }.also { start += count }
        }
        val plate = if (two) 96.0 else 62.0
        val places = Rows(order.head * 1080 + 24, H - 44, plate + 16, sides, tallest = 1080 * .66).stand(drinks, order.mirrored)
        val glows = corners.mapIndexed { i, (x, y) -> Glow(x, y * order.height, .389, panes[i % panes.size]) } + places.map { place ->
            // Lamplight behind the drink, warmer or cooler as this drink always has it.
            val drink = drinks[place.drink]
            Glow(place.x / 1080, (place.foot - place.height / 2) / 1080, max(place.height, place.cell) * .82 / 1080,
                voice(drink).mix(Pigment.of(if (drink.seed % 2 == 1) "#FFD45E" else "#FFE9A0"), .45))
        }
        return PrintPlan(places.map { mark(it.drink, it.x, it.foot + 8 + plate / 2, it.cell - 24, plate, 42.0) }, places.map { it.plate(drinks[it.drink]) },
            PrintJob.Window(drinks, places.map { it.body }, Pigment.of("#22338F"), glows, (if (n > 3) 104 else 124) / 1080.0, (if (n > 3) 46 else 60) / 1080.0, order.seed, order.height))
    }
}
