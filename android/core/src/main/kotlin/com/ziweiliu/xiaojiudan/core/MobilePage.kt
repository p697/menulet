package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * 悬 (iOS `MobileSheet`). A mobile of bent black wire: every glass hangs from a small yoke, a few painted leaves hold the balance, and each
 * arm hangs from a point on the arm above it. The rest is air, and the title in red at the foot. In 1/1080 of the page's width, laid out for
 * a page read from the left and turned around as a whole for the other.
 */
object MobilePage {
    val ground = Pigment.of("#F3ECDD")
    internal val ink = Pigment.of("#17171A"); internal val red = Pigment.of("#E0301E"); internal val yellow = Pigment.of("#F5B31B")

    internal fun plan(order: PrintOrder): PrintPlan {
        val drinks = order.drinks; val tall = order.height * 1080
        val mobile = Mobile(drinks, tall - order.tail * 1080 - 26, order.mirrored).hung()
        fun turned(at: Spot) = if (order.mirrored) Spot(1080 - at.x, at.y) else at
        val marks = flecks(tall) + mobile.marks.map { mark -> when (mark) {
            is MobileMark.Blade -> MobileMark.Blade(mark.outline.map(::turned), mark.color)
            is MobileMark.Line -> MobileMark.Line(turned(mark.from), turned(mark.to), mark.weight, mark.color, mark.alpha)
            is MobileMark.Dot -> MobileMark.Dot(turned(mark.at), mark.radius, mark.color)
            is MobileMark.Eye -> MobileMark.Eye(turned(mark.at), mark.radius, mark.weight, mark.color)
        } }
        val cups = mobile.glasses.map { val box = it.box; MenuRect((if (order.mirrored) 1080 - box.right else box.x) / 1080, box.y / 1080, box.width / 1080, box.height / 1080) }
        return PrintPlan(mobile.glasses.mapIndexed { i, g -> MenuPictures.mark(i, turned(Spot(g.x, 0.0)).x, g.name.y + g.name.height / 2, g.name.width, g.name.height, mobile.type, color = ink) },
            cups.mapIndexed { i, cup -> MenuPictures.square(cup, drinks[i].box) }, PrintJob.Mobile(drinks, cups, ground, marks, order.height))
    }

    /** Bits of straw in the paper, fewer towards the foot, where the page goes on without them. */
    private fun flecks(tall: Double): List<MobileMark> {
        val dice = PigmentDice(61); val white = Pigment.of("#FFFFFF"); val straw = Pigment.of("#A98F63")
        return List(300) {
            val x = dice.next() * 1080; val y = dice.next() * tall; val turn = dice.next() * 6.28; val long = 2 + dice.next() * 9; val pale = dice.next() < .4
            val faint = min(1.0, (tall - y) / 300) * (.1 + dice.next() * .16)
            MobileMark.Line(Spot(x, y), Spot(x + cos(turn) * long, y + sin(turn) * long), 1.7, if (pale) white else straw, if (pale) faint * 2.4 else faint)
        }
    }
}

/** Where everything hangs. */
private class Mobile(drinks: List<PrintDrink>, val floor: Double, mirrored: Boolean) {
    /** One drink and its measures, for a highball one unit high. */
    class Glass(drink: PrintDrink, mirrored: Boolean) {
        private val cup = MenuPictures.cup(drink); private val shape = CupOutline.of(drink); private val grip = shape.grip
        private val middle = if (mirrored) 1 - shape.axis else shape.axis
        val tall = MenuPigments.stature(drink.glass) / cup.body; val wide = tall * cup.aspect
        val left = middle * wide; val right = (1 - middle) * wide; val half = grip.half * wide; val rim = grip.rim * tall; val crown = grip.crown * tall
        /** Its left and right ends row by row, in shares of its width. */
        val rows = shape.sides.map { side -> if (side == null) middle..middle else if (mirrored) 1 - side.endInclusive..1 - side.start else side }
        /** The name at size 1: how wide it runs, and how wide at best on two lines. */
        val run = BoldType.ems(drink.name); val longest = BoldType.longest(drink.name)

