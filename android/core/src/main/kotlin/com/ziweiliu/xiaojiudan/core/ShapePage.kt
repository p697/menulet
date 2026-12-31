package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * 几何 (iOS `ShapeSheet`). A poster of flat tiles, each with one large cut of a second colour, and in each a glass built from
 * circles and straight lines, half in the light and half in the shade. In 1/1080 of the page's width.
 */
object ShapePage {
    val ground = Pigment.of("#F1E7D3")

    /** One closed piece of a cut; where two overlap, the colour turns back. */
    sealed interface Cut {
        class Disc(val x: Double, val y: Double, val r: Double) : Cut
        class Polygon(val points: List<Pair<Double, Double>>) : Cut
        /** An arch that stands on `foot`. */
        class Niche(val x: Double, val y: Double, val r: Double, val foot: Double) : Cut
    }

    /** `foot` is the line the glass stands on; under that is the name's. */
    class Tile(val drink: Int, val cup: ShapeCup, val box: MenuRect, val axis: Double, val foot: Double, val type: Double, val measure: Double,
               val cuts: List<Cut> = emptyList(), val ground: Pigment = ShapePage.ground, val cut: Pigment = ShapePage.ground, val stepped: Boolean = false) {
        fun with(cuts: List<Cut>) = Tile(drink, cup, box, axis, foot, type, measure, cuts, ground, cut, stepped)
        fun with(ground: Pigment, cut: Pigment, stepped: Boolean) = Tile(drink, cup, box, axis, foot, type, measure, cuts, ground, cut, stepped)
        internal val middle get() = box.x + box.width / 2
        internal val wall get() = MenuRect(box.x, box.y, box.width, foot - box.y)
    }

    internal fun plan(order: PrintOrder): PrintPlan {
        // Without a title the tiles start at the very top.
        val top = if (order.head * 440 < 12) 0.0 else order.head * 1080; val high = order.height * 1080
        val cups = order.drinks.map { drink -> ShapeCup(drink.glass, drink.ice, drink.garnish, drink.colors, drink.look) { MenuPigments.pigment(it, drink) } }
        val (size, plain) = tiles(order.drinks, cups, MenuRect(0.0, top, 1080.0, high - top), order.mirrored)
        val tiles = colored(cut(plain, size), order.seed)
        return PrintPlan(tiles.map { tile ->
            val under = tile.box.bottom - tile.foot
            MenuPictures.mark(tile.drink, tile.middle, tile.foot + under / 2 - 2, tile.measure, under - 10, tile.type,
                color = ShapeCup.line(if (tile.stepped) ShapeCup.ink else tile.ground))
        }, tiles.map { tile ->
            val tall = tile.cup.tall * size; val wide = tile.cup.half * 2 * size
            MenuPictures.square(MenuRect((tile.axis - wide / 2) / 1080, (tile.foot - tall) / 1080, wide / 1080, tall / 1080), order.drinks[tile.drink].box)
        }, PrintJob.Shapes(tiles, size, order.height))
    }

