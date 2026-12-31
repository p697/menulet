package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.PaintFilm.Stops
import com.ziweiliu.xiaojiudan.core.PigmentGrain.grain
import com.ziweiliu.xiaojiudan.core.PigmentGrain.smooth
import kotlin.math.*

/**
 * 睡莲 (iOS `LilySheet`). A pond with the evening in it: the glasses stand on the water, each over its own broken reflection, and the water
 * goes from the last pink light at the top to night at the foot, where the title floats among the lilies. In 1/1080 of the page's width.
 */
object LilyPage {
    val ground = Pigment.of("#2B2A56")
    val pale = Pigment.of("#FFF6E6")

    internal fun plan(order: PrintOrder): PrintPlan {
        val drinks = order.drinks; val n = drinks.size; val foot = (order.height - order.tail) * 1080; val type = if (n < 3) 56.0 else 47.0
        val sides = when (n) { 5 -> listOf(100.0 to 980.0, 16.0 to 1064.0); 3 -> listOf(16.0 to 1064.0); else -> listOf(24.0 to 1056.0) }
        fun rows(caption: Double) = MenuPictures.Rows(order.head * 1080 + 26, foot - 16, caption, sides, if (n < 3) .8 else .92, if (n == 1) 1040.0 else 900.0) { _, column, count ->
            when (count) { 3 -> if (column == 1) 6.0 else -6.0; 2 -> if (column == 1) 6.0 else -6.0; else -> 0.0 }
        }
        // A name a little too long for its place is set smaller; a much longer one gets a second line.
        val name = (if (rows(0.0).wraps(drinks, type * if (drinks.all { it.latin }) .68 else .83, 20.0)) 2.6 else 1.36) * type
        // One or two glasses have room to show the whole of their reflection.
        val places = rows(name + 22 + if (n < 3) 90 else 0).stand(drinks, order.mirrored)
        val words = places.map { place -> val wide = min(drinks[place.drink].ems * type * 1.06, place.cell - 30); MenuRect(place.x - wide / 2, place.foot + 12, wide, name) }
        return PrintPlan(places.map { MenuPictures.mark(it.drink, it.x, it.foot + 12 + name / 2, it.cell - 20, name, type, color = pale) }, places.map { it.plate(drinks[it.drink]) },
            PrintJob.Lily(drinks, places.map { it.body }, ground, foot, words, order.mirrored, order.height))
    }
}

/** The water and what lies on it, from the first wash to the last touch. */
class LilyPond(private val job: PrintJob.Lily, private val width: Int, private val hurry: Boolean = false, private val keep: () -> Unit = {}) {
    private val tall = job.height * 1080
    private val bodies = job.cups.map { MenuRect(it.x * 1080, it.y * 1080, it.width * 1080, it.height * 1080) }
    private val nightfall = min(job.foot - 40, tall - 170)
    /** Lilies of the scene and where they go again, on either side of the title. */
    private val corners: List<Pair<MenuRect, MenuRect>> = if (tall - job.foot <= 150) emptyList() else {
        // Words that fill the width push them half out of the page.
        val out = if (tall - job.foot > 330) 130 else 46
        listOf(MenuRect(0.0, 1185.0, 300.0, 255.0) to -74.0 - out, MenuRect(262.0, 1268.0, 330.0, 172.0) to 850.0 + out).map { (from, x) -> from to MenuRect(x, tall - from.height * .82 - 14, from.width * .82, from.height * .82) }
    }
    private val blooms = listOf(Spot(42.0, 553.0), Spot(53.0, 682.0), Spot(1018.0, 915.0), Spot(1040.0, 1018.0)).filter { it.y < nightfall } +
        corners.zip(listOf(Spot(135.0, 143.0), Spot(128.0, 120.0))) { (_, at), spot -> Spot(at.x + spot.x * .82, at.y + spot.y * .82) }
    /** Where a spot of the page lies in the scene, which is turned around when the page reads from the right. */
    private fun inScene(x: Double) = if (job.mirrored) 1080 - x else x
    private val dice = PigmentDice(3)

