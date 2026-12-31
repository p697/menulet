package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** The same draws on every device and platform (iOS `PigmentDice`). */
class PigmentDice(seed: Int) {
    private var a: UInt = seed.toUInt() * 2_654_435_761u
    fun next(): Double {
        a += 0x6D2B79F5u
        var t = (a xor (a shr 15)) * (1u or a)
        t = (t + ((t xor (t shr 7)) * (61u or t))) xor t
        return (t xor (t shr 14)).toDouble() / 4_294_967_296.0
    }
}

private fun linear(v: Double) = if (v <= .04045) v / 12.92 else ((v + .055) / 1.055).pow(2.4)
private fun display(v: Double) = if (v <= .0031308) v * 12.92 else 1.055 * v.pow(1 / 2.4) - .055
val Pigment.relativeLuminance: Double get() = .2126 * linear(r) + .7152 * linear(g) + .0722 * linear(b)

/** OKLab: lightness, green to red, blue to yellow. */
data class Lab(val x: Double, val y: Double, val z: Double) {
    operator fun plus(o: Lab) = Lab(x + o.x, y + o.y, z + o.z)
    operator fun minus(o: Lab) = Lab(x - o.x, y - o.y, z - o.z)
    operator fun div(k: Double) = Lab(x / k, y / k, z / k)
    val chroma get() = hypot(y, z)
    val hue get() = atan2(z, y) * 57.3

    fun pigment(): Pigment {
        val l = (x + .3963 * y + .2158 * z).pow(3); val m = (x - .1056 * y - .0639 * z).pow(3); val s = (x - .0895 * y - 1.2915 * z).pow(3)
        fun out(v: Double) = display(v.coerceIn(.0005, 1.0))
        return Pigment(out(4.0767 * l - 3.3077 * m + .231 * s), out(-1.2685 * l + 2.6098 * m - .3413 * s), out(-.0042 * l - .7034 * m + 1.7076 * s))
    }
}

val Pigment.lab: Lab get() {
    val r = linear(r); val g = linear(g); val b = linear(b)
    val l = cbrt(.4122 * r + .5363 * g + .0815 * b); val m = cbrt(.2119 * r + .6807 * g + .1074 * b); val s = cbrt(.0883 * r + .2817 * g + .63 * b)
    return Lab(.2105 * l + .7936 * m - .0041 * s, 1.978 * l - 2.4286 * m + .4506 * s, .0259 * l + .7828 * m - .8087 * s)
}

/**
 * OKLab with its own weight for blue, .0515. `lab` has .0815 there on purpose, which moves the hue of a pale drink by up to sixty
 * degrees and turns pale greens to gold after a few steps. `Lab.pigment` goes back from this one.
 */
val Pigment.oklab: Lab get() {
    val r = linear(r); val g = linear(g); val b = linear(b)
    val l = cbrt(.4122 * r + .5363 * g + .0515 * b); val m = cbrt(.2119 * r + .6807 * g + .1074 * b); val s = cbrt(.0883 * r + .2817 * g + .63 * b)
    return Lab(.2105 * l + .7936 * m - .0041 * s, 1.978 * l - 2.4286 * m + .4506 * s, .0259 * l + .7828 * m - .8087 * s)
}

/** Where a print holds its glass, in shares of its side. The drink runs from its surface to the floor of the glass. */
data class PlateBox(
    val cx: Double = .5, val top: Double = .12, val foot: Double = .90, val left: Double = .30, val right: Double = .70,
    val surface: Double = .34, val floor: Double = .84,
) {
    companion object {
        fun of(cut: PaintCut?): PlateBox {
            if (cut == null) return PlateBox()
            val first = cut.profile.firstOrNull()?.firstOrNull(); val last = cut.profile.lastOrNull()?.firstOrNull()
            val box = PlateBox(cut.cx / 100, cut.top / 100, cut.foot / 100, cut.left / 100, cut.right / 100)
            return if (first != null && last != null && last > first) box.copy(surface = first / 100, floor = last / 100) else box
        }
    }
}

/** What the printing needs to know about one drink. `cut` belongs to its original print; an edited drink has none. */
data class PrintDrink(
    val id: String, val plate: String?, val cut: PaintCut?, val colors: List<Pigment>, val name: String,
    val upright: Boolean, val glass: Glassware, val ice: Ice,
    val garnish: List<Garnish> = emptyList(), val look: DrinkLook? = null,
) {
    val box = PlateBox.of(cut)
    val seed = MenuPigments.seed(id)
    val latin = name.none { it.code >= 0x2E80 }
    /** How wide the name runs, in its own type size. */
    val ems = ems(name)

    companion object {
        fun ems(text: String): Double = text.codePoints().toArray().sumOf { c ->
            when { c >= 0x2E80 -> 1.03; c == 32 -> .25; Character.isUpperCase(c) -> .66; else -> .50 }
        }
        fun of(entry: MenuEntry, cut: PaintCut?): PrintDrink {
            val colors = entry.recipe.look.colors.ifEmpty { listOf("#E8D5A8") }.map(Pigment::of)
            return PrintDrink(entry.recipe.id, entry.recipe.id.takeIf { cut != null }, cut, colors, entry.name,
                entry.upright && !entry.needsKey, entry.recipe.glass, entry.recipe.ice, entry.recipe.garnish, entry.recipe.look)
        }
    }
}

internal val MenuEntry.upright get() = name.isNotEmpty() && name.codePoints().allMatch(Character::isIdeographic)
/** Too long to stand on the painting alone: it is also printed in full below. */
internal val MenuEntry.needsKey get() = name.codePointCount(0, name.length) > if (upright) 8 else 19

/** Two lines on a plate hold more than a line on a wash. */
internal val MenuEntry.overrunsPlate get() = name.codePointCount(0, name.length) > if (upright) 14 else 34

/** Everything is measured in page widths. */
data class PrintMark(
    val drink: Int, val x: Double, val y: Double, val width: Double, val height: Double, val type: Double,
    val angle: Double = 0.0, val color: Pigment = MenuPigments.ink,
)

