package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * 色幕 (iOS `CurtainSheet`). A length of dyed paper for every drink, hung side by side from the top of the page down to a cream foot with
 * the title. Each is dipped a second time, darker, up to where its glass stands, and carries the name from the top down. In 1/1080 of the
 * page's width.
 */
object CurtainPage {
    val ground = Pigment.of("#F7F1E4")
    /** From one upright letter to the next, and from one line of a name to its second, in its type size. */
    internal const val STEP = 1.09
    internal const val TURN = 1.15

    internal fun plan(order: PrintOrder): PrintPlan {
        val drinks = order.drinks
        // From the left; on a mirrored page the first drink hangs on the right.
        val row = if (order.mirrored) drinks.indices.reversed().toList() else drinks.indices.toList()
        val glasses = row.map { Glass(drinks[it]) }; val floor = (order.height - order.tail) * 1080
        val rail = Rail(glasses, row.map { runs(drinks[it].name, drinks[it].ems) }, order.head * 1080 + 36, floor, order.mirrored).best()
        val dyes = Dye.choose(row.mapIndexed { k, i -> val look = drinks[i].colors.first().mix(drinks[i].colors.last(), .4).lab; val seen = glasses[k].outline.color.lab
            Lab(look.x * .4 + seen.x * .6, look.y * .4 + seen.y * .6, look.z * .4 + seen.z * .6) })
        val boxes = glasses.mapIndexed { k, glass -> val wide = glass.width * rail.scale; val tall = glass.height * rail.scale
            MenuRect(rail.axes[k] - glass.outline.axis * wide, rail.feet[k] - tall, wide, tall) }
        val marks = row.mapIndexed { k, i ->
            val name = rail.names[k]; val deep = dyes[k].deep
            MenuPictures.mark(i, name.box.x + name.box.width / 2, name.box.y + name.box.height / 2, name.box.width, name.box.height, name.type,
                color = Pigment(deep.r * .225 + .022, deep.g * .225 + .025, deep.b * .225 + .03))
        }
        val cups = drinks.indices.map { i -> boxes[row.indexOf(i)].let { MenuRect(it.x / 1080, it.y / 1080, it.width / 1080, it.height / 1080) } }
        return PrintPlan(marks, cups.mapIndexed { i, cup -> MenuPictures.square(cup, drinks[i].box) }, PrintJob.Curtain(drinks, cups, ground,
            row.mapIndexed { k, i -> CurtainPaint.Hanging(i, rail.edges[k], rail.edges[k + 1], dyes[k].up, dyes[k].deep, boxes[k], rail.axes[k], glasses[k].outline.axis, glasses[k].outline.stance) }, floor, order.height))
    }

    // Names

    /**
     * Chinese and Japanese names stand upright, letter under letter, with a short number set across in the place of one letter. Null for
     * any other name: that is turned whole, so that it begins at the top.
     */
    internal fun letters(name: String): List<String>? {
        val cells = mutableListOf<String>(); var number = ""
        for (code in name.codePoints().toArray()) {
            val letter = String(Character.toChars(code))
            val wide = letter in dots || code in 0x2E80..0xABFF || code in 0xF900..0xFAFF || code in 0xFF00..0xFFEF || code >= 0x20000
            if (code < 128 && Character.isLetterOrDigit(code)) { number += letter; continue }
            if (!wide && letter != " " || number.length > 3) return null
            if (number.isNotEmpty()) cells += number
            if (wide) cells += letter
            number = ""
        }
        if (number.length > 3 || cells.all { cell -> cell.all { it.code < 128 } }) return null
        return if (number.isEmpty()) cells else cells + number
    }
    private val dots = setOf("・", "·", "•")
    /** Two lines part at a dot between two words, which then falls away, or else in the middle. */
    internal fun split(letters: List<String>): List<List<String>> {
        val middle = (letters.size + 1) / 2
        val dot = letters.indices.toList().dropLast(1).filter { letters[it] in dots }.minByOrNull { abs(it + 1 - middle) } ?: return listOf(letters.take(middle), letters.drop(middle))
        return listOf(letters.take(dot), letters.drop(dot + 1))
    }
    internal fun rightToLeft(name: String) = name.any { it.code in 0x590..0x8FF || it.code in 0xFB1D..0xFEFC }