    /** `scene` is the pond, `cup` lends one drink's picture at a time. */
    fun paint(scene: PaintPicture, cup: (Int) -> PaintedCup): IntArray {
        val small = if (hurry) 270 else 540; val plain = PaintFilm.of(small, tall); lay(scene, plain, false)
        val water = PaintFilm.of(small, tall); lay(scene, water, true); keep()
        val mirror = PaintFilm.of(small, tall); val film = PaintFilm.of(width, tall); val glass = ByteArray(film.ink.size)
        for (i in bodies.indices) {
            keep()
            val (picture, at) = cup(i).let { it.picture to MenuRect(it.at.x * 1080, it.at.y * 1080, it.at.width * 1080, it.at.height * 1080) }
            reflect(picture, at, bodies[i], mirror)
            val piece = film.size(picture, at) ?: continue
            film.silhouette(piece, Pigment.of("#FFF6FA"), .34f); film.lay(piece)
            // White glass takes the colour of the evening, most of all close to the water.
            film.stain(Pigment.of("#7C78C0"), Stops(.0 to .0, .45 to .05, 1.0 to .27), bodies[i], 4.0)
            for (y in 0 until piece.height) for (x in 0 until piece.width) { val k = (piece.top + y) * width + piece.left + x; val old = glass[k].toInt() and 255; glass[k] = (old + piece.ink[(y * piece.width + x) * 4] * (1 - old / 255f)).toInt().coerceAtMost(255).toByte() }
        }
        val oil = OilPaint(water, width, film.height, hurry, keep)
        lap(oil, plain, water, mirror); keep()
        deepen(oil, water, mirror)
        // From here on everything is taken from the glasses as they stand on the water.
        val whole = PaintFilm.of(width, tall).also { all ->
            val k = water.scale / all.scale
            for (y in 0 until all.height) for (x in 0 until width) {
                val u = max(0f, (x + .5f) * k - .5f); val v = max(0f, (y + .5f) * k - .5f); val left = min(u.toInt(), water.width - 1); val right = min(left + 1, water.width - 1); val top = min(v.toInt(), water.height - 1); val low = min(top + 1, water.height - 1); val p = u - left; val q = v - top
                val a = water.ink[top * water.width + left]; val b = water.ink[top * water.width + right]; val c = water.ink[low * water.width + left]; val d = water.ink[low * water.width + right]; val over = film.ink[y * width + x]; val rest = 1 - (over ushr 24) / 255f
                fun one(s: Int): Float { val e = (a shr s and 255) * (1 - p) + (b shr s and 255) * p; val f = (c shr s and 255) * (1 - p) + (d shr s and 255) * p; return (e * (1 - q) + f * q) * rest + (over shr s and 255) }
                all.ink[y * width + x] = PaintFilm.pack(255f, one(16), one(8), one(0))
            }
        }
        fun covered(x: Double, y: Double) = (glass[whole.index(x, y)].toInt() and 255) / 255.0
        ripple(oil, ::covered)
        oil.lay(film); keep()
        glass(oil, whole, ::covered)
        return oil.finish()
    }

    // The draft

