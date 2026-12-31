package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * 点彩 (iOS `DotsSheet`). An afternoon on the lawn by the water. No colour is mixed: dots lie side by side and the eye does the rest. The
 * first glasses stand in the sun with the water behind them, the last ones in the shade of the tree, and round every glass the ground goes
 * the other way: darker and cooler by a pale drink, lighter by a dark one. In 1/1080 of the page's width.
 */
object DotsPage {
    val ground = Pigment.of("#2A1C63")
    val ink = Pigment.of("#2C1259")
    val cream = Pigment.of("#FFF6CF")
    /** The title keeps to this much of a page 440 wide, and the leaves to what is left of it. */
    internal const val TITLE = 304.0; internal const val LEAVES = 858.0; internal const val FRAME = 30.0

    /** A name on the ground: its box, how far the letters reach, and whether they are pale. */
    class Name(val box: MenuRect, val long: Double, val pale: Boolean)

    internal fun plan(order: PrintOrder): PrintPlan {
        val drinks = order.drinks; val line = when (drinks.size) { 1 -> 62.0; 2 -> 54.0; else -> 46.0 }
        fun stand(lines: Double) = stand(drinks, order.head * 1080 + 22, order.height * 1080 - FRAME - 18, lines * line + 32, order.mirrored)
        // Names a little too long for one line are all set a little smaller; much longer ones get a second line.
        var lines = 1.45; var places = stand(lines); var type = line * places.minOf { (it.cell - 14) / (drinks[it.drink].ems * line * if (drinks[it.drink].latin) 1.13 else 1.04) }
        if (type < line * .8) { lines = 2.5; type = line; places = stand(lines) }
        type = min(type, line); val last = places.last().row; val high = lines * line
        val marks = places.map { MenuPictures.mark(it.drink, it.x, it.foot + 6 + high / 2, it.cell - 14, high, type, color = if (it.row == last) cream else ink) }
        val names = places.map { val wide = it.cell - 14; Name(MenuRect(it.x - wide / 2, it.foot + 6, wide, high), min(wide, drinks[it.drink].ems * type), it.row == last) }

        // The first glasses rise over the water, the last ones into the shade; a single row does both.
        val front = places.filter { it.row == places.first().row }; val back = places.filter { it.row == last }; val tallest = front.maxOf { it.height }
        val hills = max(110.0, order.head * 1080 - 4); val shore = max(hills + 190, front.minOf { it.foot } - tallest * .40)
        val dusk = max(shore + 60, if (places.first().row == last) places.last().foot - tallest * .06 else back.minOf { it.foot - it.height } - 70)
        return PrintPlan(marks, places.map { it.plate(drinks[it.drink]) }, PrintJob.Dots(drinks, places.map { it.body }, ground, names, hills, shore, dusk, order.head * 1080 > 40, order.mirrored, order.height))
    }

    /** Rows on one scale like `Rows`, but a wide glass gets a wider share of its row than a narrow one, so all of them grow. */
    private fun stand(drinks: List<PrintDrink>, top: Double, bottom: Double, caption: Double, mirrored: Boolean): List<MenuPictures.Place> {
        val left = 42.0; val wide = 996.0; val gap = 26.0; val step = listOf(listOf(0.0), listOf(-6.0, 12.0), listOf(0.0, 14.0, -6.0))
        val cups = drinks.map(MenuPictures::cup); val tall = drinks.mapIndexed { i, drink -> MenuPigments.stature(drink.glass) / cups[i].body }; val broad = tall.mapIndexed { i, it -> it * cups[i].aspect }
        var start = 0
        val rows = MenuPictures.shape(drinks.size).map { count -> (start until start + count).also { start += count } }
        val highest = rows.map { row -> row.maxOf { tall[it] } }; val all = highest.sum()
        var scale = min(1120.0, (bottom - top - caption * rows.size) / all)
        for (row in rows) scale = min(scale, (wide - gap * row.count()) / row.sumOf { broad[it] })
        val air = (bottom - top - all * scale) / rows.size - caption; val before = if (rows.size > 1) .5 else .66
        var y = top; val places = mutableListOf<MenuPictures.Place>()
        rows.forEachIndexed { r, row ->
            val foot = y + air * before + highest[r] * scale; val shares = row.map { broad[it] * scale + 60 }; val total = shares.sum(); var x = left
            row.forEachIndexed { c, i ->
                val cell = wide * shares[c] / total; val middle = x + cell / 2
                places += MenuPictures.Place(i, r, c, row.count(), if (mirrored) 1080 - middle else middle, foot + step[min(row.count(), 3) - 1][c], broad[i] * scale, tall[i] * scale, cell)
                x += cell
            }
            y = foot + caption + air * (1 - before)
        }
        return places
    }
}