/** A glass on the table of a group portrait. */
data class PrintSeat(val x: Double, val foot: Double, val side: Double, val stem: Boolean, val back: Boolean)

/** Paint that can say what a name lies on: the dark, middle and light of the paper under an area, as relative luminance. */
interface PrintProof { fun light(area: MenuRect, paper: Pigment): Triple<Double, Double, Double> }

/** What the press has to lay. The numbers are the shader's own, in the order of iOS `Pigment.metal`. */
sealed interface PrintJob {
    /** Names are read off the paint itself, so the evening is only finished on the press. */
    class Dusk internal constructor(
        val flow: Float, private val page: List<Double>, private val shape: List<Double>, private val colour: List<Double>,
        private val marks: List<PrintMark>, private val red: List<Boolean>, private val dark: List<Boolean>, private val under: Pigment,
    ) : PrintJob {
        fun values(gain: DoubleArray, tone: DoubleArray): FloatArray =
            (page + tone.toList() + shape + gain.toList() + colour).map(Double::toFloat).toFloatArray()

        private val deep get() = MenuPigments.ink.relativeLuminance
        private val light get() = MenuPigments.milk.relativeLuminance
        private val areas = marks.map { MenuRect(it.x - it.width / 2, it.y - it.type * .46, it.width, it.type * .92) }
        private fun contrast(a: Double, b: Double) = (max(a, b) + .05) / (min(a, b) + .05)

        /** Measure what lies under each name, then give that band a little more or less water. */
        fun <T : PrintProof> settle(proof: (FloatArray) -> T?): Pair<FloatArray, List<Pigment>> {
            val gain = DoubleArray(16) { 1.0 }; val tone = DoubleArray(16)
            var pale = marks.indices.map { red[it] || dark[it] }
            var sheet = proof(values(gain, tone))
            if (sheet != null) {
                val first = sheet
                pale = marks.indices.map { red[it] || first.light(areas[it], under).second < .25 }
                for (step in 0 until 10) {
                    var weak = false
                    for (i in marks.indices) {
                        val seen = sheet!!.light(areas[i], under)
                        val c = if (pale[i]) contrast(light, seen.third) else contrast(deep, seen.first)
                        if (c >= 4.6) continue
                        weak = true
                        if (step < 4) gain[i] *= if (pale[i]) 1.12 else .9
                        else tone[i] = (tone[i] + if (pale[i]) .2 else -.16).coerceIn(-.62, .9)
                    }
                    if (!weak) break
                    sheet = proof(values(gain, tone)) ?: break
                }
            }
            return values(gain, tone) to pale.map { if (it) MenuPigments.milk else MenuPigments.ink }
        }
    }
    /** `spare`: more paper than the page on either side, in page widths. */
    class Swatch internal constructor(val values: FloatArray, val spare: Float) : PrintJob
    /** `shades` has one entry per drink. */
    class Light internal constructor(val drinks: List<PrintDrink>, val shades: List<FloatArray>, val height: Double) : PrintJob
    /** `lean` and `length` are how far a shadow leans and how long it is, in heights of its glass. */
    class Room internal constructor(val drinks: List<PrintDrink>, val seats: List<PrintSeat>, val values: FloatArray, val lean: Double, val length: Double) : PrintJob
    /**
     * A page its glasses can stand on before it is painted, so nobody waits in front of an empty one. `cups` are the painted parts of the
     * drinks' own pictures, in page widths.
     */
    sealed interface Standing : PrintJob {
        val drinks: List<PrintDrink>; val cups: List<MenuRect>; val ground: Pigment; val height: Double
        /** What a glass built from circles and lines is seen against, so that its line shows. Most pages are strong enough for a pale one. */
        fun behind(i: Int): Pigment = deepWall
    }
    /** `coarse` and `fine` are the pieces of the wall and of a glass. */
    class Window internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment, internal val glows: List<MenuPictures.Glow>,
        val coarse: Double, val fine: Double, val seed: Int, override val height: Double) : Standing {
        /** Where light falls, how far, and in what colour. */
        fun lights(body: (Double, Double, Double, Pigment) -> Unit) = glows.forEach { body(it.x, it.y, it.r, it.color) }
    }
    /** `haze` hangs in the air between the fields; from `calm` down there is only the ground. `names` are where the ink is read off the paint. Fields and names in 1/1080 of the page's width. */
    class Field internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment, val haze: Pigment, val calm: Double,
        val fields: List<ColourField.Field>, val names: List<MenuRect>, override val height: Double) : Standing
    /** Lengths of dyed paper from the top of the page down to `floor`, from the left. */
    class Curtain internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment,
        val hangings: List<CurtainPaint.Hanging>, val floor: Double, override val height: Double) : Standing {
        override fun behind(i: Int) = hangings.firstOrNull { it.drink == i }?.up ?: ground
    }
    /** `seats` from the back of the room to the front. `edge` is the far edge of the counter, `crown` and `radius` are the golden arc, `lamp` is how high the light hangs. In 1/1080 of the page's width. */
    class Night internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment, val seats: List<NightRoom.Seat>,
        val edge: Double, val crown: Double, val radius: Double, val lamp: Double, override val height: Double) : Standing
    /** Everything is a line or a flat shape; the glasses hang in front of them. */
    class Mobile internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment, val marks: List<MobileMark>, override val height: Double) : Standing {
        override fun behind(i: Int) = ground
    }
    /** Strokes and drops in the order they went down. */
    class Impasto internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment, val paint: List<ThickPaint.Mark>, override val height: Double) : Standing {
        override fun behind(i: Int) = ground
    }
    /** Shapes and squiggles from the back to the front; the glasses are set in front of all but the last two, which are the page's yellow head. */
    class Memphis internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment, val marks: List<MemphisMark>, override val height: Double) : Standing
    /** A pond. From `foot` down the water belongs to the title; `names` are where it has to lie dark and calm. In 1/1080 of the page's width. */
    class Lily internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment, val foot: Double, val names: List<MenuRect>,
        val mirrored: Boolean, override val height: Double) : Standing
    /** A plate of copper. `names` are kept clear of leaves, `foot` is how much of the border the frame hides at the bottom, `pitch` the distance between two lines. In 1/1080 of the page's width. */
    class Engraving internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment, val names: List<MenuRect>, val foot: Double, val pitch: Double,
        override val height: Double) : Standing {
        override fun behind(i: Int) = ground
    }
    /** A lawn by the water. `hills`, `shore` and `dusk` are where they begin on this page, from the top; a `titled` page keeps its sky free. In 1/1080 of the page's width. */
    class Dots internal constructor(override val drinks: List<PrintDrink>, override val cups: List<MenuRect>, override val ground: Pigment, val names: List<DotsPage.Name>,
        val hills: Double, val shore: Double, val dusk: Double, val titled: Boolean, val mirrored: Boolean, override val height: Double) : Standing
    /** `size` is one highball, in 1/1080 of the page's width. */
    class Shapes internal constructor(val tiles: List<ShapePage.Tile>, val size: Double, val height: Double) : PrintJob
}