    /** Tiles from edge to edge: rows as tall as their glasses need, and in a row a wide glass has a wider tile. All on one scale. */
    private fun tiles(drinks: List<PrintDrink>, cups: List<ShapeCup>, page: MenuRect, mirrored: Boolean): Pair<Double, List<Tile>> {
        val n = drinks.size; val shape = if (n == 3) listOf(3) else MenuPictures.shape(n)
        val (type, air, side) = when (n) {
            1 -> Triple(104.0, 60.0, 90.0)
            2 -> Triple(74.0, 60.0, 30.0)
            3 -> Triple(54.0, 60.0, 22.0)
            4 -> Triple(60.0, 44.0, 34.0)
            5 -> Triple(52.0, 42.0, 22.0)
            else -> Triple(46.0, 36.0, 18.0)
        }
        var start = 0
        val rows = shape.map { count -> (start until start + count).toList().also { start += count } }
        fun left(i: Int) = cups[i].half + cups[i].left
        fun right(i: Int) = cups[i].half + cups[i].right
        fun tall(i: Int) = cups[i].tall + cups[i].top
        /** Tiles wide enough for their glasses, what is left over shared out, and none too narrow for a name. */
        fun widths(row: List<Int>, size: Double): List<Double> {
            if (row.size == 1) return listOf(1080.0)
            val least = if (row.size == 3) 306.0 else 400.0
            var wide = row.map { (left(it) + right(it)) * size + side * 2 }
            repeat(4) { val spare = (1080 - wide.sum()) / row.size; wide = wide.map { max(least, it + spare) } }
            val sum = wide.sum()
            return wide.map { it * 1080 / sum }
        }
        class Words(val type: Double, val lines: Int, val measure: Double)
        /** One line where the name fits, a little smaller if need be; else two, broken where they come out most alike. */
        fun set(i: Int, wide: Double): Words {
            fun em(text: String) = max(.1, PrintDrink.ems(text) * if (drinks[i].latin) 1.16 else 1.0)
            val name = drinks[i].name; val room = wide - 56; val one = room / em(name)
            if (one >= type * .8) return Words(min(type, one), 1, wide - 28)
            val gaps = name.indices.filter { name[it] == ' ' || it > 0 && name[it - 1] == '・' }.ifEmpty { listOf(name.offsetByCodePoints(0, (name.codePointCount(0, name.length) + 1) / 2)) }
            val half = gaps.minOf { max(em(name.take(it)), em(name.drop(it).trimStart())) }; val size = max(37.0, min(type, room / half))
            return Words(size, 2, min(wide - 28, half * size * 1.06 + 12))
        }
        fun captions(size: Double) = rows.map { row -> row.zip(widths(row, size)).maxOf { (i, wide) -> if (set(i, wide).lines == 1) type * 1.2 + 40 else type * 2.3 + 44 } }
        var size = 1120.0
        while (size > 200 && (rows.any { row -> row.sumOf { (left(it) + right(it)) * size + side * 2 } > 1080 } ||
                rows.zip(captions(size)).sumOf { (row, under) -> row.maxOf(::tall) * size + under + air } > page.height)) size -= 4

        val under = captions(size); val needs = rows.zip(under) { row, caption -> row.maxOf(::tall) * size + caption + air }; val spare = (page.height - needs.sum()) / rows.size
        var y = page.y; val laid = mutableListOf<Tile>()
        rows.forEachIndexed { r, row ->
            val end = if (r == rows.lastIndex) page.bottom else (y + needs[r] + spare).roundToInt().toDouble()
            var x = 0.0
            row.zip(widths(row, size)).forEachIndexed { c, (i, wide) ->
                val next = if (c == row.lastIndex) 1080.0 else (x + wide).roundToInt().toDouble()
                val box = MenuRect(if (mirrored) 1080 - next else x, y, next - x, end - y); val words = set(i, next - x)
                // Two and three stand on steps, the shorter ones higher; two steps are the same or clearly not.
                val room = max(0.0, box.height - under[r] - tall(i) * size - air)
                val rise = if (n == 2) room * listOf(.3, .55)[c] else if (n == 3) room * listOf(.3, .62, .42)[c] else 0.0
                laid += Tile(i, cups[i], box, (box.x + box.width / 2 - (right(i) - left(i)) * size * .4).roundToInt().toDouble(),
                    (end - under[r] - floor(rise / 72) * 72).roundToInt().toDouble(), words.type, words.measure)
                x = next
            }
            y = end
        }
        return size to laid
    }

    private enum class Kind { split, seam, niche, sun, slope, quarter, dome, corner }

    private fun cut(tiles: List<Tile>, size: Double): List<Tile> {
        val n = tiles.size
        val kinds = when (n) {
            1 -> listOf(Kind.split)
            2 -> listOf(Kind.seam, Kind.seam)
            3 -> listOf(Kind.slope, Kind.sun, Kind.niche)
            4 -> listOf(Kind.quarter, Kind.slope, Kind.sun, Kind.corner)
            5 -> listOf(Kind.slope, Kind.sun, Kind.dome, Kind.corner, Kind.slope)
            else -> listOf(Kind.corner, Kind.sun, Kind.slope, Kind.niche, Kind.quarter, Kind.dome)
        }
        return tiles.mapIndexed { i, tile ->
            val wall = tile.wall; val wide = wall.width; val high = wall.height; val heart = tile.foot - tile.cup.tall * size * .6
            // The outer side of the row, where nothing stops a shape.
            val left = (tile.middle < 540) != (i % 2 == 1 && n > 4)
            tile.with(when (kinds[i % kinds.size]) {
                Kind.split -> listOf(Cut.Polygon(listOf(tile.axis to wall.y, wall.right to wall.y, wall.right to tile.foot, tile.axis to tile.foot)),
                    Cut.Disc(tile.axis, tile.foot - min(high * .5, 490.0), 455.0))
                // One disc over both tiles, each half in the other's colour.
                Kind.seam -> listOf(Cut.Disc(if (tile.middle < 540) wall.right else wall.x, tiles.sumOf { it.box.y + it.box.height / 2 } / n - 60, 430.0))
                Kind.niche -> { val r = wide * .42; listOf(Cut.Niche(tile.middle, max(wall.y + r + 40, tile.foot - max(tile.cup.tall * size * .72, r)), r, tile.foot)) }
                // Behind the drink and to one side; in a narrow tile it comes up over the rim.
                Kind.sun -> { val r = min(wide * (if (n == 3) .44 else .42), high * .44)
                    listOf(if (n == 3) Cut.Disc(tile.middle, tile.foot - tile.cup.tall * size - r * .1, r) else Cut.Disc(tile.axis + (if (left) 1 else -1) * r * .42, heart, r)) }
                Kind.slope -> { val near = if (left) wall.x else wall.right; val far = if (left) wall.right else wall.x
                    listOf(Cut.Polygon(listOf(near + (far - near) * .16 to wall.y, far to wall.y, far to tile.foot))) }
                Kind.quarter -> listOf(Cut.Disc(if (left) wall.right else wall.x, tile.foot, min(wide * .92, high * .94)))
                Kind.corner -> listOf(Cut.Disc(if (left) wall.x else wall.right, wall.y, min(wide * .86, high * .9)))
                Kind.dome -> listOf(Cut.Disc(tile.axis, tile.foot, min(wide * .47, high * .8)))
            })
        }
    }

