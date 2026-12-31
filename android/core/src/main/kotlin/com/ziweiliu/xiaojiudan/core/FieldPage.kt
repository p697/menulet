package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.ColourField.Glazes
import kotlin.math.*

/**
 * 色域 (iOS `FieldSheet`). Soft fields of the colours of the drinks, floating one above the other in the dark. Each drink stands quietly in
 * its own light with its name beside it, Chinese from top to bottom, and the title is small at the foot. In 1/1080 of the page's width.
 */
object FieldPage {
    val ground = Pigment.of("#2A0E1E")
    internal val pale = Pigment.of("#FFF1DC")
    internal val dark = Pigment.of("#26060F")
    /** The light the glasses are painted in. */
    internal val light = Pigment.of("#FFF3DC")

    /** Letters one under the other, closer than lines of text would stand. A long name goes on in a second column, to the left. */
    object Column {
        const val PITCH = 1.1
        const val BREADTH = 1.14
        fun rows(count: Int) = if (count > 5) (count + 1) / 2 else count
    }

    internal fun plan(order: PrintOrder): PrintPlan {
        val drinks = order.drinks; val tall = order.height * 1080; val calm = min(tall - order.tail * 1080 + 20, tall - 60)
        val wall = Wall(drinks, order.head * 1080 + 18, min(calm - 34, tall - 96), order.mirrored)
        val voices = voices(drinks, wall.fields.map { if (it.floor) emptyList() else it.drinks })
        fun MenuRect.turned() = if (order.mirrored) MenuRect(1080 - right, y, width, height) else this
        val fields = wall.fields.map { field ->
            val glazes = if (field.floor) listOf(floor(voices[0])) else if (field.drinks.size == 2) between(voices[field.drinks[0]], voices[field.drinks[1]]) else listOf(glazes(voices[field.drinks[0]]))
            ColourField.Field(field.area.turned(), if (order.mirrored) glazes.reversed() else glazes, if (field.floor) emptyList() else field.drinks.map { wall.glasses[it].turned() })
        }
        val haze = voices.map { glazes(it).rim.oklab }.reduce { a, b -> a + b } / voices.size.toDouble()
        val glasses = wall.glasses.map { it.turned().shares() }; val names = wall.names.map { it.turned() }
        // The ink a name is most likely to need. The paint itself has the last word.
        val inks = wall.fields.flatMap { field -> field.drinks.map { it to (if (field.floor) floor(voices[it]).main else voices[it].color) } }.toMap()
        return PrintPlan(names.mapIndexed { i, name ->
            MenuPictures.mark(i, name.x + name.width / 2, name.y + name.height / 2, name.width, name.height, wall.types[i], color = if (inks.getValue(i).relativeLuminance > .17) dark else pale)
        }, glasses.mapIndexed { i, glass -> MenuPictures.square(glass, drinks[i].box) },
            PrintJob.Field(drinks, glasses, ground, Lab(haze.x * .84, haze.y * .5, haze.z * .5).pigment(), calm, fields, names, order.height))
    }

    private fun MenuRect.shares() = MenuRect(x / 1080, y / 1080, width / 1080, height / 1080)

    // Colour

    private val taste = DrinkVoice.Taste(.47..(.74), .04, .13..(.19), 1.15, .37 to .075)