private val deepWall = Pigment.of("#22338F")

/** One composed sheet: where the names and glasses go, and the paint still to be laid. `plates` are the squares of the prints. */
data class PrintPlan(val marks: List<PrintMark>, val plates: List<MenuRect>, val job: PrintJob)

/** One sheet to print. Two menus with the same drinks share it. */
data class PrintOrder(
    val style: MenuPosterStyle, val drinks: List<PrintDrink>, val height: Double,
    val chairs: List<MenuRect> = emptyList(), val mirrored: Boolean = false,
    /** Only a sky or a drop is painted for the paper it lies on. */
    val paper: MenuPaper = MenuPaper.ivory,
    /** How far down the title reaches, in page widths, for a page that carries it inside the painting. */
    val head: Double = 0.0,
    /** The same from the foot of the page, for a title that lies there. */
    val tail: Double = 0.0,
) {
    val seed = MenuPigments.seed(drinks.joinToString(",") { it.id })
    /** Thin colour disappears into a blackboard, so there it is laid on a white of its own. */
    val ground: Pigment? get() = if (paper == MenuPaper.chalkboard) MenuPigments.ground else null
    /** What shows through the paint. */
    val under: Pigment get() = ground ?: if (paper == MenuPaper.kraft) MenuPigments.kraft else MenuPigments.paper
}

/**
 * How far the paint stops short of the page, in page widths, where the page lies on more of its own paper. A wall keeps its own
 * margin; a sky or a drop runs off the page wherever the page ends with the screen. `spare` is the paper on either side of the
 * page that a drop may still spread onto.
 */
data class PrintEdge(val trim: Double = 0.0, val sides: Double = 0.0, val spare: Double = 0.0) {
    /** Only what this style really paints differently, so sheets are shared wherever they can be. */
    fun of(style: MenuPosterStyle) = when (style) {
        MenuPosterStyle.group -> PrintEdge(trim = trim)
        MenuPosterStyle.light -> page
        in MenuPosterStyle.pictures -> page
        // Only where a drop could reach the end of the spare paper too does it have to stop.
        MenuPosterStyle.swatch -> PrintEdge(sides = if (spare < SPARE) 0.0 else sides, spare = spare)
        else -> PrintEdge(sides = sides)
    }

    companion object {
        /** Covers, single sheets and exports: the paint runs to the edge. */
        val page = PrintEdge()
        private const val SPARE = .35
        /** `beside`: the paper left on either side of the page. Rounded up, so a page that settles by a hair keeps its sheet. */
        fun onPaper(beside: Double) = PrintEdge(.024, if (beside > .004) .024 else 0.0, min(SPARE, ceil(beside * 20) / 20))
    }
}

/**
 * The compositions of a painted menu (iOS `MenuPigments`). They follow the drinks themselves, so the same evening always
 * prints the same sheet on every device.
 */
object MenuPigments {
    val paper = Pigment.of("#FAF6EB")
    val kraft = Pigment.of("#E3CDA2")
    val ground = Pigment.of("#F3ECDC")
    val ink = Pigment.of("#13211D")
    val milk = Pigment.of("#FFFBF1")

    /** FNV-1a, as iOS `InkRandom.hash`. */
    fun seed(text: String): Int {
        var hash = 0xCBF29CE484222325uL
        for (byte in text.toByteArray()) hash = (hash xor byte.toUByte().toULong()) * 0x100000001B3uL
        return (hash % 1_000_003uL).toInt()
    }

    private val rack = object : LinkedHashMap<Pair<PrintOrder, PrintEdge>, PrintPlan>(16, .75f, true) {
        override fun removeEldestEntry(eldest: Map.Entry<Pair<PrintOrder, PrintEdge>, PrintPlan>) = size > 40
    }

    fun plan(order: PrintOrder, on: PrintEdge = PrintEdge.page): PrintPlan {
        val edge = on.of(order.style); val key = order to edge
        synchronized(rack) { rack[key] }?.let { return it }
        val plan = when (order.style) {
            MenuPosterStyle.swatch -> swatch(order, edge)
            MenuPosterStyle.light -> light(order)
            MenuPosterStyle.group -> room(order, edge.trim)
            MenuPosterStyle.window -> MenuPictures.window(order)
            MenuPosterStyle.shape -> ShapePage.plan(order)
            MenuPosterStyle.field -> FieldPage.plan(order)
            MenuPosterStyle.curtain -> CurtainPage.plan(order)
            MenuPosterStyle.night -> NightPage.plan(order)
            MenuPosterStyle.mobile -> MobilePage.plan(order)
            MenuPosterStyle.memphis -> MemphisPage.plan(order)
            MenuPosterStyle.impasto -> ImpastoPage.plan(order)
            MenuPosterStyle.lily -> LilyPage.plan(order)
            MenuPosterStyle.dots -> DotsPage.plan(order)
            MenuPosterStyle.engraving -> EngravingPage.plan(order)
            else -> dusk(order, edge)
        }
        synchronized(rack) { rack[key] = plan }
        return plan
    }

    // Colour