/** Everything there is to paint on that lawn, what colour each spot of it is, and the brush that only ever touches the canvas with its tip. */
class DotsLawn(private val job: PrintJob.Dots, private val width: Int, private val hurry: Boolean = false, private val keep: () -> Unit = {}) {
    private val tall = job.height * 1080
    private val bodies = job.cups.map { MenuRect(it.x * 1080, it.y * 1080, it.width * 1080, it.height * 1080) }
    private val deep = job.dusk + (tall - job.dusk) * .32
    /** The view, the glasses, the glasses from very far off, and their shadows on the grass. */
    private val view = PaintFilm.of(270, 1440.0); private val glass = PaintFilm.of(540, tall); private val haze = PaintFilm.of(42, tall); private val shade = PaintFilm.of(108, tall)
    private val dice = PigmentDice(5)
    /** A draft is made of fewer dots, each a little larger. */
    private val coarse = if (hurry) 1.7 else 1.0
    private var dots = FloatArray(400_000); private var count = 0

    /** `scene` is the view, `cup` lends one drink's picture at a time. */
    fun paint(scene: PaintPicture, cup: (Int) -> PaintedCup): IntArray {
        view.lay(view.size(scene, MenuRect(0.0, 0.0, 1080.0, 1440.0)))
        for (i in bodies.indices) {
            keep()
            val (picture, at) = cup(i).let { it.picture to MenuRect(it.at.x * 1080, it.at.y * 1080, it.at.width * 1080, it.at.height * 1080) }
            glass.lay(glass.size(picture, at)); haze.lay(haze.size(picture, at)); fall(picture, at, bodies[i])
        }
        val outline = Outline(glass)
        // Large dots to cover, small ones to sing; and all of them smaller on the far side of the water.
        val far = MenuRect(0.0, 0.0, 1080.0, job.shore + 20); val close = MenuRect(0.0, job.shore + 20, 1080.0, tall - job.shore - 20)
        fun cover(area: MenuRect, gap: Double, r: Double, shake: Double) = scatter(area, gap, shake) { x, y -> if (!outline.holds(x, y)) { val spot = ground(x, y); touch(x, y, r * (.8 + dice.next() * .35), part(spot.tone, spot.play)) } }
        cover(far, 11.0, 8.2, .2); cover(close, 13.0, 9.8, .2); cover(far, 8.0, 4.1, .3); cover(close, 9.6, 4.9, .3)
        border(); drinks(outline)
        return press()
    }

    /** The shadow of a glass on the grass: three times, a little apart, or a stem would leave none; and fainter the further it falls. */
    private fun fall(picture: PaintPicture, at: MenuRect, body: MenuRect) {
        val whole = PaintFilm.of(shade.width, tall).also { it.lay(it.size(picture, at)) }; val lean = if (job.mirrored) .95 else -.95; val squash = .30; val middle = body.x + body.width / 2; val k = shade.scale.toDouble()
        val out = FloatArray(4)
        for (low in listOf(-7.0, 0.0, 7.0)) for (y in 0 until shade.height) {
            val down = ((y + .5) / k - (body.bottom - 10 + low)) / squash; if (down > 20 || down < -body.height - 20) continue
            for (x in 0 until shade.width) {
                out.fill(0f)
                // Three rows of the glass lie in one of its shadow.
                for (part in -1..1) {
                    val v = down + part * 10 / squash / 3; val u = (x + .5) / k - lean * v; val far = -v / body.height
                    val left = if (far <= 0) 1.0 else if (far < .4) 1 - far * .25 else if (far < .96) .9 * (1 - (far - .4) / .56) else 0.0
                    if (left > 0) whole.sample(u, body.bottom + v) { i, c -> out[i] += (c * left / 3).toFloat() }
                }
                if (out[0] > 0) shade.add(y * shade.width + x, out[0], out[1], out[2], out[3])
            }
        }
    }

    // What colour each spot is

    private class Spotted(val tone: Lab, val play: Double, val sky: Boolean = false)
    private fun grain(x: Double, y: Double) = PigmentGrain.grain(x.toFloat(), y.toFloat()).toDouble()
    private fun smooth(a: Double, b: Double, v: Double): Double { val t = ((v - a) / (b - a)).coerceIn(0.0, 1.0); return t * t * (3 - 2 * t) }
    private operator fun Lab.times(k: Double) = Lab(x * k, y * k, z * k)