        /** What a name takes of the room it has. */
        fun width(type: Double, room: Double) = if (run * type > room) min(room, longest * type) else run * type
        fun yoke(scale: Double) = maxOf(half * scale * .42, (rim - crown) * scale + 14, 34.0)
        /** From the thread's end to the foot. */
        fun drop(scale: Double) = yoke(scale) + (tall - rim) * scale
    }
    /** A glass where it hangs. */
    class Hung(val glass: Glass, val x: Double, val end: Double, val rim: Double, val half: Double, val box: MenuRect, val name: MenuRect) {
        fun named(name: MenuRect) = Hung(glass, x, end, rim, half, box, name)
    }
    /** Everything that hangs, at one scale. */
    class Plan(val type: Double, val glasses: List<Hung>, val marks: List<MobileMark>)
    private class Nook(val y: Double, val long: Double)

    private val glasses = drinks.map { Glass(it, mirrored) }
    /** What a column keeps for its names at most. Several very long ones have to make do with less, or nothing would hang at all. */
    private var berth = 172.0

    /** As large as it can hang. */
    fun hung(): Plan {
        var low = 120.0; var high = 1000.0; var best: Plan? = null
        for (width in listOf(172.0, 150.0, 124.0, 100.0)) { berth = width; best = plan(low); if (best != null) break }
        while (best == null) { low *= .8; best = plan(low); check(low > 1) { "nothing hangs on $floor" } }
        repeat(22) { val middle = (low + high) / 2; val plan = plan(middle); if (plan != null) { low = middle; best = plan } else high = middle }
        val found = checkNotNull(best)
        // A name that takes two lines gets just the width for them, or its last letter would stand on the second alone.
        return Plan(found.type, found.glasses.map { hung ->
            val spare = hung.name.width - (hung.glass.longest + 1) * found.type
            if (spare > 0 && hung.glass.run * found.type > hung.name.width) hung.named(hung.name.copy(x = hung.name.x + spare / 2, width = hung.name.width - spare)) else hung
        }, found.marks)
    }

    private fun plan(scale: Double): Plan? = when (glasses.size) { 1 -> one(scale); 2 -> two(scale); 3 -> three(scale); 4 -> four(scale); 5 -> five(scale); else -> six(scale) }

    // Setting out

    /** Where the threads come down, the middle of the air between two columns, and the room a name has. */
    private class Columns(val axes: List<Double>, val seams: List<Double>, val rooms: List<Double>)

    /** Columns side by side, each as wide as its widest glass, with the air shared out between them. */
    private fun columns(sets: List<List<Int>>, scale: Double, gap: Double, edge: Double = 34.0): Columns? {
        // No narrower than a name on two lines.
        val sides = sets.map { set ->
            val least = min(berth, max(100.0, set.maxOf { glasses[it].longest * 41 / 2 + 8 }))
            max(least, set.maxOf { glasses[it].left * scale }) to max(least, set.maxOf { glasses[it].right * scale })
        }
        val spare = 1080 - edge * 2 - gap * (sets.size - 1) - sides.sumOf { it.first + it.second }
        if (spare < 0) return null
        val air = spare / (sets.size - 1 + 1.2); var x = edge + air * .6; val axes = mutableListOf<Double>(); val seams = mutableListOf<Double>()
        for (side in sides) { axes += x + side.first; x += side.first + side.second; seams += x + (gap + air) / 2; x += gap + air }
        return Columns(axes, seams.dropLast(1), axes.indices.map { i -> 2 * min(if (i == 0) axes[i] - 16 else axes[i] - seams[i - 1] - 20, if (i == axes.size - 1) 1064 - axes[i] else seams[i] - axes[i] - 20) })
    }