    /** Almost clear or milky: a glass that has a hue but hardly any colour. */
    private val Lab.pale get() = x > .8 && chroma < .075

    /**
     * A drink that is almost clear still gets a colour: what little hue it has, turned up, like shadows on snow. It is the hue in its
     * glass, the same in every style and wherever the drink stands on the menu. Of the greenish ones the clearest are a little
     * cooler, or a martini would be the green of a margarita. The clearer the drink, the thinner its paint.
     */
    fun pigment(color: Pigment): Pigment {
        val c = color.oklab; val hue = (c.hue + 360) % 360
        fun paint(light: Double, strength: Double, hue: Double) = Lab(light, cos(hue / 57.3) * strength, sin(hue / 57.3) * strength).pigment()
        return if (c.pale) paint(min(c.x, .90 - c.chroma), min(.1, .045 + c.chroma), if (hue >= 105 && hue < 150) hue + 14 * max(.0, 1 - c.chroma / .05) else hue)
            else if (c.x > .86) paint(.85, c.chroma * 1.45, hue) else color
    }

    /** Dark browns let some warmth through, or they dry like mud. */
    private fun warm(color: Pigment, light: Boolean): Pigment {
        val c = color.lab
        if (c.x >= .62 || c.hue <= 34 || c.hue >= 100 || c.chroma >= .15) return color
        val w = min(1.0, (.68 - c.x) / .12) * .8
        return (if (light) Lab(c.x + .09 * w, c.y + .055 * w, c.z + .032 * w) else Lab(c.x + .01 * w, c.y + .062 * w, c.z + .004 * w)).pigment()
    }

    // 晚霞

    private class Band(val drink: Int, val high: Pigment, val low: Pigment, val middle: Lab, val hue: Double, val clear: Boolean, val cool: Boolean)

    /** Clear and blue drinks go up into the sky, warm ones come down to the horizon, and the darkest cool ones are the sea. */
    private fun arrange(drinks: List<PrintDrink>): Pair<List<Band>, Int> {
        val sky = drinks.mapIndexed { index, drink ->
            val low = pigment(drink.colors.first()); val high = pigment(drink.colors.last()); val m = (low.lab + high.lab) / 2.0
            val hue = if (m.hue < -65) m.hue + 360 else m.hue
            Band(index, high, low, m, hue, drink.colors.first().oklab.pale, m.chroma >= .026 && hue > 125)
        }.toMutableList()
        val n = sky.size
        if (n < 2) return sky to 0
        val wanted = if (n < 3) 1 else max(1, (n * .27).roundToInt())
        val sea = sky.filter { it.cool && it.hue > 150 && it.hue < 275 }.sortedBy { it.middle.x }.take(wanted).toMutableList()
        sky.removeAll(sea)
        while (sea.size < wanted && sky.isNotEmpty()) sky.minBy { it.middle.x }.let { sea += it; sky -= it }
        fun key(band: Band) = when {
            band.cool && band.hue > 150 -> -300.0
            band.clear -> band.hue - 200
            else -> band.hue + (band.middle.x - .5) * 70
        }
        return sky.sortedBy(::key) + sea.sortedByDescending { it.middle.x } to sea.size
    }

    private fun dusk(order: PrintOrder, margin: PrintEdge): PrintPlan {
        val full = order.height; val edge = full * .945; val high = edge + .02; val drinks = order.drinks.take(16); val n = drinks.size
        val (bands, sea) = arrange(drinks)
        val dice = PigmentDice(order.seed % 9999)
        val seed = order.seed % 997 / 97.0; val top = .135; val sky = n - sea
        val press = if (n > 10) .42 else if (n > 6) .7 else 1.0
        val weights = bands.indices.map { i ->
            val t = if (i < sky) (if (sky > 1) i / (sky - 1.0) else 0.0) else if (sea > 1) (i - sky) / (sea - 1.0) else .5
            ((if (i < sky) 1.42 - .72 * t else .8 + .5 * t) * (.84 + dice.next() * .34)).pow(press)
        }
        val total = weights.sum()
        val b = mutableListOf(top)
        weights.forEach { b += b.last() + it / total * (edge - top) }
        val horizon = if (n == 1) top + (edge - top) * .72 else b[sky]

        val left = .064
        val twoTone = mutableListOf<Double>(); val red = mutableListOf<Boolean>()
        val marks = bands.mapIndexed { i, band ->
            val drink = drinks[band.drink]; val height = b[i + 1] - b[i]; val length = max(1.0, drink.ems)
            val size = max(.045, min(if (drink.latin) min(.16, height * .56) else min(.12, height * .42), (1 - left * 2) / length))
            val low = band.low.lab; val d = low - band.high.lab
            val two = n > 1 && sqrt(d.x * d.x + d.y * d.y + d.z * d.z) > .16
            twoTone += if (two) 1.0 else 0.0
            red += low.chroma > .13 && low.hue > -25 && low.hue < 41 && low.x < .63
            val width = min(1 - left * 2, length * size)
            PrintMark(band.drink, if (order.mirrored) 1 - left - width / 2 else left + width / 2,
                if (n == 1) top + height * .13 else b[i] + height * (if (two) .63 else .53), width, height * .72, size)
        }
        // Two colours that would turn to mud keep a line of dry paper between them.
        val overlap = DoubleArray(17); val tilt = DoubleArray(17)
        for (i in 1 until n) {
            val p = bands[i - 1].middle; val q = bands[i].middle; val sum = p.chroma + q.chroma; val both = hypot(p.y + q.y, p.z + q.z) / 2
            overlap[i] = .14 - .15 * min(1.0, (if (sum > 0) 1 - both / (sum / 2) else 0.0) * 1.6)
        }
        val sun = listOf(.6 + dice.next() * .2, horizon - .05)
        for (i in 1 until n) if (abs(b[i] - horizon) > 1e-4) {
            tilt[i] = (if (i % 2 == 1) 1 else -1) * (if (n < 4) .35 else .62 + dice.next() * .5) *
                minOf(b[i] - b[i - 1], b[i + 1] - b[i], .16) * (if (i % 5 == 4) -.6 else 1.0)
        }
        val bloom = mutableListOf<Double>()
        for (i in 0 until 2) {
            val x = .55 + dice.next() * .5; val y = (.08 + (i + dice.next()) / 2 * .8) * edge
            bloom += listOf(x, y, .1 + dice.next() * .12, dice.next() * 9)
        }
        val calm = marks.flatMap { listOf(it.x, it.y, it.width / 2, it.type * .36) }
        val flow = .0011 * min(1.0, .22 + .78 * (edge / n) / .17)
        val page = listOf(high, seed, horizon, n.toDouble(), edge, full, margin.sides, 0.0) + padded(calm, 64)
        val form = padded(b, 17) + overlap.toList() + tilt.toList() + padded(twoTone, 16)
        val colour = padded(bands.flatMap { it.high.values }, 48) + padded(bands.flatMap { it.low.values }, 48) +
            padded(bloom, 24) + sun + (if (n == 1) 1.0 else 0.0)
        return PrintPlan(marks, emptyList(), PrintJob.Dusk(flow.toFloat(), page, form, colour, marks, red, bands.map { it.middle.x < .55 }, order.under))
    }

