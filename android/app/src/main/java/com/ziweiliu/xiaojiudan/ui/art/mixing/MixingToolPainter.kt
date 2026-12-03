package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * The parts of iOS `BarToolRenderer` (Ink/Components/BarTools.swift) the film prints: materials, the sketch record and
 * the reference drawings of the jigger, Hawthorne strainer, bar spoon and muddler (100 × 140, ground at y ≈ 132).
 */
internal object BarToolRenderer {
    sealed class Material {
        data object Steel : Material()
        data object Wood : Material()
        data object Dark : Material()
        data object Ice : Material()
        data object Clear : Material()
        data class Paint(val hex: String) : Material()
    }

    class Sketch(
        var fills: List<Pair<Path, Material>> = emptyList(),
        /** Light detail lines: holes, ticks, grain. */
        var details: List<Path> = emptyList(),
        var strokes: List<Path> = emptyList(),
        var shines: List<Path> = emptyList(),
    )

    fun color(material: Material, theme: MixTheme): Color {
        // Same paper base the drinks and bottles mix into, so every illustration shares one palette.
        val paper = theme.illustrationPaper
        return when (material) {
            Material.Steel -> paper.mix(RGB("#BCC4C8"), if (theme.isNight) 0.62 else 0.8).color
            Material.Wood -> paper.mix(RGB("#B98552"), 0.85).color
            Material.Dark -> if (theme.isNight) RGB("#8A8178").color else RGB("#3A332D").color
            Material.Ice -> paper.mix(RGB("#D3E6EB"), if (theme.isNight) 0.4 else 0.9).color
            Material.Clear -> theme.shine.opacity(if (theme.isNight) 0.06 else 0.28)
            is Material.Paint -> paper.mix(RGB(material.hex), 0.92).color
        }
    }

    fun line(a: Pt, b: Pt): Path = path { move(a); line(b) }

    /** Hawthorne strainer seen from above: perforated disc, coiled spring, two ears and a handle. */
    val strainer: Sketch
        get() {
            val sketch = Sketch()
            val centre = Pt(50.0, 62.0)
            val radius = 24.0
            val disc = ellipsePath(Rct(centre.x - radius, centre.y - radius, radius * 2, radius * 2))
            val handle = roundedPath(Rct(45.0, 84.0, 10.0, 48.0), 5.0)
            val ears = Path()
            for (angle in listOf(-2.05, -1.09)) {
                val base = Pt(centre.x + cos(angle) * (radius - 1), centre.y + sin(angle) * (radius - 1))
                val tip = Pt(centre.x + cos(angle) * (radius + 7), centre.y + sin(angle) * (radius + 7))
                ears.ellipse(Rct((base.x + tip.x) / 2 - 3.2, (base.y + tip.y) / 2 - 3.2, 6.4, 6.4))
            }
            // The spring: loops running round the rim, leaving the handle side open.
            val spring = Path()
            val loops = 34.0
            val start = 2.25
            val end = 2 * PI + 0.9
            for (i in 0..240) {
                val t = start + (end - start) * i / 240
                val k = (t - start) / (end - start) * loops * 2 * PI
                val r = radius + 1.5 + 2.6 * cos(k)
                val along = 2.6 * sin(k) / radius
                val p = Pt(centre.x + cos(t + along) * r, centre.y + sin(t + along) * r)
                if (i == 0) spring.move(p) else spring.line(p)
            }
            val holes = Path()
            for ((ringR, count) in listOf(15.5 to 12, 8.5 to 7)) {
                for (i in 0 until count) {
                    val a = i.toDouble() / count * 2 * PI + 0.2
                    val p = Pt(centre.x + cos(a) * ringR, centre.y + sin(a) * ringR)
                    holes.ellipse(Rct(p.x - 1.4, p.y - 1.4, 2.8, 2.8))
                }
            }
            holes.ellipse(Rct(centre.x - 1.4, centre.y - 1.4, 2.8, 2.8))
            val slot = roundedPath(Rct(48.2, 116.0, 3.6, 10.0), 1.8)
            sketch.fills = listOf(handle to Material.Steel, ears to Material.Steel, disc to Material.Steel)
            sketch.details = listOf(holes, slot, spring)
            sketch.strokes = listOf(handle, ears, disc)
            sketch.shines = listOf(line(Pt(36, 52), Pt(34.5, 62)), line(Pt(47.5, 92), Pt(47.5, 108)))
            return sketch
        }