    /** One size for all names; only a name much too long for its place goes on two lines. */
    private fun lettering(rooms: List<Double>, most: Double): Pair<Double, List<Double>> {
        val least = max(41.0, most * .86)
        val type = glasses.zip(rooms).minOf { (glass, room) -> val one = min(most, room / glass.run); if (one >= least) one else max(37.0, min(most, room * .94 / glass.longest)) }
        return type to glasses.zip(rooms) { glass, room -> (if (glass.run * type > room) LINE * 2.06 else 1.3) * type }
    }

    /** From the end of its thread to the last line of its name. */
    private fun block(i: Int, scale: Double, lines: List<Double>) = glasses[i].drop(scale) + GAP + lines[i]

    private fun hang(i: Int, x: Double, y: Double, scale: Double, room: Double, line: Double): Hung {
        val g = glasses[i]; val rim = y + g.yoke(scale); val top = rim - g.rim * scale; val foot = top + g.tall * scale
        return Hung(g, x, y, rim, g.half * scale, MenuRect(x - g.left * scale, top, g.wide * scale, g.tall * scale), MenuRect(x - room / 2, foot + GAP, room, line))
    }

    private fun drawn(type: Double, glasses: List<Hung>, draw: MobileWire.() -> Unit): Plan { val marks = mutableListOf<MobileMark>(); onto = marks; MobileWire(MobilePage.ink, marks).draw(); return Plan(type, glasses, marks) }
    private var onto = mutableListOf<MobileMark>()

    /** The thread to a glass and the yoke that holds it by the rim. */
    private fun MobileWire.hold(glass: Hung, from: Spot) {
        val end = Spot(glass.x, glass.end); val y = glass.rim + 4
        thread(from, end); thread(Spot(glass.x - glass.half, y), end); thread(end, Spot(glass.x + glass.half, y))
    }

    // One hanging for each number

    /** A wire that comes straight down and turns, once, into the stalk of a leaf. */
    private fun MobileWire.crook(from: Spot, to: Spot) = limb(from, Spot(from.x, from.y + (to.y - from.y) * .6), Spot(from.x, to.y - 2), to, 5.0)
    private fun leaf(form: MobileLeaf, stalk: Spot, long: Double, degrees: Double, color: Pigment, flipped: Boolean = false) { onto += MobileMark.Blade(form.outline(stalk, long, degrees, flipped), color) }
    /** A leaf that hangs straight down from the end of an arm. */
    private fun MobileWire.drop(form: MobileLeaf, from: Spot, thread: Double, long: Double, color: Pigment, degrees: Double = 90.0, flipped: Boolean = false) {
        val stalk = Spot(from.x, from.y + thread); thread(from, Spot(stalk.x, stalk.y + long * .1)); leaf(form, stalk, long, degrees, color, flipped)
    }
    /** The same on the largest spot there was for it, if there was one. */
    private fun MobileWire.drop(form: MobileLeaf, from: Spot, nook: Nook?, color: Pigment) { if (nook != null) drop(form, from, nook.y - from.y, nook.long, color, 94.0) }
    /** The red leaf at the top of the page, out to the right of the joint it balances. */
    private fun MobileWire.flag(joint: Spot) {
        val stalk = Spot(joint.x + 96, joint.y - 30); val long = min(210.0, 1046 - stalk.x)
        limb(joint, Spot(joint.x + 14, joint.y - 26), Spot(stalk.x - 40, stalk.y - 4), Spot(stalk.x + 14, stalk.y + 2), 5.0); leaf(MobileLeaf.fin, stalk, long, 6.0, MobilePage.red)
    }
    /** A long thread from somewhere along an arm. */
    private fun MobileWire.thread(arm: MobileArm, end: Spot) { knot(arm.at(end.x), 4.0); thread(arm.at(end.x), end) }
    /** Where the whole of it hangs from the top of the page, and its first two arms, one under the end of the other. */
    private fun MobileWire.top(main: MobileArm, weight: Double, second: MobileArm) {
        thread(Spot(main.pivot.x, -10.0), main.pivot); arm(main, weight); thread(main.right, second.pivot); arm(second, weight - 1.5); flag(main.right)
    }
    /** Half an arm: from where it is held out to one side, with an eye at its end. */
    private fun MobileWire.bough(knot: Spot, end: Spot) {
        val a = (end.x - knot.x) / 3; limb(knot, Spot(knot.x + a, knot.y), Spot(end.x - a, end.y - 2 * (end.y - knot.y) / 3), end, 6.5); ring(end, 6.0)
    }