    private val Pigment.values get() = listOf(r, g, b)

    // 试色

    private class Drop(val x: Double, val y: Double, val r: Double, val drink: Int, var crowd: Double = 0.0)
    private class Label(val box: MenuRect, val drink: Int, val own: Double)
    private class Size(val r: Double, val w: Double, val h: Double)
    /** One large drop, a few middling ones, and the rest off the tip of the brush. The second row says how many others each may touch. */
    private val radii = listOf(1.0, .56, .38, .47, .27, .36, .2, .31, .17, .27, .15, .23, .135, .2, .125, .17)
    private val touching = listOf(0, 1, 2, 0, 1, 0, 1, 0, 1, 1, 0, 2, 0, 1, 0, 1)

    /** Distance from a drop's middle to a name. */
    private fun reach(box: MenuRect, x: Double, y: Double) = hypot(max(box.x, min(x, box.right)) - x, max(box.y, min(y, box.bottom)) - y)

    /** Large drops fall first and small ones look for room; names are only written on clean paper, beside their own drop. */
    private fun place(sizes: List<Size>, H: Double, safe: Double, seed: Int): Pair<List<Drop>, List<Label>>? {
        var k = 1.0
        while (k > .5) {
            for (turn in 0 until 4) {
                val dice = PigmentDice(seed + turn * 131 + (k * 1000).roundToInt()); val drops = mutableListOf<Drop>(); val labels = mutableListOf<Label>()
                for ((i, item) in sizes.withIndex()) {
                    val R = item.r * k
                    var best: Pair<Drop, MenuRect>? = null; var top = -1e9
                    search@ for (c in 0 until if (i == 0) 160 else 700) {
                        var x: Double; val y: Double
                        if (i == 0) {
                            x = if (sizes.size == 1) .62 + dice.next() * .12 else .66 + dice.next() * .3
                            if (sizes.size > 1 && seed % 3 == 1) x = 1 - x
                            y = if (sizes.size == 1) H * (.3 + dice.next() * .06) else R * (.55 + dice.next() * .45) + .05
                        } else if (c % 3 != 0) {
                            val b = drops[(dice.next() * drops.size).toInt()]; val a = dice.next() * 6.283; val d = (b.r + R) * (.93 + dice.next() * .12)
                            x = b.x + cos(a) * d; y = b.y + sin(a) * d
                        } else {
                            x = dice.next() * 1.06 - .03; y = safe * .6 + dice.next() * (H - safe * .6)
                        }
                        if (y > H - R * 1.2 - .02 || y < R * .3 || x < R * .45 || x > 1 - R * .35) continue
                        var score = 0.0; var touch = 0
                        for (q in drops) {
                            val d = hypot(q.x - x, q.y - y) / (q.r + R)
                            if (d < .86) continue@search
                            if (d < 1.05) {
                                touch++
                                if (i > 1) score -= (1 - min(1.0, abs(q.x - x) / (q.r + R) / .62)) * .9 + q.crowd * .45
                            } else if (d < 1.3) score -= .45
                        }
                        if (labels.any { reach(it.box, x, y) < R * 1.24 + .006 }) continue
                        val wanted = touching[i]
                        score += if (wanted > 0) (if (touch == wanted) 1.2 else if (touch == 1) .8 else -.5) else if (touch > 0) -1.0 else .6
                        val gap = R * .22 + .018
                        val xs = DoubleArray(4); val ys = DoubleArray(4)
                        xs[0] = x + R + gap; ys[0] = y - item.h * .5 + (dice.next() - .5) * R
                        xs[1] = x - R - gap - item.w; ys[1] = y - item.h * .5 + (dice.next() - .5) * R
                        xs[2] = x - item.w * (.3 + dice.next() * .4); ys[2] = y + R * 1.2 + .014
                        xs[3] = x - item.w * (.3 + dice.next() * .4); ys[3] = y - R * 1.2 - .014 - item.h
                        var label: MenuRect? = null; var liked = -1e9
                        for (m in 0 until 4) {
                            if (xs[m] < .055 || xs[m] + item.w > .945 || ys[m] < safe || ys[m] + item.h > H - .045) continue
                            val box = MenuRect(xs[m], ys[m], item.w, item.h); val own = reach(box, x, y) - R
                            if (own < R * .17 + .006 || drops.any { reach(box, it.x, it.y) < max(it.r * 1.2 + .006, own + .022 + it.r) } ||
                                labels.any { reach(it.box, x, y) - R < it.own + .022 || it.box.grown(.02, .012).meets(box) }) continue
                            val value = PREFERRED[m] + dice.next() * .25
                            if (value > liked) { liked = value; label = box }
                        }
                        if (label == null) continue
                        score += liked
                        if (wanted == 0) score += min(drops.minOfOrNull { hypot(it.x - x, it.y - y) - it.r - R } ?: 9.0, .25) * 3
                        if (i > 0) {
                            var sx = (x - .5) * R * R; var sy = (y - H / 2) * R * R; var weight = R * R
                            for (q in drops) { val a = q.r * q.r; sx += (q.x - .5) * a; sy += (q.y - H / 2) * a; weight += a }
                            score -= hypot(sx * 1.6, sy) / weight * 2.2
                        }
                        if (score > top) { top = score; best = Drop(x, y, R, i) to label }
                    }
                    val (drop, box) = best ?: break
                    for (q in drops) if (hypot(q.x - drop.x, q.y - drop.y) < (q.r + R) * 1.05) q.crowd += 1
                    drops += drop
                    labels += Label(box, i, reach(box, drop.x, drop.y) - R)
                }
                if (drops.size == sizes.size) return drops to labels
            }
            k *= .93
        }
        return null
    }
    private val PREFERRED = doubleArrayOf(.3, .12, .2, .05)
    private fun MenuRect.grown(dx: Double, dy: Double) = MenuRect(x - dx, y - dy, width + dx * 2, height + dy * 2)
    private fun MenuRect.meets(o: MenuRect) = x < o.right && o.x < right && y < o.bottom && o.y < bottom