    /** The pond as it is by day; or with the evening on it, which is what gets painted. */
    private fun lay(scene: PaintPicture, page: PaintFilm, evening: Boolean) {
        page.lay(page.size(scene, MenuRect(0.0, 0.0, 1080.0, 1440.0)))
        // The calmest water of the scene goes on for as long as the title needs it.
        val calm = scene.part(300, 1172, 780, 120); val rise = Stops(.0 to .0, .25 to 1.0, 1.0 to 1.0)
        var y = nightfall - 20; var turned = false
        while (y < tall) {
            val from = y.toFloat(); page.lay(page.size(calm, MenuRect(0.0, y, 1080.0, 170.0), turned = turned)) { _, v -> rise.at((v - from) / 170) }
            y += 125; turned = !turned
        }
        val night = LilyPage.ground
        if (evening) {
            page.shade(Pigment.of("#4B50A6"), Stops(.0 to .0, 1.0 to .22), 420.0, nightfall)
            page.shade(night, Stops(.0 to .0, .35 to .62, .75 to .86, 1.0 to 1.0), nightfall - 30, tall - 14)
        }
        val fade = Stops(.0 to 1.0, .8 to 1.0, 1.0 to .0)
        for ((from, at) in corners) page.lay(page.size(scene.part(from.x.toInt(), from.y.toInt(), from.width.toInt(), from.height.toInt()), at)) { u, v ->
            fade.at(hypot((u - at.x - at.width / 2) / (at.width / 2), (v - at.y - at.height / 2) / (at.height / 2)).toFloat())
        }
        if (job.mirrored) page.turn()
        if (!evening) return
        if (corners.isNotEmpty()) page.shade(night, Stops(.0 to .0, 1.0 to .24), nightfall, tall)
        // Under every row the water lies deeper, from bank to bank.
        for (name in job.names) page.round(Pigment.of("#454A9C"), Stops(.0 to .42, .55 to .28, 1.0 to .0), MenuRect(name.x + name.width / 2 - 460, name.y - 50, 920.0, name.height + 100))
        // Every glass darkens the water it stands in, so its edges come forward.
        for (body in bodies) page.round(Pigment.of("#3B3F86"), Stops(.0 to .3, .6 to .24, 1.0 to .0), MenuRect(body.x - body.width * .2, body.y - body.height * .1, body.width * 1.4, body.height * 1.2))
    }

    /** The glass upside down, a little shorter, fading as it goes. */
    private fun reflect(picture: PaintPicture, at: MenuRect, body: MenuRect, page: PaintFilm) {
        val foot = body.bottom; val squash = if (bodies.size < 3) .72 else .6; val long = (body.height * squash).toFloat(); val fade = Stops(.0 to .95, .55 to .86, 1.0 to .12)
        page.lay(page.size(picture, MenuRect(at.x, foot + (foot - at.bottom) * squash, at.width, at.height * squash), flipped = true)) { _, v -> fade.at(max(0f, (v - foot.toFloat()) / long)) }
    }

    // The brush

    private fun Double.ease(a: Double, b: Double) = smooth(a.toFloat(), b.toFloat(), toFloat()).toDouble()

    /** Places for strokes, evenly spread and in no order. */
    private fun spots(area: MenuRect, across: Double, down: Double): List<Spot> {
        val spots = ArrayList<Spot>(); var row = 0
        while (true) {
            val y = area.y + down / 2 + row++ * down; if (y >= area.bottom) break
            val shift = dice.next() * across; var column = 0
            while (true) {
                val x = area.x - shift + column++ * across; if (x >= area.right + across) break
                spots += Spot(x + (dice.next() - .5) * across, y + (dice.next() - .5) * down * 1.6)
            }
        }
        for (i in spots.size - 1 downTo 1) { val k = (dice.next() * (i + 1)).toInt(); val a = spots[i]; spots[i] = spots[k]; spots[k] = a }
        return spots
    }

    private fun leaf(c: Tint) = c.g > c.b * 1.04 && c.g > c.r * .89 && c.g < 185

    /**
     * What the water shows at a spot: a piece of the glass standing over it, or null. It is one or the other and never a mixture, so the
     * reflections break by themselves; the further from the glass, the more its picture sways.
     */
    private fun piece(mirror: PaintFilm, x: Double, y: Double): Tint? {
        val seen = mirror.color(x + (grain((x / 400 + 9).toFloat(), (y / 11).toFloat()) - .5) * 46, y)
        if (seen.a <= 40 || dice.next() >= seen.a / 255 * .92) return null
        val color = (seen * (255 / seen.a)).loud(1.2)
        // The dark line around a glass is lost in the water, or it would lie there like a twig.
        return color.to(line, color.light.ease(.3, .08) * .7).to(dark, y.ease(job.foot - 60, job.foot + 40) * .62)
    }