    // The colours

    private val cream = ground; private val sand = Pigment.of("#E6CF9F"); private val yellow = Pigment.of("#F4B728"); private val red = Pigment.of("#DB3823")
    private val pink = Pigment.of("#F0A3B5"); private val sky = Pigment.of("#B7DAE1"); private val blue = Pigment.of("#1D4FB8"); private val green = Pigment.of("#0E7560")
    private val ink = ShapeCup.ink
    /** The pairs that sing together: a tile, and what is cut into it. */
    private val pairs = listOf(red to sand, red to pink, ink to sky, ink to red, ink to yellow, blue to pink, blue to yellow, blue to sky, green to sky, green to yellow, green to pink,
        yellow to cream, yellow to red, yellow to blue, pink to red, pink to cream, pink to blue, sky to blue, sky to yellow, sky to red, sand to red, sand to green, sand to ink)

    private fun far(a: Pigment, b: Pigment): Double { val d = a.lab - b.lab; return sqrt(d.x * d.x + d.y * d.y + d.z * d.z) }

    /** Every drink before the colours that show it best, no ground twice, and neighbours that differ. */
    private fun colored(tiles: List<Tile>, seed: Int): List<Tile> {
        val n = tiles.size
        // On a black step nothing else is black, and two show their drinks before each other's colours as well.
        val open = pairs.indices.filter { n > 3 || pairs[it].first != ink && pairs[it].second != ink }
        fun worth(tile: Tile, pair: Pair<Pigment, Pigment>): Double {
            val voices = tile.cup.layers; val behind = voices.minOf { far(it, pair.second) }; val around = voices.minOf { far(it, pair.first) }
            return min(.3, behind) + min(.3, around) + minOf(behind, around, .2) + far(pair.first, pair.second) * .2
        }
        // One or two drinks alone would always get the same few colours, so there chance has a say.
        val dice = PigmentDice(seed % 9973)
        val whim = pairs.map { if (n < 3) dice.next() * .16 else 0.0 }
        // What each tile likes, best first. The best cut or two for every ground: with more, the search would take too long.
        val liked = tiles.map { tile ->
            val seen = HashMap<Pigment, Int>()
            open.map { it to worth(tile, pairs[it]) + whim[it] + if (n == 2) worth(tiles[1 - tile.drink], pairs[it]) else 0.0 }.sortedByDescending { it.second }
                .filter { (pair, _) -> seen.merge(pairs[pair].first, 1, Int::plus)!! <= if (n > 5) 1 else 2 }
        }
        /** Along an edge, not only at a corner. */
        fun touch(a: MenuRect, b: MenuRect): Boolean {
            val wide = min(a.right, b.right) - max(a.x, b.x) + 3; val high = min(a.bottom, b.bottom) - max(a.y, b.y) + 3
            return wide >= 0 && high >= 0 && max(wide, high) > 20
        }
        val beside = tiles.indices.map { i -> (0 until i).filter { touch(tiles[i].box, tiles[it].box) } }
        val rest = DoubleArray(n + 1); for (i in n - 1 downTo 0) rest[i] = rest[i + 1] + liked[i].first().second
        var best = -9.0; var chosen = IntArray(0); val taken = IntArray(n)
        fun pick(i: Int, sum: Double) {
            if (i == n) { if (sum > best) { best = sum; chosen = taken.copyOf() }; return }
            if (sum + rest[i] <= best) return
            for ((k, value) in liked[i]) {
                val mine = pairs[k]
                if ((0 until i).any { pairs[taken[it]].first == mine.first }) continue
                var cost = 0.0
                for (j in 0 until i) if (pairs[taken[j]].second == mine.second) cost += .08
                for (j in beside[i]) {
                    val other = pairs[taken[j]]
                    if (other.second == mine.first || other.first == mine.second) cost += .35
                    if ((other.first.lab.x < .66) == (mine.first.lab.x < .66)) cost += .07
                }
                taken[i] = k
                pick(i + 1, sum + value - cost)
            }
        }
        pick(0, 0.0)
        // More tiles than there are grounds: the rest take turns.
        if (chosen.size < n) chosen = IntArray(n) { liked[it][it % liked[it].size].first }
        return tiles.mapIndexed { i, tile ->
            // Two share their colours, the other way round.
            val (own, cut) = if (n == 2 && i == 1) pairs[chosen[0]].let { it.second to it.first } else pairs[chosen[i]]
            tile.with(own, cut, n < 4)
        }
    }
}