    /**
     * The view, its bands moved to where this page needs them. In the picture the hills begin at 150, the boats end at 300, the bank runs
     * from 405 up to 350 and the shade begins at 1000.
     */
    private fun seen(across: Double, y: Double): Spotted {
        var x = if (job.mirrored) 1080 - across else across; val rise = 55 * x / 1080; val bank = job.shore - rise; val boats = job.hills + 150; var sky = false
        // Beside a title there is nothing but sky; the leaves begin where it ends, bough by bough.
        val leaves = if (job.titled && y < job.hills + 40) DotsPage.LEAVES - 34 + 120 * grain(4.0, y / 64) + 40 * (grain(x / 24, y / 24) - .5) else 0.0
        val down = if (y < job.hills && job.titled && x >= leaves) {
            // However high the sky, leaves keep their size: the boughs go up and down it.
            val up = (job.hills - y) % 280; 150 - if (up < 140) up else 280 - up
        } else if (y < job.hills) y / job.hills * 150
        else if (y < boats) 150 + y - job.hills
        else if (y < bank) {
            // Ripples, and the reflections of the boats breaking up in them.
            val far = (y - boats) / (bank - boats); val ripple = grain(x / 46, y / 6)
            if (x < 980 && far * 1.7 > grain(x * .7, y * .7)) x = 270 + 320 * grain(x / 70, y / 8)
            300 + (101 - rise) * (far + ripple) / 2
        } else if (y < job.dusk) 405 - rise + (595 + rise) * (y - bank) / (job.dusk - bank)
        else if (y < deep) 1000 + 200 * (y - job.dusk) / (deep - job.dusk) else 1200 + 240 * (y - deep) / (tall - deep)
        if (x < leaves) { x *= 230 / DotsPage.LEAVES; sky = y < job.hills }
        val tone = soft(view, x, down).tone
        // From this near the peach dots turn the water pink; let it be water.
        val water = if (sky) 0.0 else smooth(.02, -.03, tone.z) * smooth(.62, .75, tone.x)
        return Spotted(Lab(tone.x - .07 * water, tone.y * 1.3 - .02 * water, tone.z * (1.3 + .9 * water)), 1.0, sky)
    }

    private class Held(val tone: Lab, val cover: Double)
    /** Between the pixels of a very small film lies a smooth field. */
    private fun soft(film: PaintFilm, x: Double, y: Double): Held {
        val c = DoubleArray(4); film.sample(x, y) { i, v -> c[i] += v }; val a = max(1.0, c[0])
        return Held(if (c[0] <= 0) clear else Pigment(min(1.0, c[1] / a), min(1.0, c[2] / a), min(1.0, c[3] / a)).lab, c[0] / 255)
    }

    /** The colour of the ground, and how far its dots may stray from it. `bare` is the ground as it is seen through a glass. */
    private fun ground(x: Double, y: Double, bare: Boolean = false): Spotted {
        val seen = seen(x, y); var tone = seen.tone; var play = if (seen.sky) .55 else 1.0
        // Where a name will stand the dots calm down: full sun on the lawn, deep shade below it, and no shadow across either.
        var calm = 0.0; var night = false
        for (name in job.names) {
            val my = name.box.y + name.box.height / 2; val away = abs(y - my) - name.box.height * .26; if (away >= 60) continue
            val u = max(0.0, abs(x - name.box.x - name.box.width / 2) - name.long / 2) / 150; val v = max(0.0, away) / 44; if (u > 1.3) continue
            val k = smooth(1.0, .1, hypot(u, v) + (grain(x / 40 + 9, y / 22) - .5) * .5)
            if (k > calm) { calm = k; night = name.pale }
        }
        val shadow = soft(shade, x, y)
        if (shadow.cover > .05) {
            // Light that has been through a drink keeps some of its colour.
            tone += (Lab(.40, .055 + shadow.tone.y * .5, -.14 + max(0.0, shadow.tone.z) * .5) - tone) * (smooth(.05, .5, shadow.cover) * .88 * (1 - calm))
        }
        if (!bare) {
            val near = soft(haze, x, y)
            if (near.cover > .02) {
                val k = smooth(.02, .36, near.cover) * if (night) 1.0 else 1 - calm; val pale = smooth(.55, .8, near.tone.x)
                val dark = Lab(min(tone.x, .54), tone.y * 1.1 - .025, tone.z * .35 - .085); val light = Lab(max(tone.x, .80), tone.y * .6, tone.z * .6 + .03)
                tone += (light + (dark - light) * pale - tone) * (k * .68); play *= 1 - .35 * k
            }
        }
        tone += ((if (night) Lab(.33, .035, -.135) else Lab(.89, -.05, .175)) - tone) * (calm * if (night) .86 else .78); play *= 1 - .5 * calm
        return Spotted(tone, play)
    }