    /** Level strokes over the whole pond, then the leaves and flowers in short ones that follow their drawing. */
    private fun lap(oil: OilPaint, plain: PaintFilm, water: PaintFilm, mirror: PaintFilm) {
        val flow = plain.flow(1); val all = MenuRect(0.0, 0.0, 1080.0, tall - 22)
        for ((pass, across, down) in listOf(Triple(0, 20.0, 8.0), Triple(1, 26.0, 15.0), Triple(2, 5.4, 4.8))) for ((x, y) in spots(all, across, down)) {
            var color = water.color(x, y); val sx = inScene(x); val bloom = blooms.any { hypot((sx - it.x) / 64, (y - it.y) / 50) < 1 }
            // Where a glass is mirrored the water is clear of leaves.
            if ((bloom || leaf(plain.color(x, y)) && mirror.cover(x, y) < 90) != (pass == 2)) continue
            val near = .75 + .5 * y / tall; val dim = 1 - y.ease(nightfall, tall - 60) * .8; val level = (grain((x / 170).toFloat(), (y / 90).toFloat()) - .5) * .24
            var other = color; val reach: Double; val breadth: Double; val angle: Double
            if (pass == 2) {
                // Flowers hold the last of the light.
                if (bloom) color *= 1.14
                other = color
                reach = if (bloom) 5 + dice.next() * 4 else 6 + dice.next() * 6; breadth = if (bloom) 1.8 + dice.next() else 2.3 + dice.next() * 1.4
                angle = if (bloom || flow.strength(x, y) > .015) flow.angle(x, y) else level
            } else {
                val fine = pass == 1
                // Night water comes right up to the lilies at the foot.
                if (corners.any { (_, at) -> sx >= at.x - 8 && sx < at.right + 8 && y >= at.y - 8 && y < at.bottom + 8 }) color = water.color(260 + dice.next() * 560, y)
                other = water.color(x + (dice.next() - .5) * 70, y + (dice.next() - .5) * 16)
                piece(mirror, x, y)?.let { color = color.to(it, .88); other = other.to(it, .62) }
                reach = (if (fine) 9 + dice.next() * 13 else 20 + dice.next() * 26) * near; breadth = (if (fine) 1.9 + dice.next() * 1.6 else 5.2 + dice.next() * 4) * near; angle = level
            }
            val one = color.loud(1.3).jitter(20 * dim, 14 * dim, dice); val two = other.loud(1.3).jitter(24 * dim, 14 * dim, dice); val bend = (dice.next() - .5) * breadth * 1.2
            oil.lay(OilPaint.Stroke(x, y, reach, breadth, angle, one, two, bend, .92, dim, dice.next()))
        }
    }

    /** Every glass stands over deeper water, coloured by what is in it, and there its name is written. */
    private fun deepen(oil: OilPaint, water: PaintFilm, mirror: PaintFilm) {
        val deep = listOf("#474A94", "#50509E", "#434F92").map(Tint::of)
        job.names.forEachIndexed { i, name ->
            // However pale the drink, it stays darker than the words.
            val full = Tint.of(MenuPictures.voice(job.drinks[i])); val own = full * min(.55, .38 / max(.01, full.light)); val half = max(name.width * .5, bodies[i].width * .36); val mx = name.x + name.width / 2; val my = name.y + name.height / 2
            for ((x, y) in spots(MenuRect(mx - half - 210, name.y - 30, half * 2 + 420, name.height + 60), 17.0, 6.0)) {
                val u = max(0.0, abs(x - mx) - half * .8) / 230; val v = max(0.0, abs(y - my) - name.height * .3) / (name.height * .2 + if (y < my) 22 else 18)
                val near = (1 - hypot(u, v)).ease(0.0, .9); if (near <= .05) continue
                val under = piece(mirror, x, y) ?: water.color(x, y); val dark = near * (.74 + dice.next() * .2); val pick = (dice.next() * 3).toInt()
                val fleck = if (dice.next() < .46) .5 + dice.next() * .4 else .12; val color = under.to(deep[pick].to(own, fleck), dark)
                val reach = 16 + dice.next() * 26; val breadth = 3.6 + dice.next() * 3; val angle = (dice.next() - .5) * .08
                val one = color.jitter(10.0, 8.0, dice); val two = under.to(deep[(pick + 1) % 3], dark).jitter(16.0, 12.0, dice)
                oil.lay(OilPaint.Stroke(x, y, reach, breadth, angle, one, two, body = min(.92, near * 1.2), relief = .8, first = dice.next()))
            }
        }
    }