    /** How long a name runs and how broad it is, in its own type size, on one line and on two. */
    internal class Run(val length: Double, val breadth: Double)
    private fun runs(name: String, ems: Double): List<Run> {
        letters(name)?.let { letters ->
            val one = Run(letters.size * STEP - .09, 1.0)
            return if (letters.size < 6) listOf(one) else listOf(one, Run(split(letters).maxOf { it.size } * STEP - .09, 1 + TURN))
        }
        val whole = ems * 1.12; val breadth = if (rightToLeft(name)) 1.0 else .8; val one = Run(whole + .04, breadth)
        // Arabic goes further over and under its line than Latin does.
        val second = if (rightToLeft(name)) 1.45 else TURN
        val part = name.indices.filter { name[it] == ' ' }.minOfOrNull { max(PrintDrink.ems(name.take(it)), PrintDrink.ems(name.drop(it + 1))) / ems } ?: return listOf(one)
        return if (part > .88) listOf(one) else listOf(one, Run(whole * max(.52, part + .02) + .04, breadth + second))
    }

    /** A glass in the height of a highball: the whole of its picture, garnish and all. */
    private class Glass(drink: PrintDrink) {
        val outline = CupOutline.of(drink); private val cup = MenuPictures.cup(drink); val height = MenuPigments.stature(drink.glass) / cup.body; val width = height * cup.aspect
        /** Half of what has to stand on its own colour: most of the foot. */
        val stand = width * outline.stance / 2 * .82
        /** To either side of the middle of its foot, row by row; less than nothing where there is no glass. */
        val left = DoubleArray(CupOutline.ROWS) { row -> outline.sides[row]?.let { (outline.axis - it.start) * width } ?: Double.NaN }
        val right = DoubleArray(CupOutline.ROWS) { row -> outline.sides[row]?.let { (it.endInclusive - outline.axis) * width } ?: Double.NaN }
    }

    /**
     * Where everything hangs and stands. The glasses go up and down in turn, so each can be wider than its hanging and reach before its
     * neighbours'; the search is for the largest glasses that still leave their names large.
     */
    private class Rail(val glasses: List<Glass>, val runs: List<List<Run>>, val top: Double, val floor: Double, val mirrored: Boolean) {
        class Name(val box: MenuRect, val type: Double)
        class Plan(val scale: Double, val axes: DoubleArray, val feet: DoubleArray, val edges: DoubleArray, val names: List<Name>)
        private class Found(val type: Double, val line: Int)

        private val n = glasses.size
        /** The largest a name is set; the least one that is easy to read on a phone. */
        private val most = listOf(206.0, 206.0, 156.0, 120.0, 104.0, 92.0, 80.0)[min(n, 6)]
        private val least = 37.0

        fun best() = if (n == 1) portrait() else several()

        /** One drink: the glass as large as the page, and the name beside it from the top. */
        private fun portrait(): Plan {
            val glass = glasses[0]; val foot = floor - 112; var best = -Double.MAX_VALUE; var plan: Plan? = null
            for (run in runs[0]) {
                var type = most
                while (type >= 20) {
                    if (run.length * type < (floor - top) * .68 || type < 27) {
                        val broad = run.breadth * type; val room = PAGE - 72 - broad - 74; val scale = minOf(880 / glass.height, (foot - top - 40) / glass.height, room / glass.width); val worth = ln(scale) + .5 * ln(type)
                        if (worth > best) {
                            best = worth
                            val left = 44 + (room - glass.width * scale) / 2; val axis = glass.outline.axis
                            val x = if (mirrored) PAGE - left - glass.width * (1 - axis) * scale else left + glass.width * axis * scale; val high = min(floor - top - 60, run.length * type * 1.2)
                            plan = Plan(scale, doubleArrayOf(x), doubleArrayOf(foot), doubleArrayOf(.0, PAGE), listOf(Name(MenuRect(if (mirrored) 72.0 else PAGE - 72 - broad, top, broad, high), type)))
                        }
                    }
                    type -= 6
                }
            }
            return plan!!
        }