    private fun swatch(order: PrintOrder, margin: PrintEdge): PrintPlan {
        val H = order.height; val drinks = order.drinks.take(16); val n = drinks.size; val safe = .15
        val first = if (n == 1) .6 else if (n <= 3) .47 else if (n <= 5) .42 else if (n <= 9) .35 else .29
        var sizes = drinks.mapIndexed { i, drink ->
            var size = if (i > 0) (if (n <= 5) .062 else if (n <= 9) .052 else .044) else if (n == 1) .115 else if (n <= 5) .088 else .066
            if (drink.latin) size *= 1.1
            size = max(.038, min(size, .62 / max(1.0, drink.ems)))
            Size(first * radii[i], min(.62, drink.ems * size), size * (if (drink.ems * size > .62) 2.1 else 1.12))
        }
        var found = place(sizes, H, safe, order.seed % 9973)
        repeat(2) {
            if (found == null) {
                sizes = sizes.map { Size(it.r * .74, it.w * .84, it.h * .84) }
                found = place(sizes, H, safe, order.seed % 9973)
            }
        }
        // Nothing fits a page of very long names: one column of drops, each with its name beside it.
        val (drops, labels) = found ?: run {
            val step = (H - safe - .05) / n; val r = min(.12, step * .38)
            val column = (0 until n).map { Drop(.17, safe + step * (it + .5), r * (if (it % 2 == 0) 1.0 else .8), it) }
            column to column.map { Label(MenuRect(.34, it.y - step * .3, .58, step * .6), it.drink, 0.0) }
        }

        val dice = PigmentDice(order.seed % 7919)
        val seed = order.seed % 997 / 97.0
        val colors = drinks.map { drink -> warm(pigment(drink.colors.last()), true) to warm(pigment(drink.colors.first()), false) }
        val marks = labels.map { label ->
            val size = sizes[label.drink].h / if (drinks[label.drink].ems * sizes[label.drink].h > 1.2) 2.1 else 1.12
            PrintMark(label.drink, label.box.x + label.box.width / 2, label.box.y + label.box.height / 2, label.box.width, label.box.height,
                if (found == null) min(.06, label.box.height * .6) else min(size, label.box.height / 1.05), dice.next() * 4.4 - 2.9, Pigment.of("#24332E"))
        }
        fun clear(x: Double, y: Double, margin: Double) = labels.none { it.box.grown(margin, margin).let { b -> x >= b.x && x < b.right && y >= b.y && y < b.bottom } }
        val blob = mutableListOf<Double>(); val form = mutableListOf<Double>(); val high = mutableListOf<Double>(); val low = mutableListOf<Double>(); var count = 0
        fun add(x: Double, y: Double, r: Double, drink: Int, seed: Double, turn: Double, squash: Double) {
            blob += listOf(x, y, r, seed); form += listOf(turn, squash)
            high += colors[drink].first.values; low += colors[drink].second.values
            count++
        }
        for (drop in drops) add(drop.x, drop.y, drop.r, drop.drink, dice.next() * 9, (dice.next() - .5) * 1.1, .9 + dice.next() * .24)
        // One ring of water that dried on its own.
        var stain = emptyList<Double>(); var tint = emptyList<Double>()
        for (turn in 0 until 300) {
            if (stain.isNotEmpty()) break
            val z = .07 + dice.next() * .09; val x = dice.next(); val y = safe + dice.next() * (H - safe - z * 1.3 - .03)
            if (y + z * 1.25 > H - .03 || !clear(x, y, z + .012) || drops.any { hypot(it.x - x, it.y - y) < it.r + z * .55 }) continue
            stain = listOf(x, y, z, dice.next() * 9)
            tint = colors[0].second.values.map { -ln(max(.01, it)) * .8 + .08 }
        }
        for (turn in 0 until 500) {
            if (count >= min(40, n + if (n == 1) 26 else 18)) break
            val b = drops[min(n - 1, (dice.next().pow(1.7) * min(n, 6)).toInt())]; val a = dice.next() * 6.283
            val d = b.r * (1.12 + dice.next().pow(2) * .85); val z = .0025 + dice.next().pow(3) * min(.02, b.r * .06); val x = b.x + cos(a) * d; val y = b.y + sin(a) * d
            if (!clear(x, y, z + .018) || y > H - z - .03 || stain.isNotEmpty() && hypot(x - stain[0], y - stain[1]) < stain[2] * 1.35 + z ||
                drops.any { hypot(x - it.x, y - it.y) < it.r * 1.1 + z }) continue
            add(x, y, z, b.drink, dice.next() * 9, 0.0, 1.0)
        }
        val bloom = mutableListOf<Double>()
        for (b in drops.filter { it.r > .085 }.take(6)) {
            val a = .4 + dice.next() * 2.2; val d = b.r * (.2 + dice.next() * .5)
            bloom += listOf(b.x - cos(a) * d * (if (b.x > .6) 1 else -1), b.y + sin(a) * d * .8, b.r * (.26 + dice.next() * .24), dice.next() * 9)
        }
        val values = listOf(H, seed, -9.0, 0.0, H, H, margin.sides, 0.0) + List(80) { 0.0 } + count.toDouble() + padded(blob, 160) + padded(form, 80) +
            padded(high, 120) + padded(low, 120) + padded(bloom, 24) + padded(stain, 16) + padded(tint, 12)
        return PrintPlan(marks, emptyList(), PrintJob.Swatch(values.map(Double::toFloat).toFloatArray(), margin.spare.toFloat()))
    }