    /** How far a spot lies from the nearest glass or name, to either side; never more than 200. */
    private fun room(at: Spot, among: List<Hung>, type: Double): Double {
        var least = 200.0
        for (hung in among) {
            val box = hung.box
            if (at.y > box.y && at.y < box.bottom) {
                val rows = hung.glass.rows; val row = rows[min(rows.size - 1, ((at.y - box.y) / box.height * rows.size).toInt())]
                least = min(least, max(box.x + row.start * box.width - at.x, at.x - box.x - row.endInclusive * box.width))
            }
            if (at.y > hung.name.y - 6 && at.y < hung.name.bottom) least = min(least, abs(at.x - hung.x) - hung.glass.width(type, hung.name.width) / 2)
        }
        return least
    }

    /**
     * The largest leaf that can hang on a thread at `x` between `top` and `foot`, clear of every glass and name: low in its place, though
     * not on the floor of it, or as high as it goes.
     */
    private fun nook(x: Double, top: Double, foot: Double, among: List<Hung>, type: Double, most: Double, high: Boolean = false): Nook? {
        val rows = generateSequence(top) { it + 10 }.takeWhile { it < foot }.map { it to room(Spot(x, it), among, type) - 28 }.toList()
        var long = most
        while (long >= 76) {
            val need = (long / 10).toInt() + 1; val fits = (0 until rows.size - need).filter { i -> (i..i + need).all { rows[it].second > long * .5 } }
            (if (high) fits.firstOrNull() else fits.dropLast(fits.size / 4).lastOrNull())?.let { return Nook(rows[it].first, long) }
            long -= 6
        }
        return null
    }

    /** A wire from where it is held over and down to a leaf, in the widest bow that stays clear of glasses and names. */
    private fun MobileWire.bow(knot: Spot, stalk: Spot, among: List<Hung>, type: Double) {
        val way = if (stalk.x > knot.x) 1.0 else -1.0; val tall = stalk.y - knot.y; val foot = Spot(stalk.x, stalk.y + 12)
        val bows = listOf(70.0, 50.0, 34.0, 22.0, 12.0, 4.0).flatMap { out -> listOf(.45, .7, .9).map { hang ->
            listOf(knot, Spot(knot.x + way * out, knot.y), Spot(stalk.x - way * abs(stalk.x - knot.x) * hang, stalk.y - tall * .4), foot)
        } } + listOf(.35, .6, .8).map { down -> listOf(knot, Spot(knot.x, knot.y + tall * down), Spot(knot.x + way * 6, stalk.y - tall * (1 - down) * .4), foot) }
        fun least(q: List<Spot>) = MobileWire.curve(q[0], q[1], q[2], q[3]).drop(4).minOf { room(it, among, type) }
        val best = bows.firstOrNull { least(it) > 16 } ?: bows.maxBy(::least)
        limb(best[0], best[1], best[2], best[3], 6.5)
    }