        private fun several(): Plan {
            var best = -Double.MAX_VALUE; var plan: Plan? = null
            val low = floor - if (n == 2) 100 else 84; val play = if (n > 3) 34.0 else if (n == 3) 50.0 else .0
            for (up in listOf(1, 0)) for (step in 0..14) {
                val rise = step * 40.0; val early = if (rise < 150) .22 * (1 - rise / 150) else .0
                val feet = DoubleArray(n) { i -> if (i % 2 == up) low - rise - HIGH[i / 2 % 3] * play else low - LOW[i / 2 % 3] * play }
                var scale = 1100.0
                while (scale > 120) {
                    val now = scale; scale *= .97
                    // Even with every name at its largest this would be no better, and smaller glasses less so.
                    if (ln(now) + (if (n == 2) .55 else .51) * ln(most) - early <= best) break
                    if (glasses.indices.any { feet[it] - glasses[it].height * now <= top + 70 }) continue
                    val axes = axes(feet, now) ?: continue
                    val edges = edges(axes, now); val centres = DoubleArray(n) { (edges[it] + edges[it + 1]) / 2 }
                    val found = List(n) { largest(it, centres[it], edges[it + 1] - edges[it], axes, feet, now) }
                    val smallest = found.minOf { it.type }; val even = min(most, smallest / .86); val types = found.map { min(it.type, even) }
                    val aside = (0 until n).sumOf { abs(axes[it] - centres[it]) } / PAGE
                    // A name that runs down in one line is the finer one.
                    val broken = found.count { it.line > 0 }
                    val worth = ln(now) + (if (n == 2) .4 else .36) * ln(types.sum() / n) + .15 * ln(smallest) - .5 * aside - .06 * broken - early - max(.0, least - smallest) * .1
                    if (worth <= best) continue
                    best = worth
                    plan = Plan(now, axes, feet, edges, List(n) { i ->
                        val run = runs[i][found[i].line]; val broad = run.breadth * types[i]; val end = end(i, centres[i], broad, axes, feet, now)
                        // Some air for a reader who has asked for larger type.
                        Name(MenuRect(centres[i] - broad / 2, top, broad, max(30.0, min(end - top, run.length * types[i] * 1.2))), types[i])
                    })
                }
            }
            return plan ?: squeezed(low)
        }

        /** Nothing fits as it should, which only names and glasses out of all proportion bring about: small ones in even shares. */
        private fun squeezed(low: Double): Plan {
            val share = PAGE / n; val scale = glasses.minOf { min(share * .9 / it.width, (low - top) * .5 / it.height) }
            val centres = DoubleArray(n) { (it + .5) * share }; val type = runs.maxOf { it.last().breadth }.let { min(least, share * .8 / it) }
            return Plan(scale, DoubleArray(n) { centres[it] - glasses[it].width * scale * (.5 - glasses[it].outline.axis) }, DoubleArray(n) { low }, DoubleArray(n + 1) { it * share },
                List(n) { i -> val broad = runs[i].last().breadth * type; Name(MenuRect(centres[i] - broad / 2, top, broad, (low - top) * .45), type) })
        }