    // The brush

    private fun touch(x: Double, y: Double, r: Double, tone: Lab) {
        if (count * 6 == dots.size) dots = dots.copyOf(dots.size * 2)
        val c = tone.pigment(); val i = count++ * 6
        dots[i] = x.toFloat(); dots[i + 1] = y.toFloat(); dots[i + 2] = (r * coarse).toFloat(); dots[i + 3] = (c.r * 255).toFloat(); dots[i + 4] = (c.g * 255).toFloat(); dots[i + 5] = (c.b * 255).toFloat()
    }

    /** Spots `gap` apart all over `area`, packed like a honeycomb and shaken a little, so they cover evenly and never line up. */
    private inline fun scatter(area: MenuRect, gap: Double, shake: Double = .3, place: (Double, Double) -> Unit) {
        val apart = gap * coarse; val down = apart * .866; var y = area.y + down / 2; var odd = false
        while (y < area.bottom + down / 2) {
            keep()
            var x = area.x + if (odd) apart else apart / 2
            while (x < area.right + apart / 2) { place(x + (dice.next() - .5) * 2 * shake * apart, y + (dice.next() - .5) * 2 * shake * apart); x += apart }
            y += down; odd = !odd
        }
    }

    /**
     * One of the unmixed colours that together, seen from a step back, make `tone`: itself, the warm light on it, the cool air in its
     * shadow, a tint, or a spark of its opposite. `play` is how far they stray, 0 to 1.
     */
    private fun part(tone: Lab, play: Double): Lab {
        val z = dice.next(); val drift = (dice.next() - .5) * .05 * play
        val shift = if (z < .40) Lab(0.0, tone.y * .18, tone.z * .18) else if (z < .60) Lab(.05, .028, .062) else if (z < .80) Lab(-.075, .006, -.085)
            else if (z < .93) Lab(.10, -tone.y * .35, -tone.z * .35) else Lab(-.02, -tone.y * 1.2, -tone.z * 1.2)
        return tone + shift * play + Lab(drift, 0.0, 0.0)
    }

    /** A band of dark dots, and among them the opposite of whatever they lie beside. */
    private fun border() {
        val night = DotsPage.ground.lab; val inner = DotsPage.FRAME * 1.6
        scatter(MenuRect(0.0, 0.0, 1080.0, tall), 10.5) { x, y ->
            val edge = min(min(x, y), min(1080 - x, tall - y))
            if (edge < DotsPage.FRAME) {
                val beside = seen(x.coerceIn(inner, 1080 - inner), y.coerceIn(inner, tall - inner)).tone; val z = dice.next()
                touch(x, y, 7.2 * (.8 + dice.next() * .35), if (edge < 7 || z < .45) night + Lab(z * .1, 0.0, 0.0) else if (z < .84) Lab(.42, .03, -.20) else Lab(.60, -beside.y * 1.3, -beside.z * 1.3))
            }
        }
    }

    /** The glasses in the finest dots of the page (larger where they stand larger), and a string of beads round each: dark in the sun, pale in the shade. */
    private fun drinks(outline: Outline) {
        val all = MenuRect(0.0, 0.0, 1080.0, tall); val size = if (job.names.size < 3) 1.28 else 1.0
        fun fill(gap: Double, r: Double, play: Double) = scatter(all, gap) { x, y ->
            if (outline.holds(x, y)) {
                val c = glass.color(x, y); val a = max(1.0, c.a); val cover = c.a / 255; var tone = Pigment(min(1.0, c.r / a), min(1.0, c.g / a), min(1.0, c.b / a)).lab
                // Pale drinks speak up; clear glass and strong ones have enough.
                val strength = hypot(tone.y, tone.z); val voice = 1.35 + .55 * smooth(.025, .06, strength) * smooth(.16, .08, strength)
                tone = Lab(tone.x, tone.y * if (tone.y < 0) voice * 1.35 else voice, tone.z * voice)
                if (cover < .95) { val behind = ground(x, y, bare = true).tone; val pane = behind + (Lab(.92, 0.0, .02) - behind) * .45; tone = pane + (tone - pane) * cover }
                touch(x, y, r * (.8 + dice.next() * .35), part(tone, play))
            }
        }
        fill(6.6 * size, 4.9 * size, .3); fill(5.2 * size, 2.6 * size, .5)
        for (bead in outline.beads(5.8 * size * coarse)) {
            val around = (ground(bead.x, bead.y).tone.x + ground(bead.x - 46, bead.y).tone.x + ground(bead.x + 46, bead.y).tone.x + ground(bead.x, bead.y - 46).tone.x + ground(bead.x, bead.y + 46).tone.x) / 5
            touch(bead.x, bead.y, 2.8 * size, if (bead.y > deep || bead.y > job.dusk && around < .6) Lab(.93, 0.0, .03) else Lab(.32, .04, -.13))
        }
    }