    /** Wooden muddler with a toothed head. */
    val muddler: Sketch
        get() {
            val sketch = Sketch()
            val body = path {
                move(Pt(45.5, 22))
                quad(Pt(54.5, 22), Pt(50, 12))
                line(Pt(56.5, 116))
                line(Pt(57, 131))
                line(Pt(43, 131))
                line(Pt(43.5, 116))
                close()
            }
            sketch.fills = listOf(body to Material.Wood)
            sketch.strokes = listOf(body)
            val details = mutableListOf(line(Pt(43.6, 116), Pt(56.4, 116.6)), line(Pt(43.2, 124), Pt(56.8, 124.4)))
            for (x in listOf(46.5, 50.0, 53.5)) details += line(Pt(x, 125.5), Pt(x, 130.5))
            // Wood grain.
            val grain = Path()
            grain.move(Pt(49, 30))
            grain.quad(Pt(49.6, 74), Pt(47.8, 52))
            grain.move(Pt(52.4, 62))
            grain.quad(Pt(53.2, 108), Pt(54, 86))
            details += grain
            sketch.details = details
            sketch.shines = listOf(line(Pt(47, 26), Pt(47.6, 50)))
            return sketch
        }

    /** Long bar spoon with a twisted shaft and a weighted end. */
    val barSpoon: Sketch
        get() {
            val sketch = Sketch()
            val bowl = path {
                move(Pt(50, 113))
                curve(Pt(50, 132), Pt(43, 117), Pt(43.2, 132))
                curve(Pt(50, 113), Pt(56.8, 132), Pt(57, 117))
                close()
            }
            val knob = ellipsePath(Rct(46.6, 5.0, 6.8, 8.5))
            val shaft = line(Pt(50, 13), Pt(50, 113))
            val twist = Path()
            var y = 26.0
            while (y < 104) {
                twist.move(Pt(48.4, y + 1.2))
                twist.line(Pt(51.6, y - 1.2))
                y += 4.2
            }
            sketch.fills = listOf(bowl to Material.Steel, knob to Material.Steel)
            sketch.details = listOf(twist)
            sketch.strokes = listOf(shaft, bowl, knob)
            sketch.shines = listOf(line(Pt(47.6, 119), Pt(47.4, 126)))
            return sketch
        }

    /** Japanese-style double jigger: a big cup on top of a small one. */
    val jigger: Sketch
        get() {
            val sketch = Sketch()
            val rim = Rct(32.0, 55.0, 36.0, 6.0)
            val top = path {
                move(Pt(32, 58))
                line(Pt(44.5, 96))
                line(Pt(55.5, 96))
                line(Pt(68, 58))
            }
            // Fill the steel cup, but leave its outline open: the ellipse alone defines the mouth.
            // Closing the outline adds a false black chord through the opening.
            val topFill = Path().apply { addPath(top); close() }
            val bottom = path {
                move(Pt(44.5, 100))
                line(Pt(35.5, 128))
                quad(Pt(64.5, 128), Pt(50, 133))
                line(Pt(55.5, 100))
            }
            val waist = roundedPath(Rct(44.0, 95.5, 12.0, 5.0), 1.2)
            val bottomFill = Path().apply { addPath(bottom); close() }
            val ticks = Path()
            for (y in listOf(72.0, 84.0)) {
                val inset = (y - 58) * 12.5 / 38
                ticks.move(Pt(33.5 + inset, y))
                ticks.line(Pt(39 + inset, y))
            }
            sketch.fills = listOf(topFill to Material.Steel, bottomFill to Material.Steel, ellipsePath(rim) to Material.Steel)
            sketch.details = listOf(ticks)
            sketch.strokes = listOf(top, bottom, waist, ellipsePath(rim))
            sketch.shines = listOf(line(Pt(38, 66), Pt(42, 84)), line(Pt(46.5, 106), Pt(43.5, 117)))
            return sketch
        }
}