    /**
     * Light needs dark: the clearer the drink, the deeper the field its glass shines out of. Greenish ones stand in bottle green, creams and
     * yellows in ochre. Red is at its strongest when it is deep; an orange as dark as that would be brown, which is for coffee.
     */
    fun tone(own: DrinkVoice): DrinkVoice {
        if (own.pale) {
            val clear = max(0.0, 1 - own.strength / .06)
            return if (own.hue >= 105) DrinkVoice(.51 - .12 * clear, .105 - .015 * clear, if (own.hue > 140) own.hue else own.hue + 8 + 6 * clear)
                else DrinkVoice(.565 - .07 * clear, .125, if (own.hue > 70) own.hue - 14 else own.hue)
        }
        val voice = own.painted(taste)
        return when {
            own.dark -> voice
            voice.hue >= 40 && voice.hue < 108 -> voice.with(light = max(voice.light, .66))
            voice.hue >= 108 && voice.hue < 335 -> voice.with(light = min(voice.light, .55), strength = min(voice.strength, .13))
            else -> voice.with(light = min(voice.light, .52))
        }
    }
    /** Two fields as deep as each other would run together, so the lower one goes deeper. */
    private fun voices(drinks: List<PrintDrink>, fields: List<List<Int>>): List<DrinkVoice> {
        val voices = drinks.map { tone(it.voice) }.toMutableList()
        for ((above, below) in fields.zipWithNext()) if (above.isNotEmpty() && below.isNotEmpty() && abs(voices[above[0]].light - voices[below[0]].light) < .06)
            for (i in below) voices[i] = voices[i].with(light = voices[i].light - .07)
        return voices
    }
    /** How far the paint under a colour leans away from it: yellow out of orange, blue out of violet. */
    private fun lean(hue: Double): Double {
        val k = max(1, knots.indexOfFirst { hue < it.first }.let { if (it < 0) knots.size - 1 else it }); val (from, a) = knots[k - 1]; val (to, b) = knots[k]
        return a + (b - a) * (hue - from) / (to - from)
    }
    private val knots = listOf(0.0 to -9.0, 45.0 to -13.0, 75.0 to -30.0, 100.0 to -36.0, 118.0 to -4.0, 140.0 to 0.0, 180.0 to 8.0, 315.0 to 8.0, 360.0 to -9.0)
    /**
     * Warm colours come out of crimson, which stays a colour where it thins out over the dark, and shine towards yellow; cool ones come out
     * of violet and shine towards green.
     */
    private fun glazes(voice: DrinkVoice): Glazes {
        val hue = voice.hue; val cool = hue >= 135 && hue < 320
        return Glazes(rim = (if (cool) DrinkVoice(.46, .13, hue + 42) else DrinkVoice(.44, .165, if (hue > 320) hue - 20 else min(22.0, max(4.0, hue - 28)))).color,
            deep = DrinkVoice(voice.light - .10, voice.strength * 1.06, hue + lean(hue)).color, main = voice.color,
            light = DrinkVoice(min(.93, voice.light + .085), voice.strength * .92, hue + if (cool) -10 else if (hue >= 70 && hue < 100) -8 else 9).color)
    }
    /** The low field under a single drink is the same colour late at night. */
    private fun floor(voice: DrinkVoice): Glazes {
        // Yellow and lime have no night of their own: under them it is ember, and leaves.
        val night = if (voice.hue >= 58 && voice.hue < 108) DrinkVoice(.43, .13, 32.0) else if (voice.hue >= 108 && voice.hue < 150) DrinkVoice(.33, .07, 152.0)
            else DrinkVoice(max(.32, voice.light - .17), voice.strength * .85, voice.hue - 14)
        return glazes(night).copy(rim = glazes(voice).rim)
    }
    /** From one drink to the next around the wheel of colours, so that what lies between them is a colour too and not mud. */
    private fun between(a: DrinkVoice, b: DrinkVoice): List<Glazes> {
        val turn = (b.hue - a.hue + 540) % 360 - 180; val first = glazes(a).rim; val last = glazes(b).rim
        return (0..8).map { step ->
            val t = step / 8.0; val quiet = 1 - .55 * max(0.0, abs(turn) - 70) / 110 * sin(PI * t)
            glazes(DrinkVoice(a.light + (b.light - a.light) * t, (a.strength + (b.strength - a.strength) * t) * quiet, a.hue + turn * t)).copy(rim = first.mix(last, t))
        }
    }

    // Where everything hangs

    /** The fields, and in each of them one or two drinks with their names. */
    private class Wall(drinks: List<PrintDrink>, top: Double, bottom: Double, private val mirrored: Boolean) {
        class Field(val area: MenuRect, val drinks: List<Int>, val floor: Boolean = false)
        val fields = mutableListOf<Field>()
        private val none = MenuRect(.0, .0, .0, .0)
        val glasses = MutableList(drinks.size) { none }; val names = MutableList(drinks.size) { none }; val types = DoubleArray(drinks.size)

        init {
            val statures = drinks.map { drink -> val cup = MenuPictures.cup(drink); val tall = MenuPigments.stature(drink.glass) / cup.body; tall * cup.aspect to tall }
            if (drinks.size == 1) portrait(drinks[0], statures[0], top, bottom) else hang(drinks, statures, top, bottom)
        }

        /** It stands on the lower field as on a table, and its name lies there. */
        private fun portrait(drink: PrintDrink, size: Pair<Double, Double>, top: Double, bottom: Double) {
            val low = 300.0; val line = bottom - low; val scale = min((line - top - 60) / size.second, 760 / size.first)
            fields += Field(MenuRect(LEFT, top, WIDTH, line - top - 15), listOf(0)); fields += Field(MenuRect(LEFT, line + 15, WIDTH, low - 15), listOf(0), true)
            glasses[0] = MenuRect(540 - size.first * scale / 2, line + 44 - size.second * scale, size.first * scale, size.second * scale)
            val long = drink.ems * 122 > 880
            types[0] = if (long) 84.0 else 122.0
            names[0] = MenuRect(90.0, line + low / 2 + 24 - if (long) 95 else 80, 900.0, if (long) 190.0 else 160.0)
        }