    // 长影

    /** The width the shadow's soft edge is measured for. */
    const val WIDTH = 1100

    private val stemmed = setOf(Glassware.coupe, Glassware.margarita, Glassware.martini, Glassware.nickAndNora, Glassware.flute, Glassware.wine)

    private fun light(order: PrintOrder): PrintPlan {
        val H = order.height; val drinks = order.drinks; val n = drinks.size; val boxes = drinks.map { it.box }
        var lean = tan((if (n <= 2) 19 else if (n == 3) 13 else 10) * PI / 180)
        val bottom = .95 * H; val top = .03; val tall = H * (if (n == 1) .345 else if (n <= 3) .27 else .23)
        val widths = boxes.map { it.right - it.left }; val breadth = widths.sum(); val highest = boxes.maxOf { it.foot - it.top }
        val left = .045; val right = min(.9, 1 - lean * (bottom - H * .33) * (if (n <= 2) .55 else .95)); val room = right - left
        val s = min(room / (breadth + .07 * (n - 1)), min(.62, tall) / highest)
        val gap = if (n > 1) min((room - breadth * s) / (n - 1), s * .42) else 0.0; val line = breadth * s + gap * (n - 1)
        val ground = max(top + highest * s, H * (if (n == 1) .40 else if (n == 2) .33 else if (n == 3) .31 else .265))
        var x = left + (room - line) * (if (n == 1) .22 else .4)
        // The sun drops no lower than the last name can follow it on the page.
        val last = boxes[n - 1]; val end = x + line - (last.right - last.cx) * s
        lean = min(lean, max(.05, (.955 - end - (last.right - last.left) * s * .40) / ((bottom - ground) * .94)))
        // A bowl opens towards its rim, which lies furthest out and stays on the page whole.
        val stems = drinks.map { it.glass in stemmed }
        if (stems[n - 1]) lean = min(lean, max(.05, (.985 - end - (last.right - last.cx) * s * 1.4) / (bottom - ground)))
        val angle = atan(lean)
        val marks = mutableListOf<PrintMark>(); val plates = mutableListOf<MenuRect>(); val shades = mutableListOf<FloatArray>()
        for ((i, drink) in drinks.withIndex()) {
            val box = boxes[i]; val cx = x + (box.cx - box.left) * s; val foot = ground + if (n > 1) (drink.seed % 5 - 2) / 2.0 * .013 else 0.0
            x += widths[i] * s + gap
            val glass = box.foot - box.top; val run = bottom - foot; val K = run / (glass * s)
            // The name lies in the part of the shadow the drink itself throws.
            val from = box.foot - box.floor; val to = box.foot - box.surface; val middle = (from + to) / 2 + (to - from) * .02
            val ems = if (drink.upright) drink.name.codePointCount(0, drink.name.length) * 1.12 else drink.ems
            val length = max(run * (to - from) / glass * .96, run * .42)
            val type = max(.042, minOf(if (n == 1) .11 else if (n == 2) .078 else .058, s * .24, length / max(1.0, ems)))
            val reach = min(length, ems * type); val down = reach * cos(angle)
            val start = max(s * .05, min(middle * run / glass - down / 2, run * .97 - down))
            marks += PrintMark(i, cx + lean * start + sin(angle) * reach / 2, foot + start + down / 2, reach + .02, max(type * 1.5, s * .3), type,
                -angle * 180 / PI, script(drink.colors.first()))
            plates += MenuRect(cx - box.cx * s, foot - box.foot * s, s, s)
            val rough = when (drink.ice) { Ice.cubes -> 1.5; Ice.crushed -> 1.9; Ice.bigCube -> 1.2; Ice.sphere -> 1.1; else -> .6 }
            val up = foot - s * .035; val far = (glass + .10) * K * s; val half = s * .62; val tip = cx + lean * far
            shades += listOf(min(cx, tip) - half, up - s * .06 * K, max(cx, tip) + half, up + far, cx, up,
                start / (K * s), (start + down) / (K * s), type * .62 / s, .62, s, K, lean, box.cx, box.foot - .02,
                (drink.seed % 97).toDouble(), rough, .35 / (WIDTH * s), glass, H, if (stems[i]) glass * .15 else .0, from * .9).map(Double::toFloat).toFloatArray()
        }
        return PrintPlan(marks, plates, PrintJob.Light(drinks, shades, H))
    }

    /** Green black with a little of the drink in it. */
    private fun script(color: Pigment): Pigment {
        val most = color.high
        fun one(v: Double, green: Double) = green * .72 + ((most - (most - v) * 1.4) * .20).coerceIn(0.0, 1.0) * .45
        return Pigment(one(color.r, .085), one(color.g, .20), one(color.b, .17))
    }

    // 合影

    /** How tall each glass really stands beside a highball: the prints all draw it as large as they can. */
    internal fun stature(glass: Glassware) = when (glass) {
        Glassware.hurricane -> 1.06
        Glassware.flute -> 1.10
        Glassware.wine -> 1.04
        Glassware.martini, Glassware.highball, Glassware.collins -> 1.0
        Glassware.coupe, Glassware.margarita, Glassware.nickAndNora, Glassware.irishCoffee -> .92
        Glassware.tiki, Glassware.snifter -> .88
        Glassware.julep -> .80
        Glassware.rocks -> .68
        Glassware.copperMug -> .66
        Glassware.teacup -> .56
        Glassware.shot -> .50
    }
    private val stems = setOf(Glassware.coupe, Glassware.martini, Glassware.wine, Glassware.flute, Glassware.nickAndNora,
        Glassware.hurricane, Glassware.margarita, Glassware.irishCoffee)