    /** A portrait: the glass on one side, and on the other a cascade of leaves that weighs as much. */
    private fun one(scale: Double): Plan? {
        val g = glasses[0]; val x = max(380 - max(0.0, g.right * scale - 260) * .4, 40 + g.left * scale); val room = min(2 * x - 40, 720.0)
        // A short name is set large; one that would grow smaller than the names of a full page goes on two lines.
        val two = 700 / g.run < 41; val type = if (two) min(60.0, room * .94 / g.longest) else min(78.0, 700 / g.run); val line = type * if (two) LINE * 2.06 else 1.3
        val spare = floor - 280 - block(0, scale, listOf(line))
        if (x + g.right * scale >= 672 || scale >= 900 || spare < 0) return null
        val glass = hang(0, x, 280 + spare * .45, scale, room, line)
        val main = MobileArm(Spot(x, 236.0), Spot(540.0, 104.0), Spot(784.0, 178.0), .05); val second = MobileArm(Spot(728.0, 350.0), Spot(784.0, 214.0), Spot(960.0, 330.0), -.15)
        val third = MobileArm(Spot(840.0, 610.0), Spot(960.0, 480.0), Spot(1018.0, 540.0), .05)
        return drawn(type, listOf(glass)) {
            top(main, 8.5, second); thread(second.right, third.pivot); arm(third, 6.0); hold(glass, main.left)
            drop(MobileLeaf.petal, second.left, 60.0, 132.0, MobilePage.yellow); drop(MobileLeaf.pebble, third.left, 150.0, 256.0, MobilePage.ink, 96.0)
            drop(MobileLeaf.petal, third.right, 60.0, 88.0, MobilePage.red, flipped = true)
        }
    }

    /** A duet: the first high, the second low, a leaf over the one and a leaf under the other. */
    private fun two(scale: Double): Plan? {
        val c = columns(listOf(listOf(0), listOf(1)), scale, 70.0) ?: return null
        if (scale >= 860) return null
        val (type, lines) = lettering(c.rooms, 60.0); val (a, b) = c.axes; val seam = c.seams[0]
        val spare = listOf(214.0, 430.0).mapIndexed { i, top -> floor - top - block(i, scale, lines) }
        if (spare[0] < 150 || spare[1] < 0) return null
        val left = hang(0, a, 214 + spare[0] * .06, scale, c.rooms[0], lines[0]); val right = hang(1, b, 430 + spare[1] * .85, scale, c.rooms[1], lines[1])
        val main = MobileArm(Spot(a, 180.0), Spot(seam - 80, 84.0), Spot(b - 70, 140.0)); val second = MobileArm(Spot(max(b - 164, seam + 74), 268.0), Spot(b - 70, 176.0), Spot(b, 246.0))
        val out = main.at(seam - 10); val room = floor - left.name.bottom; val long = min(170.0, room * .62); val stalk = Spot(a + long * .5, left.name.bottom + room * .5)
        val over = nook(second.left.x, second.left.y + 50, right.box.y + 160, listOf(left, right), type, min(170.0, (second.left.x - out.x - 16) / .6), high = true)
        return drawn(type, listOf(left, right)) {
            top(main, 8.0, second); hold(left, main.left); hold(right, second.right); drop(MobileLeaf.pebble, second.left, over, MobilePage.ink)
            knot(out, 4.0); crook(out, stalk); leaf(MobileLeaf.petal, Spot(stalk.x + 10, stalk.y), long, 174.0, MobilePage.yellow)
        }
    }

    /** High, low and between: the black leaf fills the air under the first. */
    private fun three(scale: Double): Plan? {
        val c = columns(listOf(listOf(0), listOf(1), listOf(2)), scale, 44.0) ?: return null
        if (scale >= 700) return null
        val (type, lines) = lettering(c.rooms, 54.0); val (l, m, r) = c.axes; val tops = listOf(186.0, 270.0, 260.0)
        val spare = tops.mapIndexed { i, top -> floor - top - block(i, scale, lines) }
        if (spare.any { it < 0 }) return null
        val all = listOf(.05, .96, .42).mapIndexed { i, at -> hang(i, c.axes[i], tops[i] + spare[i] * at, scale, c.rooms[i], lines[i]) }
        val joint = m + (r - m) * .55; val main = MobileArm(Spot(l, 156.0), Spot(c.seams[0] + 40, 78.0), Spot(joint, 134.0)); val second = MobileArm(Spot(m, 244.0), Spot(joint, 166.0), Spot(r, 230.0))
        val out = main.at(c.seams[0]); val under = all[0].name.bottom; val room = floor - under; val long = min(190.0, room * .56); val stalk = Spot(max(l + long * .42, 60 + long), under + room * .5)
        val small = second.at(m + (joint - m) * .52)
        return drawn(type, all) {
            top(main, 7.5, second); hold(all[0], main.left); hold(all[1], second.left); hold(all[2], second.right)
            drop(MobileLeaf.petal, small, 90.0, 112.0, MobilePage.yellow); knot(out, 4.0); crook(out, stalk); leaf(MobileLeaf.pebble, Spot(stalk.x + 10, stalk.y), long, 172.0, MobilePage.ink)
        }
    }