    /** The water around every foot catches the light, in broken rings. */
    private fun ripple(oil: OilPaint, covered: (Double, Double) -> Double) {
        val tints = listOf("#FFE3DC", "#EFB6D2", "#B9B4EC").map(Tint::of)
        for (body in bodies) {
            val on = (0..(body.width / 3).toInt()).map { body.x + it * 3 }.filter { covered(it, body.bottom - 7) > .4 }
            val left = on.firstOrNull() ?: body.x; val right = on.lastOrNull() ?: body.right; val half = max(30.0, (right - left) / 2); val x0 = (left + right) / 2; val y0 = body.bottom - half * .1
            for (ring in 0 until 3) {
                val a = half * (1.08 + .3 * ring) + 10; val b = a * .16; var step = 0.0
                while (step < 2 * PI) {
                    // Widest and brightest at the two sides, where the water turns; gone in the middle of the outer rings.
                    val turn = step + dice.next() * .1; val side = abs(cos(turn)); val pick = (dice.next() * 3).toInt(); step += 17 / a
                    if (dice.next() >= if (ring == 0) .9 else side * side * (1.1 - .3 * ring)) continue
                    val reach = 11 + (1 - side) * 16 + dice.next() * 10; val breadth = 1.3 + dice.next() * 1.3; val angle = atan(tan(atan2(b * cos(turn), -a * sin(turn)))) * .08
                    val one = tints[pick].jitter(16.0, 10.0, dice); val two = tints[(pick + 1) % 3].jitter(30.0, 16.0, dice)
                    oil.lay(OilPaint.Stroke(x0 + a * cos(turn), y0 + b * sin(turn), reach, breadth, angle, one, two, body = (.5 + .35 * side) * (1 - .25 * ring), first = dice.next()))
                }
            }
        }
    }

    /** The glasses once more, in the same paint: broad strokes along their shape, then a fine brush for the edges and the light. */
    private fun glass(oil: OilPaint, whole: PaintFilm, covered: (Double, Double) -> Double) {
        val flow = whole.flow(2)
        for (body in bodies) {
            val size = (body.height / 420).coerceIn(.8, 1.5)
            for (fine in listOf(false, true)) {
                val gap = (if (fine) 4.2 else 7.0) * size
                for ((x, y) in spots(body, gap, gap)) {
                    if (covered(x, y) <= .35 || fine && flow.strength(x, y) < .035) continue
                    val angle = flow.angle(x, y); val color = whole.color(x, y); val other = whole.color(x + (dice.next() - .5) * 8, y + (dice.next() - .5) * 8); val long = (if (fine) 7 else 12) * size * (.6 + dice.next() * .7)
                    val breadth = (if (fine) 1.7 else 3.6) * size * (.7 + dice.next() * .6); val one = color.loud(1.16).jitter(14.0, 10.0, dice); val two = other.loud(1.16).jitter(18.0, 12.0, dice)
                    // Follow the curve of the glass to the end of the stroke.
                    val turn = atan(tan(flow.angle(x + cos(angle) * long * .7, y + sin(angle) * long * .7) - angle))
                    oil.lay(OilPaint.Stroke(x, y, long, breadth, angle, one, two, turn.coerceIn(-.35, .35) * long * .6, if (fine) .9 else .85, .95, dice.next()))
                }
            }
        }
    }

    private companion object {
        val dark = Tint.of(LilyPage.ground)
        val line = Tint.of("#4C3E78")
    }
}