        private fun hang(drinks: List<PrintDrink>, statures: List<Pair<Double, Double>>, top: Double, bottom: Double) {
            val n = drinks.size; val right = LEFT + WIDTH; val upright = drinks.all { it.upright }; val gap = if (n > 3) 24.0 else 30.0; val air = if (n == 2) 34.0 else 5.0
            var start = 0
            val rows = (shapes[n] ?: listOf(2, 2, 2)).map { count -> (start until min(n, start + count)).toList().also { start += count } }.filter { it.isNotEmpty() }
            val highest = rows.map { row -> row.maxOf { statures[it].second } }; val room = bottom - top - gap * (rows.size - 1)
            var scale = (room - air * 2 * rows.size) / highest.sum()
            for (row in rows) for (i in row) scale = min(scale, (if (row.size == 2) 340 else 520) / statures[i].first)
            val spare = (room - highest.sum() * scale) / rows.size
            var y = top
            rows.forEachIndexed { r, row ->
                val high = highest[r] * scale + spare; val solo = row.size == 1; val cell = WIDTH / row.size
                fields += Field(MenuRect(LEFT, y, WIDTH, high), row)
                row.forEachIndexed { c, i ->
                    val wide = statures[i].first * scale; val tall = statures[i].second * scale; val after = !solo || if (n == 4) r == 0 else r % 2 == 0
                    // Glasses in one field stand on one line, a small one a little higher.
                    val foot = y + high / 2 + highest[r] * scale / 2 - (highest[r] * scale - tall) * .4
                    var glass = MenuRect(.0, foot - tall, wide, tall); var name: MenuRect; val most = if (solo) (if (n == 2) 100.0 else 84.0) else 60.0
                    if (upright) {
                        val count = drinks[i].name.codePointCount(0, drinks[i].name.length); val lines = Column.rows(count); val across = if (count > lines) Column.BREADTH * 2 else 1.12; val space = 26.0
                        val type = minOf(most, (high - 44) / lines / Column.PITCH, if (solo) most else (cell - 24 - space - wide) / across)
                        types[i] = type
                        name = MenuRect(wide + space, y + high / 2 - lines * type * Column.PITCH / 2, type * across, lines * type * Column.PITCH)
                    } else {
                        // Beside a stem there is more room than beside a bowl, so the name looks for its height.
                        val space = if (solo) 48.0 else 17.0; val free = if (solo) WIDTH * .67 - 48 + wide / 2 else cell - 26; val long = drinks[i].ems * most * 1.06; val outline = CupOutline.of(drinks[i])
                        val tries = listOf(.5, .58, .66, .72).map { at ->
                            val middle = glass.y + tall * at; val seen = outline.reach(glass, middle - most * .9, middle + most * .9) ?: .0..wide
                            // The page is turned round afterwards, but the picture of the glass is not: its garnish stays on the same side.
                            val ends = if (mirrored) wide - seen.endInclusive..wide - seen.start else seen
                            middle to if (after) ends.endInclusive else wide - ends.start
                        }
                        val (at, edge) = tries.drop(1).fold(tries[0]) { best, next -> if (next.second < best.second - 12) next else best }; val left = free - edge - space
                        val broad = minOf(long, left, if (long > left) (half(drinks[i].name) ?: 99.0) * most * 1.1 else long)
                        types[i] = most
                        name = MenuRect(if (after) edge + space else wide - edge - space - broad, at - most * 1.25, broad, most * 2.5)
                        name = name.copy(y = min(max(name.y, y + 6), y + high - name.height - 6))
                    }
                    if (solo) {
                        // Alone in its field, the glass stands a third of the way in and the name has the rest to itself.
                        glass = glass.copy(x = LEFT + WIDTH * (if (after) .33 else .67) - wide / 2)
                        if (upright) name = name.copy(x = LEFT + WIDTH * (if (after) .68 else .32) - name.width / 2)
                        else {
                            name = name.copy(x = name.x + glass.x)
                            val over = if (after) right - 48 - name.right else name.x - LEFT - 48
                            name = name.copy(x = name.x + (if (after) .5 else -.5) * max(0.0, min(over, 170.0)))
                        }
                    } else {
                        // Two of them, each with its name, sit in the middle of their shares.
                        val x = LEFT + cell * (c + .5) - (min(glass.x, name.x) + max(glass.right, name.right)) / 2 + if (c == 0) 4 else -4
                        glass = glass.copy(x = glass.x + x); name = name.copy(x = name.x + x)
                    }
                    glasses[i] = glass; names[i] = name
                }
                y += high + gap
            }
        }

        private companion object {
            const val LEFT = 44.0
            const val WIDTH = 992.0
            val shapes = mapOf(2 to listOf(1, 1), 3 to listOf(1, 1, 1), 4 to listOf(1, 2, 1), 5 to listOf(2, 1, 2))
            /** How wide a name is, in its own size, broken in two where the lines come out most alike; null for a single word. */
            fun half(name: String): Double? = name.indices.filter { name[it] == ' ' }.minOfOrNull { max(PrintDrink.ems(name.take(it)), PrintDrink.ems(name.drop(it + 1))) }
        }
    }
}