/**
 * The moving bar tools, in the hand of `BarToolIllustration`: the regular pen, flat colour printed a little off
 * register, paper grain. Rigid tools are inked once; the shared Hawthorne drawing is projected
 * onto the cup as it settles, with a narrow side wall under its spring.
 */
internal class MixingToolPainter(val theme: MixTheme) {
    /** A tool's fills, and its outlines inked once in its local space at the pen width it is shown at. */
    private class Print(sketch: BarToolRenderer.Sketch, local: Affine = Affine.identity, scale: Double, seed: Long) {
        val fills: List<Pair<Path, BarToolRenderer.Material>> = sketch.fills.map { it.first.applying(local) to it.second }
        val details: Path
        val outline: Path
        val watercolorOutline: Path
        val shines: List<Path> = sketch.shines.map { it.applying(local) }
        /** The fills printed off register, and the grain bounds, built once rather than every frame. */
        val printedFills: List<Triple<Path, BarToolRenderer.Material, Pair<Rct, Rct>>> = fills.map { (path, material) ->
            val printed = path.offsetBy(1.1, 0.9)
            val bounds = printed.boundingRect
            Triple(printed, material, bounds to bounds.insetBy(-2.0, -2.0))
        }

        init {
            fun ink(paths: List<Path>, pen: com.ziweiliu.xiaojiudan.ui.ink.Pen, seed: Long): Path =
                inkOnce(paths.map { it.applying(local) }, pen, seed)
            details = ink(sketch.details, Pens.fine.scaled((1 / scale).toFloat(), minimumWidth = (0.6 / scale).toFloat()), seed)
            outline = ink(sketch.strokes, Pens.regular.scaled((1 / scale).toFloat()), seed + 1)
            watercolorOutline = ink(sketch.strokes, Pens.nib.scaled((1 / scale).toFloat()), seed + 1)
        }
    }

    private fun printFills(art: Print, c: Gfx) {
        for ((path, material, bounds) in art.printedFills) {
            c.fill(path, BarToolRenderer.color(material, theme))
            if (material == BarToolRenderer.Material.Clear) continue
            if (theme.watercolor) {
                // PORT: iOS tiles `Watercolor.granulation` here at an absolute opacity of 0.6; Android has no
                // granulation texture, so the paper grain stands in at the same strength (grain multiplies by day
                // and screens at night, as the tile's blend mode did).
                val pigment = c.copy()
                pigment.opacity = 1.0
                pigment.grain(path, bounds.first, 0.6, theme.isNight)
            } else c.grain(path, bounds.second, 0.5, theme.isNight)
        }
    }

    private fun printLines(art: Print, shineOpacity: Double = 0.85, shineWidth: Double = 1.6, c: Gfx) {
        c.fill(art.details, theme.ink.opacity(0.55))
        c.fill(if (theme.watercolor) art.watercolorOutline else art.outline, theme.ink)
        for (shine in art.shines) {
            c.stroke(shine, theme.shine.opacity(shineOpacity), shineWidth, StrokeCap.Round)
        }
    }

    private fun printed(art: Print, c: Gfx) {
        printFills(art, c)
        printLines(art, c = c)
    }

    // MARK: Jigger

    fun jigger(amount: Double, angle: Double, color: RGB, c: Gfx) {
        printFills(jiggerArt, c)
        c.fill(jiggerOpening, theme.inkSoft.opacity(0.38))
        val visibility = MixingJigger.surfaceVisibility(amount, angle)
        if (visibility > 0) {
            // Project the gravity plane only while the pool is visible through the mouth.
            // Inversion must not turn a tiny remaining film into a fully coloured aperture.
            val liquid = c.copy()
            liquid.opacity *= visibility
            liquid.clip(jiggerOpening)
            liquid.rotate(-angle)
            val surface = MixingLiquidSurface(MixingJigger.interior, angle, min(0.94, amount * 0.94))
            liquid.fill(rectPath(Rct(-45.0, surface.level, 90.0, 80.0)), theme.illustrationPaper.mix(color, 0.78).color)
            liquid.stroke(path { lines(listOf(Pt(-40.0, surface.level), Pt(40.0, surface.level))) }, theme.shine.opacity(0.8), 0.8)
        }
        printLines(jiggerArt, shineOpacity = 0.48, shineWidth = 1.0, c = c)
    }