        /** As near to an even spacing as the outlines of the glasses allow, or null where they do not fit the page. */
        private fun axes(feet: DoubleArray, scale: Double): DoubleArray? {
            val share = PAGE / n; val rows = CupOutline.ROWS; val margin = 16.0; val gaps = DoubleArray(n * n)
            for (j in 1 until n) for (i in 0 until j) {
                val a = glasses[i]; val b = glasses[j]; val high = a.height * scale; val other = b.height * scale
                var gap = if (j == i + 1) max(.66 * share, (a.stand + b.stand) * scale + 22) else .3 * share * (j - i)
                for (k in 0 until rows) {
                    val reach = a.right[k]
                    if (reach.isNaN()) continue
                    val y = feet[i] - high * (1 - (k + .5) / rows); val at = floor((1 - (feet[j] - y) / other) * rows).toInt()
                    for (q in max(0, at - 1)..min(rows - 1, at + 1)) if (!b.left[q].isNaN()) gap = max(gap, (reach + b.left[q]) * scale + 14)
                }
                gaps[i * n + j] = gap
            }
            val first = DoubleArray(n) { margin + glasses[it].outline.axis * glasses[it].width * scale }; val last = DoubleArray(n) { PAGE - margin - (1 - glasses[it].outline.axis) * glasses[it].width * scale }
            for (j in 0 until n) for (i in 0 until j) first[j] = max(first[j], first[i] + gaps[i * n + j])
            for (i in n - 1 downTo 0) for (j in i + 1 until n) last[i] = min(last[i], last[j] - gaps[i * n + j])
            if ((0 until n).any { first[it] > last[it] }) return null
            val axes = DoubleArray(n) { (it + .5) * share }
            for (turn in 0 until 100) {
                var moved = .0
                for (j in 1 until n) for (i in 0 until j) {
                    val gap = gaps[i * n + j]; val apart = axes[j] - axes[i]
                    if (apart < gap) { val push = (gap - apart) / 2; axes[i] -= push; axes[j] += push; moved = max(moved, push) }
                }
                for (i in 0 until n) axes[i] = min(last[i], max(first[i], axes[i]))
                if (moved < .1) break
            }
            return axes
        }

        /** Hangings of about one width, each with its glass near the middle and the whole of its stand on it. */
        private fun edges(axes: DoubleArray, scale: Double): DoubleArray {
            val edges = DoubleArray(n + 1) { if (it == 0) .0 else if (it == n) PAGE else (axes[it - 1] + axes[it]) / 2 }
            repeat(40) { for (i in 1 until n) {
                val left = edges[i - 1]; val right = edges[i + 1]; val wish = (.25 * (2 * (axes[i - 1] + axes[i]) - left - right) + .7 * (left + right)) / 1.9
                edges[i] = max(axes[i - 1] + glasses[i - 1].stand * scale + 10, min(axes[i] - glasses[i].stand * scale - 10, wish))
            } }
            return edges
        }

        /** How far down a name of this breadth may run before it comes to a glass. */
        private fun end(i: Int, centre: Double, broad: Double, axes: DoubleArray, feet: DoubleArray, scale: Double): Double {
            var end = floor - 40; val rows = CupOutline.ROWS
            for (j in 0 until n) {
                val glass = glasses[j]; val high = glass.height * scale; val air = if (i == j) 0 else 10; val low = centre - broad / 2 - air; val far = centre + broad / 2 + air
                for (k in 0 until rows) {
                    val left = glass.left[k]
                    if (left.isNaN() || axes[j] - left * scale >= far || axes[j] + glass.right[k] * scale <= low) continue
                    end = min(end, feet[j] - high * (1 - k / rows.toDouble()) - if (i == j) 34 else 18)
                    break
                }
            }
            return end
        }