    /** Two and two, the lower pair on an arm of its own that hangs through the middle, with the black leaf between them. */
    private fun four(scale: Double): Plan? {
        val c = columns(listOf(listOf(0, 2), listOf(1, 3)), scale, 90.0) ?: return null
        val rooms = c.rooms + c.rooms; val (type, lines) = lettering(rooms, 52.0); val (l, r) = c.axes
        val high = max(158 + block(0, scale, lines), 226 + block(1, scale, lines)); val low = high + 88; val spare = listOf(2, 3).map { floor - low - block(it, scale, lines) }
        if (spare.any { it < 0 }) return null
        val all = listOf(158.0, high - block(1, scale, lines), low + spare[0] * .5, low + spare[1]).mapIndexed { i, y -> hang(i, c.axes[i % 2], y, scale, rooms[i], lines[i]) }
        val seam = (all[0].box.right + all[1].box.x) / 2; val joint = r - 70
        val main = MobileArm(Spot(l, 130.0), Spot(seam - 10, 70.0), Spot(joint, 110.0)); val second = MobileArm(Spot(seam + 60, 220.0), Spot(joint, 142.0), Spot(r, 190.0))
        val third = MobileArm(Spot(l, high + 64), Spot(seam - 40, high + 4), Spot(r, high + 64)); val stem = third.at(seam + 6)
        return drawn(type, all) {
            top(main, 7.5, second); thread(main, third.pivot); arm(third, 7.0); drop(MobileLeaf.petal, second.left, 70.0, 120.0, MobilePage.yellow)
            drop(MobileLeaf.pebble, stem, nook(stem.x, stem.y + 70, floor, all, type, 200.0), MobilePage.ink)
            listOf(main.left, second.right, third.left, third.right).forEachIndexed { i, from -> hold(all[i], from) }
        }
    }

    /** Two at each side and one between them, over the two leaves that balance the lower glasses. */
    private fun five(scale: Double): Plan? {
        val c = columns(listOf(listOf(0, 3), listOf(2), listOf(1, 4)), scale, 40.0) ?: return null
        val (l, m, r) = c.axes; val rooms = listOf(0, 2, 1, 0, 2).map { c.rooms[it] }; val (type, lines) = lettering(rooms, 48.0); val step = 88.0
        val left = floor - 160 - step - block(0, scale, lines) - block(3, scale, lines); val right = floor - 228 - step - block(1, scale, lines) - block(4, scale, lines)
        val middle = floor - 240 - block(2, scale, lines)
        if (left < 0 || right < 0 || middle < 190) return null
        fun place(i: Int, x: Double, y: Double) = hang(i, x, y, scale, rooms[i], lines[i])
        val a = place(0, l, 160 + left * .2); val b = place(1, r, 228 + right * .2); val d = place(2, m, 240 + middle * .24)
        val all = listOf(a, b, d, place(3, l, a.name.bottom + step + left * .4), place(4, r, b.name.bottom + step + right * .6))
        val joint = m + (r - m) * .5; val main = MobileArm(Spot(l, 130.0), Spot(c.seams[0] + 50, 70.0), Spot(joint, 112.0)); val second = MobileArm(Spot(m, 210.0), Spot(joint, 144.0), Spot(r, 198.0))
        val hook = Spot(c.seams[0], a.name.bottom + 12); val other = Spot(c.seams[1], b.name.bottom + 12); val ends = listOf(Spot(l, hook.y + 50), Spot(r, other.y + 50))
        val room = floor - d.name.bottom; val dark = Spot(m - 46, d.name.bottom + room * .4); val gold = Spot(m + 104, d.name.bottom + room * .12)
        return drawn(type, all) {
            top(main, 7.5, second); thread(main, hook); thread(second, other); bough(hook, ends[0]); bough(other, ends[1])
            bow(hook, dark, all, type); knot(hook, 6.5); leaf(MobileLeaf.pebble, dark, min(180.0, room * .52), 80.0, MobilePage.ink)
            bow(other, gold, all, type); knot(other, 6.5); leaf(MobileLeaf.petal, gold, min(116.0, room * .32), 88.0, MobilePage.yellow)
            (listOf(main.left, second.right, second.left) + ends).forEachIndexed { i, from -> hold(all[i], from) }
        }
    }