    // MARK: Tin

    /** `angle` is the tin's turn on screen, in degrees; past a right angle it stands mouth up. */
    fun tin(angle: Double, c: Gfx) {
        val turned = abs(angle % 360)
        printed(if (turned > 90 && turned < 270) tinArt.first else tinArt.second, c)
    }

    // MARK: Strainer

    /**
     * The perforated face is raised above the cup. Draw the near metal edge and vertical spring
     * turns after the face, so its opaque fill cannot cover their thickness.
     */
    fun strainer(openness: Double, mouthRadius: Double, mouthDepth: Double, c: Gfx) {
        val shape = MixingStrainerGeometry(openness, mouthRadius, mouthDepth)
        val face = c.copy()
        face.concatenate(shape.faceTransform)
        printed(strainerArt.first, face)
        val spring = face.copy()
        spring.opacity *= min(1.0, max(0.0, openness))
        printLines(strainerArt.second, c = spring)
        if (shape.springHeight <= 0.01) return

        c.stroke(shape.contactEdge, theme.ink.opacity(0.18), 2.0, StrokeCap.Round)
        val steel = BarToolRenderer.color(BarToolRenderer.Material.Steel, theme)
        c.fill(shape.springWall, steel)
        c.fill(shape.springWall, theme.ink.opacity(0.10))
        c.ink(shape.springWall, Pens.fine, theme.inkSoft, 2811)
        c.ink(shape.coils, coilPen, theme.inkSoft, 2812)
        c.fill(shape.plateEdge, steel)
        c.ink(shape.plateEdge, Pens.fine, theme.ink, 2813)
    }

    // MARK: Spoon and muddler

    fun spoon(c: Gfx) { printed(spoonArt, c) }
    fun muddler(c: Gfx) { printed(muddlerArt, c) }

    // MARK: Ice bucket and scoop

    /** Behind the bucket's ice and front wall: the dark inside of its opening and the far half of its rim. */
    fun bucketInside(c: Gfx) {
        c.fill(bucketOpening, BarToolRenderer.color(BarToolRenderer.Material.Dark, theme).opacity(0.55))
        c.fill(bucketRim, theme.ink)
    }

    /** The front wall, over the ice and the scoop's bowl. */
    fun bucket(c: Gfx) { printed(bucketArt, c) }

    fun scoop(c: Gfx) { printed(scoopArt, c) }