        /** The largest type a name can have on its hanging, on one line, or on two where that helps a lot. */
        private fun largest(i: Int, centre: Double, share: Double, axes: DoubleArray, feet: DoubleArray, scale: Double): Found {
            var best = Found(12.0, 0)
            runs[i].forEachIndexed { line, run ->
                var type = min(most, (share - if (n > 4) 16 else 28) / run.breadth)
                while (type > 12) {
                    // A narrower name never ends higher, so whatever is too long for this end is skipped at once.
                    val room = end(i, centre, run.breadth * type, axes, feet, scale) - top
                    if (run.length * type <= room) break
                    type -= max(1.5, floor((type - max(12.0, room / run.length)) / 1.5) * .5)
                }
                if (type > best.type * (if (best.type < 52) 1.25 else 1.8) || line == 0 && type > 12) best = Found(type, line)
            }
            return best
        }

        private companion object {
            const val PAGE = 1080.0
            val HIGH = doubleArrayOf(.35, .0, .9)
            val LOW = doubleArrayOf(.0, .9, .35)
        }
    }

    /** The paint cards: the colour of a hanging, and what it turns to when it is dipped again. `clear` is how gladly a drink with next to no colour takes this one. */
    internal class Dye private constructor(up: String, deep: String, val clear: Double = .3) {
        val up = Pigment.of(up); val deep = Pigment.of(deep)
        private val light = this.up.lab; private val mean = (this.up.lab + this.deep.lab) / 2.0

        companion object {
            private val cards = listOf(
                Dye("#F2836C", "#CF4634"), Dye("#F2A3AC", "#D25F7C"), Dye("#F5C6BE", "#DE8B86"), Dye("#F9BC8F", "#E3814C"), Dye("#F79B52", "#D9641F"),
                Dye("#F5B94F", "#EC9C2E"), Dye("#F7D76E", "#EAB431"), Dye("#F4E79C", "#DFC546"), Dye("#CFDB88", "#90A64A"), Dye("#BBD5A6", "#74A36C"),
                Dye("#9BD0B8", "#4B997F", .14), Dye("#82C8D0", "#2B8A9B"), Dye("#A2C7E6", "#4A80BD", .07), Dye("#C4AFDF", "#7F62AC", .12),
                Dye("#D793B4", "#9A4675"), Dye("#E0B48A", "#AB6F41"), Dye("#D3A686", "#8A523B"), Dye("#EDDDBE", "#D2B27E", .06), Dye("#C5D6DB", "#84A3AE", .0))

            /** One card for every drink, from the left: near its own colour, never the same twice, and clearly another than the one beside it. */
            fun choose(drinks: List<Lab>): List<Dye> {
                val wishes = drinks.map { c ->
                    val loud = c.chroma; val pale = if (c.x > .8) ((.06 - loud) / .025).coerceIn(.0, 1.0).let { it * it * (3 - 2 * it) } else .0
                    cards.indices.map { k ->
                        val m = cards[k].mean; val own = m.chroma; val hue = if (loud > 1e-6) hypot(c.y / loud - m.y / own, c.z / loud - m.z / own) * min(1.0, loud / .05) else .0
                        (pale * cards[k].clear + (1 - pale) * (hue * .5 + abs(loud - own) * 1.1 + abs(c.x - m.x - .03) * .75)) to k
                    }.sortedBy { it.first }.take(9)
                }
                val clash = Array(cards.size) { a -> DoubleArray(cards.size) { b -> (cards[a].light - cards[b].light).let { sqrt(it.x * it.x + it.y * it.y + it.z * it.z) } } }
                var best = Double.MAX_VALUE; var chosen = intArrayOf(); val taken = IntArray(drinks.size)
                fun pick(at: Int, sum: Double) {
                    if (sum >= best) return
                    if (at == drinks.size) { best = sum; chosen = taken.copyOf(); return }
                    for ((cost, card) in wishes[at]) {
                        var all = sum + cost
                        for (i in 0 until at) { val beside = i == at - 1; all += max(.0, (if (beside) .1 else .06) - clash[taken[i]][card]) * (if (beside) 5 else 4) + if (taken[i] == card) 1 else 0 }
                        taken[at] = card
                        pick(at + 1, all)
                    }
                }
                pick(0, .0)
                return chosen.map { cards[it] }
            }
        }
    }
}