    private fun seats(drinks: List<PrintDrink>, chairs: List<MenuRect>): List<PrintSeat> = drinks.zip(chairs) { drink, chair ->
        val box = drink.box
        val side = min(chair.width / max(.1, box.right - box.left), chair.height * stature(drink.glass) / max(.1, box.foot - box.top))
        PrintSeat(chair.x + chair.width / 2 + side * (box.cx - (box.left + box.right) / 2), chair.bottom, side, drink.glass in stems,
            chair.bottom < chairs.maxOf { it.bottom } - .2)
    }

    private enum class Family { blue, green, lime, plum, pink, red, pale, amber, night }
    private class Tone(val hue: Double, val saturation: Double, val light: Double, val depth: Double) {
        val family = when {
            hue >= 165 && hue < 255 -> Family.blue
            hue >= 100 && hue < 165 -> Family.green
            hue >= 60 && hue < 100 -> Family.lime
            hue >= 255 && hue < 338 -> Family.plum
            (hue < 26 || hue >= 338) && light > .62 -> Family.pink
            hue < 20 || hue >= 338 -> Family.red
            light > .66 || saturation < .3 -> Family.pale
            else -> Family.amber
        }
    }

    /** The room these drinks would be photographed in: the wall and its light are mixed from what they hold. */
    private fun room(order: PrintOrder, trim: Double): PrintPlan {
        val drinks = order.drinks; val seats = seats(drinks, order.chairs)
        val dice = PigmentDice(order.seed % 9973 + 77)
        val tones = drinks.map { drink ->
            val low = drink.colors.first(); val c = low.mix(drink.colors.last(), .4); val most = c.high; val least = c.low; val d = most - least
            val light = (most + least) / 2
            val hue = when { d == 0.0 -> 0.0; most == c.r -> ((c.g - c.b) / d + 6) % 6; most == c.g -> (c.b - c.r) / d + 2; else -> (c.r - c.g) / d + 4 }
            Tone(hue * 60, if (d == 0.0) 0.0 else d / max(.01, 1 - abs(2 * light - 1)), light, .3 * low.r + .59 * low.g + .11 * low.b)
        }
        val counts = tones.groupingBy { it.family }.eachCount()
        val common = counts.entries.minWith(compareByDescending<Map.Entry<Family, Int>> { it.value }.thenBy { it.key.ordinal })
        var kind = when { tones.sumOf { it.depth } / tones.size < .30 -> Family.night; Family.blue in counts -> Family.blue; else -> common.key }
        if (kind != Family.night && kind != Family.blue && common.value.toDouble() / tones.size <= .55) {
            val choices = listOf(Family.plum, Family.green, Family.lime, Family.pink, Family.red).filter { it in counts }
            kind = if (choices.isEmpty()) Family.amber else choices[min(choices.size - 1, (dice.next() * choices.size).toInt())]
        }
        val (hue, saturation, light) = when (kind) {
            Family.night -> Triple(17.0, .36, .25)
            Family.blue -> Triple(186.0, .36, .74)
            Family.green -> Triple(140.0, .22, .72)
            Family.lime -> Triple(84.0, .27, .73)
            Family.plum -> Triple(335.0, .20, .74)
            Family.pink -> Triple(22.0, .50, .85)
            Family.red -> Triple(17.0, .46, .72)
            Family.amber -> Triple(28.0, .40, .62)
            Family.pale -> Triple(48.0, .34, .80)
        }
        val night = kind == Family.night
        val model = if (night) tones.minBy { it.depth } else tones.firstOrNull { it.family == kind } ?: tones[0]
        val turn = (model.hue - hue + 540) % 360 - 180
        val wall = hsl(hue + (turn * .3).coerceIn(-12.0, 12.0), saturation + (dice.next() - .5) * .06, light + (dice.next() - .5) * .04)
        val sheet = if (kind == Family.amber) Pigment.of("#FAF2E2") else paper
        val lamp = Pigment.of(if (night) "#EEA85C" else if (kind == Family.amber || kind == Family.red) "#FFE8C4" else "#FFFCF0")
        val toRight = dice.next() < .5; val back = seats.minOf { it.foot }; val front = seats.maxOf { it.foot }; val tallest = seats.maxOf { it.side * .8 }
        val horizon = back - if (front - back > .1) min((front - back) * .24, tallest * .2) else tallest * .2
        val lean = (if (night) 1.02 else .40 + dice.next() * .42) * (if (toRight) 1 else -1); val length = if (night) .165 else .18 + dice.next() * .05
        val page = mutableListOf(order.height, horizon, order.seed % 97 / 9.7, if (toRight) 1.0 else -1.0, if (night) 1.0 else 0.0)
        page += if (night) listOf(.02 + dice.next() * .2, .62 + dice.next() * .2, .05, 1.0, .30 + dice.next() * .14, 1.1, .95 + dice.next() * .4)
            else listOf(.02 + dice.next() * .34, .24 + dice.next() * .16, .035 + dice.next() * .03, 1 + floor(dice.next() * 3), .03 + dice.next() * .12, .62 + dice.next() * .36, .16 + dice.next() * .5)
        page += wall.values + sheet.values + lamp.values + trim
        val plates = drinks.zip(seats) { drink, seat -> MenuRect(seat.x - drink.box.cx * seat.side, seat.foot - drink.box.foot * seat.side, seat.side, seat.side) }
        return PrintPlan(emptyList(), plates, PrintJob.Room(drinks, seats, page.map(Double::toFloat).toFloatArray(), lean, length))
    }

    private fun hsl(hue: Double, s: Double, l: Double): Pigment {
        fun one(n: Int): Double {
            val k = (n + hue / 30 + 24) % 12
            return l - s * min(l, 1 - l) * max(-1.0, minOf(k - 3, 9 - k, 1.0))
        }
        return Pigment(one(0), one(8), one(4))
    }

    private fun padded(values: List<Double>, count: Int) = values.take(count) + List(max(0, count - values.size)) { 0.0 }
}