    companion object {
        // MARK: Geometry shared with the choreography

        /** The jigger's open top, in its local space: the waist at the origin, the rim 24.8 above it. */
        val jiggerOpening: Path = ellipsePath(Rct(-10.6, -26.4, 21.2, 3.2))
        /** From its hook to the hanging strainer's plate centre. */
        const val strainerHang = (121.0 - 62) * 1.35
        /** The reference Hawthorne, centred on its plate and turned handle-up to hang by its slot. */
        val strainerTransform: Affine = Affine.translation(-50.0, -62.0).concatenating(Affine.scale(-1.35, -1.35))
        /** The bar spoon from its knob to its bowl, and the muddler from end to end. */
        const val spoonLength = 157.0
        const val muddlerLength = 155.0
        /** How far the tin's base is from its origin, below it when the tin stands mouth up. */
        const val tinBase = 80.0

        /** Only this front wall occludes the scoop and the ice; its curved top follows the front half of the rim. */
        val bucketFront: Path
            get() = path {
                move(Pt(-34, -25))
                quad(Pt(34, -25), Pt(0, -11))
                line(Pt(26, 28))
                quad(Pt(-26, 28), Pt(0, 38))
                close()
            }

        private val coilPen = Pens.fine.scaled(0.8f)

        /** The illustration's double jigger, its waist moved to the origin. */
        private val jiggerArt by lazy(LazyThreadSafetyMode.PUBLICATION) {
            Print(BarToolRenderer.jigger,
                local = Affine.translation(-50.0, -98.0).concatenating(Affine.scale(0.62, 0.62)),
                scale = MixingStage.jiggerScale, seed = 840)
        }

        /**
         * A Boston shaker's tin. Its origin is where the glass's rim sits inside it when it caps the glass: the mouth is
         * 16 below that and the base 80 above. Whichever end faces up shows as a whole ellipse.
         */
        private fun tinSketch(mouthUp: Boolean): BarToolRenderer.Sketch {
            val sketch = BarToolRenderer.Sketch()
            val mouth = Ellipse(Pt(0.0, 16.0), 37.0, 4.5)
            val base = Ellipse(Pt(0.0, -tinBase), 29.0, 4.0)
            // The lower end on screen shows its front arc: the mouth's underside capped, the base's upper side standing.
            val wall = path {
                if (mouthUp) {
                    move(Pt(-37, 16))
                    line(Pt(-29.0, -tinBase))
                    quad(Pt(29.0, -tinBase), Pt(0.0, -tinBase - 8))
                    line(Pt(37, 16))
                } else {
                    move(Pt(-29.0, -tinBase))
                    line(Pt(-37, 16))
                    quad(Pt(37, 16), Pt(0, 25))
                    line(Pt(29.0, -tinBase))
                }
            }
            val body = Path().apply { addPath(wall); close() }
            val top = if (mouthUp) mouth else base
            sketch.fills = listOf(body to BarToolRenderer.Material.Steel,
                top.path to (if (mouthUp) BarToolRenderer.Material.Paint("#6E777B") else BarToolRenderer.Material.Steel))
            sketch.strokes = listOf(wall, top.path)
            // A rolled band a little way in from the mouth.
            val band = Path()
            band.move(Pt(-36, 7))
            band.quad(Pt(36, 7), Pt(0.0, if (mouthUp) 2.5 else 11.5))
            sketch.details = listOf(band)
            sketch.shines = listOf(BarToolRenderer.line(Pt(-27, -66), Pt(-31, -6)))
            return sketch
        }

        /** (up, down) */
        private val tinArt by lazy(LazyThreadSafetyMode.PUBLICATION) {
            Print(tinSketch(true), scale = 1.0, seed = 825) to Print(tinSketch(false), scale = 1.0, seed = 830)
        }
        private val tinMasks by lazy(LazyThreadSafetyMode.PUBLICATION) {
            tinSketch(true).fills[0].first to tinSketch(false).fills[0].first
        }

        fun tinMask(angle: Double): Path {
            val turned = abs(angle % 360)
            return if (turned > 90 && turned < 270) tinMasks.first else tinMasks.second
        }

        /** (face, spring) */
        private val strainerArt by lazy(LazyThreadSafetyMode.PUBLICATION) {
            val face = BarToolRenderer.strainer
            // The reference sketch's last detail is its face-on spring. It gives way to compressed,
            // vertical turns when seated; the disc, holes, ears and handle remain the same drawing.
            val spring = BarToolRenderer.Sketch()
            spring.details = listOf(face.details.last())
            face.details = face.details.dropLast(1)
            Print(face, local = strainerTransform, scale = 1.0, seed = 2810) to
                Print(spring, local = strainerTransform, scale = 1.0, seed = 2814)
        }

        val spoonTransform: Affine = Affine.translation(-50.0, -128.0).concatenating(Affine.scale(1.0, 1.28))
        private val spoonArt by lazy(LazyThreadSafetyMode.PUBLICATION) {
            Print(BarToolRenderer.barSpoon, local = spoonTransform, scale = 0.82, seed = 2870)
        }
        private val muddlerArt by lazy(LazyThreadSafetyMode.PUBLICATION) {
            Print(BarToolRenderer.muddler,
                local = Affine.translation(-50.0, -131.0).concatenating(Affine.scale(1.3, 1.3)),
                scale = 0.72, seed = 864)
        }

        /** The bucket's near wall and its rim's front edge; the far half of the rim is drawn behind the ice. */
        private val bucketArt by lazy(LazyThreadSafetyMode.PUBLICATION) {
            val sketch = BarToolRenderer.Sketch()
            sketch.fills = listOf(bucketFront to BarToolRenderer.Material.Steel)
            val lip = Path()
            lip.move(Pt(-33, -22.8))
            lip.quad(Pt(33, -22.8), Pt(0, -9.7))
            val bands = Path()
            for (y in listOf(-6.0, 21.0)) {
                val inset = (y + 25) * 8 / 53
                bands.move(Pt(-34 + inset, y))
                bands.quad(Pt(34 - inset, y), Pt(0.0, y + 12))
            }
            sketch.details = listOf(lip, bands)
            val ears = Path()
            for (x in listOf(-36.0, 36.0)) ears.ellipse(Rct(x - 3.5, -17.0, 7.0, 7.0))
            sketch.strokes = listOf(bucketFront, ears)
            sketch.shines = listOf(BarToolRenderer.line(Pt(-24, -12), Pt(-20, 20)))
            Print(sketch, scale = MixingStage.bucket.scale, seed = 847)
        }
        private val bucketRim by lazy(LazyThreadSafetyMode.PUBLICATION) {
            val far = Path()
            far.move(Pt(-34, -25))
            far.quad(Pt(34, -25), Pt(0, -39))
            // iOS strokes every part of the far rim with the same seed, open.
            val pen = Pens.regular.scaled((1 / MixingStage.bucket.scale).toFloat())
            Path().apply {
                for ((points, _) in far.polylines()) {
                    com.ziweiliu.xiaojiudan.ui.ink.InkGeometry.stroke(points.map { it.offset }, false, pen, 848)?.let { addPath(it) }
                }
            }
        }
        private val bucketOpening: Path = ellipsePath(Rct(-34.0, -32.0, 68.0, 14.0)).offsetBy(1.1, 0.9)

        /**
         * A shallow steel scoop: an open lip, rounded heel and a narrow handle joined behind the bowl.
         * The mouth remains at MixingMotion.scoopMouth so carried ice leaves through the open end.
         */
        val scoopSketch: BarToolRenderer.Sketch
            get() {
                val sketch = BarToolRenderer.Sketch()
                val handle = path {
                    // The flared neck grows out of the heel rather than ending in a square tab.
                    move(Pt(16, -7))
                    quad(Pt(34, -3), Pt(25, -2))
                    line(Pt(68, -4))
                    quad(Pt(74, 0), Pt(77, -4))
                    quad(Pt(68, 4), Pt(77, 4))
                    line(Pt(34, 3))
                    quad(Pt(16, 8), Pt(25, 3))
                    close()
                }
                val bowl = path {
                    move(Pt(-38, -12))
                    quad(Pt(8, -21), Pt(-15, -21))
                    curve(Pt(10, 20), Pt(34, -18), Pt(33, 15))
                    quad(Pt(-38, 13), Pt(-12, 22))
                    quad(Pt(-38, -12), Pt(-36, 0))
                    close()
                }
                val well = path {
                    // Almost flush at the open lip; increasingly deep below the rounded rear wall.
                    move(Pt(-38, -11))
                    quad(Pt(5, -11), Pt(-16, -13))
                    curve(Pt(6, 10), Pt(22, -10), Pt(23, 8))
                    quad(Pt(-38, 12), Pt(-15, 15))
                    close()
                }
                val rearWall = path {
                    move(Pt(-30, -14))
                    quad(Pt(8, -19), Pt(-10, -21))
                    curve(Pt(10, 16), Pt(30, -17), Pt(29, 12))
                }
                val slot = roundedPath(Rct(63.0, -1.4, 7.0, 2.8), 1.4)
                sketch.fills = listOf(handle to BarToolRenderer.Material.Steel, bowl to BarToolRenderer.Material.Paint("#87969B"),
                    well to BarToolRenderer.Material.Paint("#C3CED0"))
                sketch.details = listOf(rearWall, slot)
                sketch.strokes = listOf(handle, bowl)
                sketch.shines = listOf(BarToolRenderer.line(Pt(-35, 12), Pt(-12, 16)),
                    BarToolRenderer.line(Pt(-26, -17), Pt(-5, -20)),
                    BarToolRenderer.line(Pt(32, -1), Pt(54, -2)))
                return sketch
            }
        private val scoopArt by lazy(LazyThreadSafetyMode.PUBLICATION) {
            Print(scoopSketch, scale = MixingStage.scoopScale, seed = 851)
        }
    }
}