    /** Sets every dot down on the page, in the order they were made. Paint stands a little proud: each is lit from the top left. */
    private fun press(): IntArray {
        val height = (width * tall / 1080).roundToInt(); val scale = width / 1080f; val out = IntArray(width * height); val band = 32
        PigmentGrain.rows((height + band - 1) / band, hurry) { part ->
            keep()
            val first = part * band; val last = min(height, first + band) - 1; val line = FloatArray((last - first + 1) * width * 3)
            for (i in line.indices step 3) { line[i] = 176f; line[i + 1] = 164f; line[i + 2] = 170f }
            for (n in 0 until count) {
                val at = n * 6; val y = dots[at + 1] * scale; val r = dots[at + 2] * scale; val reach = r + .5f; if (y + reach < first || y - reach > last + 1) continue
                val x = dots[at] * scale; val lit = 3 / max(1f, r)
                for (j in max(first, (y - reach).toInt())..min(last, (y + reach).toInt() + 1)) {
                    val dy = j + .5f - y
                    for (i in max(0, (x - reach).toInt())..min(width - 1, (x + reach).toInt() + 1)) {
                        val dx = i + .5f - x; val far = dx * dx + dy * dy; if (far >= reach * reach) continue
                        val cover = min(1f, reach - sqrt(far)); val light = -(dx + dy) * lit; val k = ((j - first) * width + i) * 3
                        for (c in 0..2) line[k + c] = (line[k + c] * (1 - cover) + (dots[at + 3 + c] + light) * cover).coerceIn(0f, 255f)
                    }
                }
            }
            for (i in 0 until line.size / 3) out[first * width + i] = PaintFilm.pack(255f, line[i * 3], line[i * 3 + 1], line[i * 3 + 2])
        }
        return out
    }

    /** The glasses filled in: whatever can't be reached from the edge of the page is inside one, however clear it is. */
    private class Outline(private val film: PaintFilm) {
        private val open = BooleanArray(film.width * film.height)
        init {
            var edge = IntArray(4096); var count = 1; open[0] = true
            while (count > 0) {
                val i = edge[--count]; val x = i % film.width
                for (j in intArrayOf(if (x > 0) i - 1 else -1, if (x < film.width - 1) i + 1 else -1, i - film.width, i + film.width)) {
                    if (j !in open.indices || open[j] || film.ink[j] ushr 24 > 45) continue
                    open[j] = true; if (count == edge.size) edge = edge.copyOf(count * 2); edge[count++] = j
                }
            }
        }
        fun holds(x: Double, y: Double) = !open[film.index(x, y)]

        /** Spots along the outline, no two nearer than `gap`, like beads on a string. */
        fun beads(gap: Double): List<Spot> {
            val near = gap * film.scale; val cell = near / sqrt(2.0); val w = film.width; val across = (w / cell).toInt() + 5; val taken = arrayOfNulls<Spot>(across * ((film.height / cell).toInt() + 5)); val beads = mutableListOf<Spot>()
            for (y in 1 until film.height - 1) for (x in 1 until w - 1) {
                val i = y * w + x; if (open[i] || !(open[i - 1] || open[i + 1] || open[i - w] || open[i + w])) continue
                val at = ((y / cell).toInt() + 2) * across + (x / cell).toInt() + 2
                if ((-2..2).any { v -> (-2..2).any { u -> taken[at + v * across + u]?.let { hypot(it.x - x, it.y - y) < near } == true } }) continue
                taken[at] = Spot(x.toDouble(), y.toDouble()); beads += Spot((x + .5) / film.scale, (y + .5) / film.scale)
            }
            return beads
        }
    }

    private companion object { val clear = Lab(0.0, 0.0, 0.0) }
}