    /** Three and three. Two of the lower ones share an arm, whichever two can hang most alike; small leaves go where there is air. */
    private fun six(scale: Double): Plan? {
        val c = columns(listOf(listOf(0, 3), listOf(1, 4), listOf(2, 5)), scale, 36.0) ?: return null
        val (type, lines) = lettering(c.rooms + c.rooms, 46.0); val tops = listOf(160.0, 228.0, 222.0); val (l, m, r) = c.axes
        val ends = List(3) { tops[it] + block(it, scale, lines) }; val first = abs(ends[0] - ends[1]) < abs(ends[1] - ends[2])
        val pair = if (first) listOf(0, 1) else listOf(1, 2); val alone = if (first) 2 else 0; val high = max(ends[pair[0]], ends[pair[1]])
        val starts = List(3) { if (it == alone) ends[alone] + 88 else high + 92 }; val spare = List(3) { floor - starts[it] - block(it + 3, scale, lines) }
        if (spare.any { it < 0 }) return null
        fun place(i: Int, y: Double) = hang(i, c.axes[i % 3], y, scale, c.rooms[i % 3], lines[i])
        val up = List(3) { place(it, if (it == alone) tops[it] + spare[it] * .3 else high - block(it, scale, lines)) }
        val all = up + List(3) { place(it + 3, starts[it] + spare[it] * if (it == 1) .2 else .7) }
        val joint = (m + r) / 2; val main = MobileArm(Spot(l, 130.0), Spot(c.seams[0] + 44, 70.0), Spot(joint, 112.0)); val second = MobileArm(Spot(m, 198.0), Spot(joint, 144.0), Spot(r, 192.0))
        val hook = Spot(c.seams[if (first) 1 else 0], up[alone].name.bottom + 12); val end = Spot(c.axes[alone], hook.y + 50)
        val third = MobileArm(Spot(c.axes[pair[0]], high + 64), Spot(c.seams[if (first) 0 else 1], high + 8), Spot(c.axes[pair[1]], high + 64)); val stem = third.pivot
        return drawn(type, all) {
            top(main, 7.5, second); thread(if (first) second else main, hook); thread(if (first) main else second, stem); bough(hook, end); knot(hook, 6.5); arm(third, 6.5)
            drop(MobileLeaf.pebble, stem, nook(stem.x, stem.y + 60, floor, all, type, 170.0), MobilePage.ink)
            drop(MobileLeaf.petal, hook, nook(hook.x, hook.y + 60, floor, all, type, 130.0, high = true), MobilePage.yellow)
            (listOf(main.left, second.left, second.right) + if (first) listOf(third.left, third.right, end) else listOf(end, third.left, third.right)).forEachIndexed { i, from -> hold(all[i], from) }
        }
    }

    private companion object { const val GAP = 10.0; /** From one line of a name to the next, in its type size. */ const val LINE = 1.2 }
}
