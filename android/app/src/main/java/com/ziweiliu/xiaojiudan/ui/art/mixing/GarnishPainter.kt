package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import com.ziweiliu.xiaojiudan.core.Garnish
import com.ziweiliu.xiaojiudan.ui.ink.InkRandom
import com.ziweiliu.xiaojiudan.ui.ink.Pen
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.PI
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Draws garnishes relative to a glass rim, in the same design space as the glass. The iOS `InkPainting` pieces it
 * relies on (citrus faces, leaves, cherries, pineapple) are ported below as its own members.
 */
internal class GarnishPainter(
    var context: Gfx,
    val theme: MixTheme,
    val rim: Ellipse,
    val surfaceY: Double,
    val toView: Affine,
    val scale: Double,
    var random: InkRandom,
) {
    var pickHalfWidth: Double? = null

    /** Canonical right-hand drawing anchor; layout translates it to a free rim slot. */
    private fun perch(): Pair<Pt, Double> = Pt(rim.center.x + rim.rx * 0.8, rim.center.y) to 1.0

    private val size: Double get() = min(max(rim.rx * 0.40, 7.2), 12.5)

    private val pickSupports: Pair<Pt, Pt>
        get() = Pt(rim.center.x - (pickHalfWidth ?: (rim.rx * 1.08)), rim.center.y - 3) to
            Pt(rim.center.x + (pickHalfWidth ?: (rim.rx * 1.08)), rim.center.y + 3)

    /** `onLeft` says the garnish ends up on the left of the rim; it defaults to where `placement` is. */
    fun draw(garnish: Garnish, geometry: MixGlass, placement: Pt? = null, onLeft: Boolean? = null, occludeInVessel: Boolean = true) {
        val previous = context
        context = previous.copy()
        if (occludeInVessel && MixingGarnishGeometry.isInserted(garnish)) {
            MixingGarnishGeometry.frontWall(geometry)?.let { wall -> context.clip(wall.applying(toView), inverse = true) }
        }
        val contact = MixingGarnishGeometry.contact(garnish, geometry, surfaceY)
        if (placement != null) {
            context.translateBy((placement.x - contact.x) * scale, (placement.y - contact.y) * scale)
        }
        // A hooked wedge hangs down outside the glass, so on the left of the rim it leans the other way.
        if (garnish in hooked && (onLeft ?: placement?.let { it.x < rim.center.x } ?: false)) {
            val pivot = contact.applying(toView)
            context.translateBy(pivot.x, pivot.y)
            context.scaleBy(-1.0, 1.0)
            context.translateBy(-pivot.x, -pivot.y)
        }
        drawShape(garnish, geometry)
        context = previous
    }

    private fun drawShape(garnish: Garnish, geometry: MixGlass) {
        when (garnish) {
            Garnish.lemonWheel -> wheel(rind = "#E9B92F", flesh = "#F6DD72")
            Garnish.limeWheel -> wheel(rind = "#5F9A2E", flesh = "#B8D46A")
            Garnish.orangeWheel -> wheel(rind = "#E07B12", flesh = "#F6AE45")
            Garnish.grapefruitSlice -> wheel(rind = "#E0644A", flesh = "#F49A84")
            Garnish.lemonWedge -> wedge(rind = "#E9B92F", flesh = "#F6DD72")
            Garnish.limeWedge -> wedge(rind = "#5F9A2E", flesh = "#B8D46A")
            Garnish.orangeSlice -> halfWheel(rind = "#E07B12", flesh = "#F6AE45")
            Garnish.lemonTwist -> twist("#EDC23A")
            Garnish.limeTwist -> twist("#7FAE3E")
            Garnish.candiedGinger -> gingerPick()
            Garnish.orangeTwist -> twist("#E8862A")
            Garnish.cherry -> cherry()
            Garnish.olive -> fruitPick(Garnish.olive)
            Garnish.mint -> mintSprig()
            Garnish.rosemary -> needles()
            Garnish.cucumber -> cucumber()
            Garnish.pineapple -> pineapple()
            Garnish.strawberry -> berryOnRim("#D23A3A")
            Garnish.berries -> fruitPick(Garnish.berries)
            Garnish.lychee -> fruitPick(Garnish.lychee)
            Garnish.coffeeBeans -> beans()
            Garnish.nutmeg -> specks("#8A5A35")
            Garnish.saltRim -> crust("#FFFFFF")
            Garnish.sugarRim -> crust("#FFF7E6")
            Garnish.umbrella -> umbrella()
            Garnish.cinnamon -> stick("#9A5B2E", lean = 0.35)
            Garnish.celery -> celery()
            Garnish.appleSlice -> appleSlice()
            Garnish.flower -> flower("#E58BA7", petals = 5, radius = size * 0.55)
            Garnish.jasmine -> jasmine()
            Garnish.basil -> sprig("#508250", leaves = 3)
            Garnish.coriander -> sprig("#73A85E", leaves = 5)
            Garnish.grapefruitTwist -> twist("#E6B567")
            Garnish.chili -> chili()
            Garnish.onion -> fruitPick(Garnish.onion)
            Garnish.grapes -> fruitPick(Garnish.grapes)
            Garnish.passionFruit -> passionFruit(geometry)
        }
    }

    private fun chili() {
        val (anchor, side) = perch()
        val pepper = Path()
        pepper.move(Pt(anchor.x, anchor.y - 20))
        pepper.curve(Pt(anchor.x + side * 10, anchor.y + 4), Pt(anchor.x + side * 12, anchor.y - 18), Pt(anchor.x + side * 16, anchor.y - 2))
        pepper.curve(Pt(anchor.x, anchor.y - 20), Pt(anchor.x + side * 3, anchor.y + 2), Pt(anchor.x - side * 4, anchor.y - 11))
        pepper.close()
        fillAndInk(pepper, "#C95136")
        val stem = Path()
        stem.move(Pt(anchor.x, anchor.y - 19))
        stem.quad(Pt(anchor.x + side * 3, anchor.y - 28), Pt(anchor.x - side * 4, anchor.y - 26))
        line(stem, hex("#587D48"))
    }

    private fun passionFruit(geometry: MixGlass) {
        val width = geometry.width(surfaceY)
        val available = width?.let { (it.second - it.first) * 0.40 } ?: (rim.rx * 0.75)
        val r = min(min(size * 1.18, max(3.0, available)), 12.5)
        val c = Pt(rim.center.x, surfaceY - r * 0.28)
        // A shallow bowl seen from above: purple shell below a pale pith lip.
        val shell = path {
            move(Pt(c.x - r, c.y))
            curve(Pt(c.x + r, c.y), Pt(c.x - r * 0.9, c.y + r * 1.18), Pt(c.x + r * 0.9, c.y + r * 1.18))
            close()
        }
        fillAndInk(shell, "#785063", fine)
        val lip = ellipsePath(Rct(c.x - r, c.y - r * 0.48, r * 2, r * 0.96))
        fillAndInk(lip, "#E9D8B8", fine)
        val pulp = ellipsePath(Rct(c.x - r * 0.81, c.y - r * 0.35, r * 1.62, r * 0.70))
        fillAndInk(pulp, "#DCAE4B", Pen(width = (0.45 * scale).toFloat(), wobble = (0.12 * scale).toFloat()))
        for (i in 0 until 13) {
            val angle = i * 2.4
            val radius = r * sqrt((i + 1) / 14.0) * 0.72
            val x = c.x + cos(angle) * radius
            val y = c.y + sin(angle) * radius * 0.36
            val sac = ellipsePath(Rct(x - 1.35, y - 0.8, 2.7, 1.6))
            context.fill(sac.applying(toView), hex("#EEC868"))
            val seed = ellipsePath(Rct(x - 0.65, y - 0.4, 1.3, 0.8))
            context.fill(seed.applying(toView), hex("#514538"))
        }
        val waterline = Path()
        waterline.move(Pt(c.x - r * 0.8, c.y + r * 0.25))
        waterline.quad(Pt(c.x + r * 0.8, c.y + r * 0.25), Pt(c.x, c.y + r * 0.72))
        line(waterline, theme.shine.opacity(0.7), fine)
    }

    // MARK: Pieces

    private fun wheel(rind: String, flesh: String) {
        val (anchor, _) = perch()
        val r = size
        val center = Pt(anchor.x + 1, anchor.y - r * 0.57)
        val transform = Affine.scale(0.82, 1.0)
            .concatenating(Affine.rotation(-0.20))
            .concatenating(Affine.translation(center.x, center.y))
        val previous = context
        context = previous.copy()
        // A slit allows the lip to enter the fruit. It is a gap, not a line drawn on the slice.
        val slit = path {
            move(Pt(anchor.x - 0.65, anchor.y - 1))
            line(Pt(anchor.x + 0.9, anchor.y - 1))
            line(Pt(anchor.x + 1.4, anchor.y + r))
            line(Pt(anchor.x - 0.2, anchor.y + r)); close()
        }
        context.clip(slit.applying(toView), inverse = true)
        citrusFace(r, rind, flesh, 9, transform = transform)
        context = previous
    }

    private fun halfWheel(rind: String, flesh: String) {
        val (anchor, side) = perch()
        val r = size * 1.05
        val center = Pt(anchor.x + side * r * 0.1, anchor.y + 1)
        citrusFace(r, rind, flesh, 5, start = PI, end = 2 * PI, transform = Affine.translation(center.x, center.y))
    }

    /**
     * A wedge as it reads on the glass: a slice of the fruit cut not quite in half, notched in the middle of the cut edge
     * and hooked on the lip, tipped about 45° so its arc of peel faces up and out. Behind the arc the slice's depth shows
     * as a crescent of peel, thick in the middle and narrowing to the ends.
     */
    private fun wedge(rind: String, flesh: String) {
        val (anchor, _) = perch()
        val r = size * 1.25
        val cut = -r * 0.22
        val notch = r * 0.3
        // Slice space, y down: the slice's centre at the origin and the piece above the cut at y = `cut`. The lip sits at
        // the top of the notch.
        val place = Affine.translation(0.0, notch - cut)
            .concatenating(Affine.rotation(PI / 4))
            .concatenating(Affine.translation(anchor.x, anchor.y + rim.ry * 0.55))
        val end = asin(-cut / r)
        val piece = arc(r, PI + end, 2 * PI - end, 24)
        piece.close()
        val pen = Pen(width = (0.65 * scale).toFloat(), wobble = (0.12 * scale).toFloat())
        val previous = context
        context = previous.copy()
        val slit = rectPath(Rct(-0.6, cut - notch, 1.2, notch + 1.5))
        context.clip(slit.applying(place).applying(toView), inverse = true)
        fillAndInk(piece.applying(Affine.translation(0.0, -r * 0.13)).applying(place),
            RGB(rind).mix(RGB("#4A3420"), 0.2).color, pen)
        val notched = context
        context = notched.copy()
        // Cut along the chord only, so the rind keeps its whole outline.
        context.clip(rectPath(Rct(-r * 1.3, -r * 1.3, r * 2.6, r * 1.3 + cut)).applying(place).applying(toView))
        citrusFace(r, rind, flesh, 10, transform = place)
        context = notched
        val edge = Path()
        edge.move(Pt(-cos(end) * r, cut)); edge.line(Pt(cos(end) * r, cut))
        line(edge.applying(place), pen = pen)
        context = previous
    }

    private fun twist(color: String) {
        val (a, _) = perch()
        val ribbon = twistOutline(a)
        fillAndInk(ribbon, color, Pen(width = (0.6 * scale).toFloat(), wobble = (0.16 * scale).toFloat()))
        // The pale pith side shows where the peel turns over the lip.
        val pith = Path(); pith.move(Pt(a.x - 1, a.y - 3))
        pith.curve(Pt(a.x + 7, a.y + 5), Pt(a.x + 10, a.y - 6), Pt(a.x + 13, a.y))
        line(pith, hex("#F8E9BD"),
            if (detail >= 1) Pen(width = (1.4 * scale).toFloat(), wobble = (0.18 * scale).toFloat(), taper = (3 * scale).toFloat()) else fine)
        if (detail < 1) return
        val deep = RGB(color).mix(RGB("#4A3420"), 0.35)
        // The hanging end turns away from the light.
        val shade = Path(); shade.move(Pt(a.x + 5.4, a.y + 6.5))
        shade.curve(Pt(a.x + 6.6, a.y + 21), Pt(a.x + 1.6, a.y + 12), Pt(a.x + 2.6, a.y + 16))
        line(shade, deep.color.opacity(0.5), Pen(width = (0.9 * scale).toFloat(), wobble = (0.12 * scale).toFloat(), taper = (2 * scale).toFloat()))
        if (detail < 2) return
        val pores = Path()
        for (t in listOf(0.12, 0.3, 0.48, 0.66, 0.84)) {
            val point = Pt(a.x + 8.3 - t * 2.2 + value(-0.4, 0.4), a.y + 7 + t * 12.5)
            pores.ellipse(Rct(point.x - 0.33, point.y - 0.33, 0.66, 0.66))
        }
        tint(pores, deep.color.opacity(0.6))
    }

    private fun cherry() {
        val (anchor, side) = perch()
        val r = max(size * 0.46, 3.6)
        val c = Pt(anchor.x - side * r * 0.4, anchor.y - r * 0.5)
        cherryFruit(c, r)
        cherryStem(c, r, tip = Pt(c.x + side * r * 1.5, c.y - r * 3.3), bend = Pt(c.x - side * r * 0.35, c.y - r * 2.5))
    }

    private fun fruitPick(kind: Garnish) {
        val (start, end) = pickSupports
        val shaft = Path(); shaft.move(start); shaft.line(end)
        line(shaft, theme.inkSoft, Pen(width = (0.75 * scale).toFloat(), wobble = (0.12 * scale).toFloat()))
        // Two points of support on the lip; the fruit hides the skewer passing through it.
        for (i in 0 until 3) {
            val t = 0.37 + i * 0.15
            val c = lerp(start, end, t)
            val r = min(4.0, rim.rx * 0.17) * (if (i == 1) 1.04 else 0.93)
            val color = when (kind) {
                Garnish.onion -> "#F1EBD7"
                Garnish.olive -> "#98A450"
                Garnish.lychee -> "#F3E8DC"
                Garnish.grapes -> "#78546D"
                else -> "#5C537D"
            }
            val fruit = path {
                move(Pt(c.x, c.y - r * 1.04))
                curve(Pt(c.x + r, c.y + r * 0.16), Pt(c.x + r * 0.35, c.y - r), Pt(c.x + r, c.y - r * 0.7))
                curve(Pt(c.x - r, c.y + r * 0.16), Pt(c.x + r * 0.93, c.y + r * 1.22), Pt(c.x - r * 0.88, c.y + r * 1.1))
                curve(Pt(c.x, c.y - r * 1.04), Pt(c.x - r, c.y - r * 0.65), Pt(c.x - r * 0.3, c.y - r))
                close()
            }
            fillAndInk(fruit, color, Pen(width = (0.65 * scale).toFloat(), wobble = (0.12 * scale).toFloat()))
            if (kind == Garnish.onion) {
                val layer = Path(); layer.move(Pt(c.x, c.y - r * 0.7))
                layer.curve(Pt(c.x + r * 0.2, c.y + r * 0.65), Pt(c.x - r * 0.8, c.y - r * 0.4), Pt(c.x - r * 0.55, c.y + r * 0.5))
                line(layer, theme.inkFaint.opacity(0.7), fine)
                val root = Path(); root.move(Pt(c.x - 0.7, c.y + r * 0.72)); root.line(Pt(c.x + 0.6, c.y + r * 0.78))
                line(root, theme.inkSoft.opacity(0.65), fine)
            } else if (kind == Garnish.olive) {
                context.fill(ellipsePath(Rct(c.x + r * 0.1, c.y - r * 0.2, r * 0.6, r * 0.5)).applying(toView), hex("#B45B39"))
            }
            val shine = Path(); shine.move(Pt(c.x - r * 0.5, c.y)); shine.quad(Pt(c.x - r * 0.1, c.y - r * 0.65), Pt(c.x - r * 0.6, c.y - r * 0.5))
            line(shine, theme.shine.opacity(0.85), fine)
        }
    }

    private fun mintSprig() {
        val base = Pt(rim.center.x + rim.rx * 0.35, rim.center.y + 2)
        for ((i, tip) in mintTips.withIndex()) {
            val joint = Pt(base.x + tip[0] * 0.38, base.y + tip[1] * 0.55)
            val stem = Path(); stem.move(base)
            stem.quad(joint, Pt(base.x + 1, joint.y + 3))
            line(stem, pen = fine)
            leaf(joint, tip[2], if (i == 1) 12.0 else 10.0, if (i % 2 == 0) "#649B50" else "#467E43")
        }
    }

    private fun sprig(color: String, leaves: Int) {
        val base = Pt(rim.center.x + rim.rx * 0.35, rim.center.y + 2)
        val stem = Path()
        stem.move(base)
        stem.quad(Pt(base.x + 6, base.y - 16), Pt(base.x + 1, base.y - 9))
        line(stem, pen = fine)
        for (i in 0 until leaves) {
            val t = i.toDouble() / max(leaves - 1, 1)
            val at = Pt(base.x + 1 + t * 5, base.y - 4 - t * 12)
            val angle = (if (i % 2 == 0) -1.0 else 1.0) * 0.9 - 0.4 + value(-0.2, 0.2)
            leaf(at, angle, 7.5 - t * 1.5, color)
        }
    }

    private fun needles() {
        val base = Pt(rim.center.x + rim.rx * 0.3, rim.center.y + 3)
        val tip = Pt(base.x + 9, base.y - 24)
        val stem = Path()
        stem.move(base)
        stem.line(tip)
        line(stem, pen = pen)
        for (i in 1 until 9) {
            val p = lerp(base, tip, i / 9.0)
            for (side in listOf(-1.0, 1.0)) {
                val needle = Path()
                needle.move(p)
                needle.line(Pt(p.x + side * 4, p.y - 2.5))
                line(needle, hex("#4C7A44"), fine)
            }
        }
    }

    /**
     * A wedge cut from a ring of pineapple, notched from its core end toward the skin and hooked on the lip: the core
     * point down inside the glass, the skin tipped out away from it. The slice's thickness shows along the skin.
     */
    private fun pineapple() {
        val (anchor, _) = perch()
        val s = size * 1.15
        // Wedge space, y down: the core point below the lip, the skin arcing over the top, the lip at the origin.
        val core = Pt(0.0, s * 0.5)
        val left = Pt(-s * 0.78, -s * 0.95)
        val right = Pt(s * 0.78, -s * 0.95)
        val bow = Pt(0.0, -s * 1.45)
        val place = Affine.rotation(0.6).concatenating(Affine.translation(anchor.x, anchor.y + rim.ry * 0.55))
        val previous = context
        context = previous.copy()
        val notch = rectPath(Rct(-0.6, 0.0, 1.2, core.y + 1.5)).applying(place)
        context.clip(notch.applying(toView), inverse = true)
        // The far face, lifted a little, so the skin's depth shows above the near face.
        val far = path { move(core); line(left); quad(right, bow); close() }
        fillAndInk(far.applying(Affine.translation(s * 0.04, -s * 0.13)).applying(place), "#8F8442", fine)
        pineappleWedge(core.applying(place), left.applying(place), right.applying(place), bow.applying(place))
        context = previous
    }

    private fun cucumber() {
        val (a, _) = perch()
        val r = size
        val c = Pt(a.x + 1, a.y - r * 0.6)
        val outer = ellipsePath(Rct(c.x - r * 0.8, c.y - r, r * 1.6, r * 2))
        fillAndInk(outer, "#6D9552", fine)
        val flesh = ellipsePath(Rct(c.x - r * 0.65, c.y - r * 0.85, r * 1.3, r * 1.7))
        context.fill(flesh.applying(toView), hex("#D6DFB0"))
        for (i in 0 until 6) {
            val angle = i * PI / 3
            val seed = ellipsePath(Rct(c.x + cos(angle) * r * 0.31 - 0.6, c.y + sin(angle) * r * 0.40 - 1.2, 1.2, 2.4))
            context.fill(seed.applying(toView), hex("#F3ECD0"))
        }
    }

    private fun appleSlice() {
        val (a, _) = perch()
        val r = size
        val slice = path {
            move(Pt(a.x - r * 0.75, a.y - r * 1.2))
            quad(Pt(a.x + r, a.y + 2), Pt(a.x + r * 1.3, a.y - r * 1.4))
            quad(Pt(a.x - r * 0.75, a.y - r * 1.2), Pt(a.x - r * 0.25, a.y - r * 0.15)); close()
        }
        fillAndInk(slice, "#F1E1B9", fine)
        val peel = Path(); peel.move(Pt(a.x - r * 0.75, a.y - r * 1.2))
        peel.quad(Pt(a.x + r, a.y + 2), Pt(a.x + r * 1.3, a.y - r * 1.4))
        line(peel, hex("#B95845"), Pen(width = (1.25 * scale).toFloat(), wobble = (0.1 * scale).toFloat()))
        val seed = ellipsePath(Rct(a.x + 0.5, a.y - r * 0.5, 1.1, 2.1))
        context.fill(seed.applying(toView), hex("#785747"))
    }

    private fun celery() {
        stick("#ACC477", lean = -0.25)
        val tip = Pt(rim.center.x + rim.rx * 0.25 - 7.5, rim.center.y - 18)
        for (i in 0 until 3) {
            val a = Pt(tip.x + i * 1.4, tip.y + i * 3.0)
            leaf(a, if (i % 2 == 0) -2.15 else -0.7, 7.0, "#789853")
        }
    }

    private fun berryOnRim(color: String) {
        val (anchor, side) = perch()
        val r = size * 0.6
        val berry = Path()
        val c = Pt(anchor.x + side * r * 0.2, anchor.y - r * 0.7)
        berry.move(Pt(c.x - r, c.y - r * 0.4))
        berry.quad(Pt(c.x + r, c.y - r * 0.4), Pt(c.x, c.y - r * 1.1))
        berry.quad(Pt(c.x, c.y + r * 1.1), Pt(c.x + r * 0.9, c.y + r * 0.6))
        berry.quad(Pt(c.x - r, c.y - r * 0.4), Pt(c.x - r * 0.9, c.y + r * 0.6))
        berry.close()
        fillAndInk(berry, color)
        for (k in 0 until 5) {
            val px = c.x + value(-r * 0.5, r * 0.5)
            val p = Pt(px, c.y + value(-r * 0.2, r * 0.6))
            context.fill(ellipsePath(Rct(p.x - 0.5, p.y - 0.5, 1.0, 1.0)).applying(toView), hex("#F4E3A1"))
        }
        leaf(Pt(c.x, c.y - r * 0.8), -PI / 2 - 0.5, r * 0.9, "#5E9B4C")
        leaf(Pt(c.x, c.y - r * 0.8), -PI / 2 + 0.5, r * 0.9, "#5E9B4C")
    }

    /** Two cubes of candied ginger on a pick, resting across the rim. */
    private fun gingerPick() {
        val (start, end) = pickSupports
        val pick = Path()
        pick.move(start)
        pick.line(end)
        line(pick, pen = pen)
        for (t in listOf(0.38, 0.6)) {
            val c = lerp(start, end, t)
            val side = 5.4
            val cube = roundedPath(Rct(c.x - side / 2, c.y - side / 2, side, side), 1.2)
                .applying(Affine.translation(-c.x, -c.y).concatenating(Affine.rotation(value(-0.4, 0.4)))
                    .concatenating(Affine.translation(c.x, c.y)))
            fillAndInk(cube, "#E3B868", fine)
            for (k in 0 until 3) {
                val px = c.x + value(-2.0, 2.0)
                val p = Pt(px, c.y + value(-2.0, 2.0))
                context.fill(ellipsePath(Rct(p.x - 0.4, p.y - 0.4, 0.8, 0.8)).applying(toView), theme.shine)
            }
        }
    }

    private fun beans() {
        for (i in 0 until 3) {
            val c = Pt(rim.center.x - 6 + i * 6.0, surfaceY + value(-0.6, 0.6))
            val bean = ellipsePath(Rct(-2.6, -1.7, 5.2, 3.4))
                .applying(Affine.rotation(value(-0.6, 0.6)).concatenating(Affine.translation(c.x, c.y)))
            fillAndInk(bean, "#4A2C1A", fine)
            val crease = Path()
            crease.move(Pt(c.x - 1.6, c.y))
            crease.line(Pt(c.x + 1.6, c.y))
            line(crease, hex("#C79A6B"))
        }
    }

    private fun specks(color: String) {
        for (k in 0 until 14) {
            val px = rim.center.x + value(-rim.rx * 0.6, rim.rx * 0.6)
            val p = Pt(px, surfaceY + value(-1.5, 1.5))
            context.fill(ellipsePath(Rct(p.x - 0.55, p.y - 0.55, 1.1, 1.1)).applying(toView), hex(color))
        }
    }

    private fun crust(color: String) {
        // Separate adhered crystals keep the glass lip visible. No painted white bracelet.
        val count = (rim.rx * 4).toInt()
        val salt = InkRandom(if (color == "#FFFFFF") 910 else 911)
        fun saltValue(from: Double, to: Double) = salt.value(from.toFloat(), to.toFloat()).toDouble()
        for (i in 0 until count) {
            val angle = i.toDouble() / count * PI * 2 + saltValue(-0.03, 0.03)
            val point = rim.point(angle)
            val near = sin(angle) > 0
            val side = saltValue(0.65, 1.35) * (if (near) 1.0 else 0.65)
            val cx = point.x + saltValue(-0.5, 0.5)
            val center = Pt(cx, point.y + saltValue(-0.8, 1.3) + (if (near) 0.8 else 0.0))
            val crystal = path {
                move(Pt(center.x - side * 0.6, center.y))
                line(Pt(center.x, center.y - side * 0.65))
                line(Pt(center.x + side * 0.6, center.y - side * 0.05))
                line(Pt(center.x + side * 0.22, center.y + side * 0.7))
                close()
            }
            val shape = crystal.applying(toView)
            context.fill(shape, hex(color).opacity(if (near) 0.97 else 0.76))
            context.stroke(shape, theme.inkSoft.opacity(0.36), 0.22 * scale)
        }
    }

    private fun umbrella() {
        val base = Pt(rim.center.x - rim.rx * 0.38, min(surfaceY + 10, rim.center.y + 20))
        val top = Pt(base.x - 8, rim.center.y - 29)
        val shaft = Path(); shaft.move(Pt(top.x, top.y - 2)); shaft.line(base)
        line(shaft, theme.inkSoft, Pen(width = (0.8 * scale).toFloat(), wobble = (0.1 * scale).toFloat()))
        for (i in 0 until umbrellaEdge.size - 1) {
            val a = Pt(top.x + umbrellaEdge[i].x, top.y + umbrellaEdge[i].y)
            val b = Pt(top.x + umbrellaEdge[i + 1].x, top.y + umbrellaEdge[i + 1].y)
            val panel = path {
                move(top); quad(a, Pt((top.x + a.x) * 0.5, top.y + 3))
                quad(b, Pt((a.x + b.x) * 0.5, (a.y + b.y) * 0.5 - 2))
                quad(top, Pt((top.x + b.x) * 0.5, top.y + 3)); close()
            }
            fillAndInk(panel, if (i % 2 == 0) "#D8826E" else "#EBA18B", Pen(width = (0.55 * scale).toFloat(), wobble = (0.12 * scale).toFloat()))
        }
        val cap = ellipsePath(Rct(top.x - 0.8, top.y - 2.2, 1.6, 2.8))
        context.fill(cap.applying(toView), theme.illustrationPaper.color)
        line(cap, theme.inkSoft, fine)
    }

    private fun stick(color: String, lean: Double) {
        val base = Pt(rim.center.x + rim.rx * 0.25, surfaceY + 6)
        val top = Pt(base.x + lean * 30, rim.center.y - 18)
        val shape = Path()
        shape.move(Pt(base.x - 2, base.y))
        shape.line(Pt(top.x - 2, top.y))
        shape.line(Pt(top.x + 2, top.y))
        shape.line(Pt(base.x + 2, base.y))
        shape.close()
        fillAndInk(shape, color, fine)
    }

    private fun flower(color: String, petals: Int, radius: Double) {
        val c = Pt(rim.center.x + rim.rx * 0.2, surfaceY - 1)
        for (i in 0 until petals) {
            val angle = i.toDouble() / petals * 2 * PI
            val p = Pt(c.x + cos(angle) * radius * 0.6, c.y + sin(angle) * radius * 0.35)
            fillAndInk(ellipsePath(Rct(p.x - radius * 0.45, p.y - radius * 0.3, radius * 0.9, radius * 0.6)), color, fine)
        }
        context.fill(ellipsePath(Rct(c.x - 1.2, c.y - 0.9, 2.4, 1.8)).applying(toView), hex("#F2C94C"))
    }

    private fun jasmine() {
        val spots = listOf(Pt(rim.center.x - rim.rx * 0.2, surfaceY - 0.5), Pt(rim.center.x + rim.rx * 0.35, surfaceY + 0.8))
        for (c in spots) {
            for (i in 0 until 5) {
                val angle = i / 5.0 * 2 * PI + 0.3
                val petal = Path()
                petal.move(c)
                petal.quad(Pt(c.x + cos(angle) * 4.2, c.y + sin(angle) * 2.4),
                    Pt(c.x + cos(angle - 0.5) * 3.2, c.y + sin(angle - 0.5) * 2))
                petal.quad(c, Pt(c.x + cos(angle + 0.5) * 3.2, c.y + sin(angle + 0.5) * 2))
                fillAndInk(petal, "#FFFDF4", fine)
            }
            context.fill(ellipsePath(Rct(c.x - 0.8, c.y - 0.6, 1.6, 1.2)).applying(toView), hex("#E5C55A"))
        }
    }

    // MARK: InkPainting (iOS InkPieces.swift)

    private val pen: Pen by lazy(LazyThreadSafetyMode.NONE) { (if (theme.watercolor) Pens.nib else Pens.regular).scaled(scale.toFloat()) }
    private val fine: Pen by lazy(LazyThreadSafetyMode.NONE) {
        (if (theme.watercolor) Pens.hairline else Pens.fine).scaled(scale.toFloat(), minimumWidth = if (theme.watercolor) 0.35f else 0.6f)
    }
    /** Fills print a hair off their outlines. */
    private val offset: Affine by lazy(LazyThreadSafetyMode.NONE) { Affine.translation(0.32 * scale, 0.28 * scale) }
    /** How much small detail shows at this drawing size: none in list thumbnails, some on cards, all of it in hero art. */
    private val detail: Int get() = if (scale >= 1.4) 2 else if (scale >= 0.8) 1 else 0

    /** `InkRandom.value(range)` in Double, as iOS's CGFloat draw. */
    private fun value(from: Double, to: Double): Double = random.value(from.toFloat(), to.toFloat()).toDouble()

    /** A stem or twig colour: drawn as a bare line on the ground, at night it is lifted off the dark board. */
    private fun stalk(code: String): Color =
        if (theme.isNight) RGB(code).mix(RGB(1.0, 1.0, 1.0), 0.45).color else hex(code)

    /** Paint printed slightly off-register like the outlined pieces, without an outline of its own. */
    private fun tint(path: Path, color: Color) {
        context.fill(path.applying(toView).applying(offset), color)
    }

    private fun fillAndInk(path: Path, color: String, pen: Pen? = null) {
        fillAndInk(path, hex(color), pen)
    }

    private fun fillAndInk(path: Path, paint: Color, pen: Pen? = null) {
        val shape = path.applying(toView)
        val printed = shape.applying(offset)
        context.fill(printed, paint)
        if (theme.watercolor) {
            // PORT: iOS tiles `Watercolor.granulation` at an absolute opacity of 0.45; Android has no granulation
            // texture, so the paper grain stands in at the same strength (multiply by day, screen at night).
            val pigment = context.copy()
            pigment.opacity = 1.0
            pigment.grain(shape, shape.boundingRect, 0.45, theme.isNight)
        } else {
            context.grain(printed, shape.boundingRect.insetBy(-4.0, -4.0), 0.25, theme.isNight)
        }
        context.ink(shape, pen ?: this.pen, theme.ink, random.next())
    }

    /** The side of a round thing away from the light: `path` darkened toward its lower right. */
    private fun shade(path: Path, toward: Rct, color: Color) {
        val layer = context.copy()
        layer.clip(path.applying(toView).applying(offset))
        layer.fill(ellipsePath(toward).applying(toView), color)
    }

    private fun line(path: Path, color: Color? = null, pen: Pen? = null) {
        context.ink(path.applying(toView), pen ?: fine, color ?: theme.ink, random.next())
    }

    /**
     * Points along a circle of `radius` round the origin, from angle `start` to `end` (y down, so increasing angles turn
     * clockwise on screen).
     */
    private fun arc(radius: Double, start: Double, end: Double, steps: Int = 16): Path = path {
        for (k in 0..steps) {
            val angle = start + (end - start) * k / steps
            val point = Pt(cos(angle) * radius, sin(angle) * radius)
            if (k == 0) move(point) else line(point)
        }
    }

    /**
     * Citrus flesh as segments of pulp, the pale membranes showing between them and round a pith core. In hero art each
     * segment carries a stroke of juice vesicles.
     */
    private fun segments(start: Double, end: Double, count: Int, r: Double, flesh: String, transform: Affine) {
        val pulp = hex(flesh)
        val juice = RGB(flesh).mix(RGB(1.0, 1.0, 1.0), 0.3).color
        val step = (end - start) / count
        // Membranes keep one width from the core to the rind, so their angle narrows outward.
        val membrane = max(0.24, r * 0.024)
        val inner = r * 0.12
        val outer = r * 0.8
        for (i in 0 until count) {
            val a0 = start + i * step
            val a1 = a0 + step
            val segment = Path()
            segment.move(Pt(cos(a0 + membrane / inner) * inner, sin(a0 + membrane / inner) * inner))
            val from = a0 + membrane / outer
            val to = a1 - membrane / outer
            for (k in 0..6) {
                val angle = from + (to - from) * k / 6
                segment.line(Pt(cos(angle) * outer, sin(angle) * outer))
            }
            segment.line(Pt(cos(a1 - membrane / inner) * inner, sin(a1 - membrane / inner) * inner))
            segment.close()
            tint(segment.applying(transform), pulp)
            if (detail < 2) continue
            val angle = (a0 + a1) / 2 + step * value(-0.12, 0.12)
            val vesicle = Path()
            vesicle.move(Pt(cos(angle) * r * 0.38, sin(angle) * r * 0.38))
            vesicle.line(Pt(cos(angle + step * 0.06) * r * 0.66, sin(angle + step * 0.06) * r * 0.66))
            line(vesicle.applying(transform), juice,
                Pen(width = (0.34 * scale).toFloat(), wobble = (0.06 * scale).toFloat(), taper = (1.2 * scale).toFloat()))
        }
    }

    /** Oil pores dotted round the rind, for hero art. */
    private fun zest(r: Double, start: Double, end: Double, rind: String, transform: Affine) {
        val count = max((16 * (end - start) / (2 * PI)).toInt(), 4)
        val pores = Path()
        for (i in 0 until count) {
            val angle = start + (end - start) * (i + value(0.25, 0.75)) / count
            val point = Pt(cos(angle) * r * 0.93, sin(angle) * r * 0.93)
            pores.ellipse(Rct(point.x - 0.36, point.y - 0.36, 0.72, 0.72))
        }
        tint(pores.applying(transform), RGB(rind).mix(RGB("#4A3420"), 0.3).color.opacity(0.6))
    }

    /** The wet glint on a cut face, high on the side toward the light. */
    private fun wetShine(r: Double, transform: Affine) {
        if (detail < 1) return
        line(arc(r * 0.56, 3.6, 4.2, 6).applying(transform), theme.shine.opacity(0.85),
            Pen(width = (0.8 * scale).toFloat(), wobble = (0.1 * scale).toFloat(), taper = (1.6 * scale).toFloat()))
    }

    /**
     * A citrus cut face of `radius` round the origin, placed by `transform`: rind, pith, segments, and in hero art the
     * rind's pores, with the wet glint.
     */
    private fun citrusFace(r: Double, rind: String, flesh: String, count: Int, start: Double = 0.15, end: Double? = null, transform: Affine) {
        val end = end ?: (start + 2 * PI)
        val whole = end - start >= 2 * PI - 0.001
        fun disc(radius: Double): Path {
            if (whole) return ellipsePath(Rct(-radius, -radius, radius * 2, radius * 2))
            val p = arc(radius, start, end)
            p.close()
            return p
        }
        fillAndInk(disc(r).applying(transform), rind, Pen(width = (0.7 * scale).toFloat(), wobble = (0.15 * scale).toFloat()))
        tint(disc(r * 0.86).applying(transform), hex(PITH))
        segments(start, end, count, r, flesh, transform)
        if (detail >= 2) zest(r, start, end, rind, transform)
        wetShine(r, transform)
    }

    /** A plain pointed leaf along `angle` from `point`, with a darker midrib. */
    private fun leaf(point: Pt, angle: Double, length: Double, color: String) {
        val shape = Path()
        shape.move(Pt.zero)
        shape.quad(Pt(length, 0.0), Pt(length * 0.5, -length * 0.42))
        shape.quad(Pt.zero, Pt(length * 0.5, length * 0.42))
        shape.close()
        val transform = Affine.rotation(angle).concatenating(Affine.translation(point.x, point.y))
        fillAndInk(shape.applying(transform), color, fine)
        val vein = Path()
        vein.move(Pt.zero)
        vein.line(Pt(length * 0.8, 0.0))
        line(vein.applying(transform), theme.ink.opacity(0.5))
    }

    /** A pineapple wedge: core at `tip`, the skin a band along the curve from `top` to `end` bowing through `bow`. */
    private fun pineappleWedge(tip: Pt, top: Pt, end: Pt, bow: Pt) {
        fun skin(t: Double) = Pt((1 - t) * (1 - t) * top.x + 2 * t * (1 - t) * bow.x + t * t * end.x,
            (1 - t) * (1 - t) * top.y + 2 * t * (1 - t) * bow.y + t * t * end.y)
        val piece = path { move(tip); line(top); quad(end, bow); close() }
        fillAndInk(piece, "#F0C85A", fine)
        if (detail >= 1) {
            // Fibres run out from the core toward the skin.
            val fibres = Path()
            for (t in listOf(0.22, 0.42, 0.62, 0.8)) {
                fibres.move(lerp(tip, skin(t), 0.18)); fibres.line(lerp(tip, skin(t), 0.7))
            }
            line(fibres, hex("#F7DA88"), Pen(width = (0.4 * scale).toFloat(), wobble = (0.08 * scale).toFloat(), taper = (1.4 * scale).toFloat()))
        }
        // The skin: a band inside the curve, olive with brown eyes.
        val inset = 0.84
        val band = path {
            move(top); quad(end, bow)
            line(lerp(tip, end, inset)); quad(lerp(tip, top, inset), lerp(tip, bow, inset))
            close()
        }
        fillAndInk(band, "#9A8F45", fine)
        if (detail < 1) return
        // Eyes keep to the skin's scale, so a large wedge carries more and larger ones.
        val reach = hypot(top.x - tip.x, top.y - tip.y)
        val count = max(4, (reach / 9).toInt())
        val w = max(0.9, reach * 0.03)
        val h = w * 0.78
        val eyes = Path()
        for (i in 0 until count) {
            val c = lerp(skin((i + 0.5) / count), tip, 0.08)
            eyes.move(Pt(c.x - w, c.y - h)); eyes.line(Pt(c.x + w, c.y + h))
            eyes.move(Pt(c.x - w, c.y + h)); eyes.line(Pt(c.x + w, c.y - h))
        }
        line(eyes, hex("#5E4A2A").opacity(0.75), Pen(width = (0.45 * scale).toFloat(), wobble = (0.06 * scale).toFloat(), taper = (0.8 * scale).toFloat()))
    }

    /** A cherry round `c`: a little wider than tall, dimpled where the stem goes in, shaded away from the light. */
    private fun cherryFruit(c: Pt, r: Double) {
        val fruit = path {
            move(Pt(c.x, c.y - r * 0.74))
            curve(Pt(c.x + r, c.y - r * 0.04), Pt(c.x + r * 0.36, c.y - r * 1.1), Pt(c.x + r * 1.02, c.y - r * 0.8))
            curve(Pt(c.x, c.y + r * 0.98), Pt(c.x + r * 0.98, c.y + r * 0.6), Pt(c.x + r * 0.56, c.y + r * 0.98))
            curve(Pt(c.x - r, c.y - r * 0.04), Pt(c.x - r * 0.56, c.y + r * 0.98), Pt(c.x - r * 0.98, c.y + r * 0.6))
            curve(Pt(c.x, c.y - r * 0.74), Pt(c.x - r * 1.02, c.y - r * 0.8), Pt(c.x - r * 0.36, c.y - r * 1.1))
            close()
        }
        fillAndInk(fruit, "#A8132B")
        if (detail >= 1) {
            shade(fruit, Rct(c.x - r * 0.35, c.y - r * 0.4, r * 2.1, r * 2.1), hex("#6E0A1C").opacity(0.55))
        }
        val glint = ellipsePath(Rct(-r * 0.2, -r * 0.12, r * 0.4, r * 0.24))
            .applying(Affine.rotation(-0.55).concatenating(Affine.translation(c.x - r * 0.42, c.y - r * 0.22)))
        tint(glint, theme.shine.opacity(0.92))
    }

    /** The cherry's stem from its dimple at `c` to `tip`, bending through `bend`. */
    private fun cherryStem(c: Pt, r: Double, tip: Pt, bend: Pt) {
        val stem = Path()
        stem.move(Pt(c.x, c.y - r * 0.7))
        stem.quad(tip, bend)
        line(stem, stalk("#5E4026"),
            if (detail >= 1) Pen(width = (0.95 * scale).toFloat(), wobble = (0.14 * scale).toFloat(), taper = (2.4 * scale).toFloat()) else pen)
    }

    companion object {
        private val hooked = setOf(Garnish.lemonWedge, Garnish.limeWedge, Garnish.pineapple)
        private const val PITH = "#F3E7BC"
        private val mintTips = listOf(
            doubleArrayOf(-9.0, -10.0, -2.5), doubleArrayOf(0.0, -16.0, -1.9),
            doubleArrayOf(7.0, -15.0, -1.05), doubleArrayOf(10.0, -7.0, -0.3), doubleArrayOf(-4.0, -5.0, -2.85),
        )
        private val umbrellaEdge = listOf(Pt(-17, 11), Pt(-11, 14), Pt(-3, 15), Pt(6, 14), Pt(14, 11), Pt(18, 8))

        private val colors = ConcurrentHashMap<String, Color>()
        /** SwiftUI `Color(hex:)`. */
        private fun hex(value: String): Color = colors.getOrPut(value) { RGB(value).color }

        private fun lerp(a: Pt, b: Pt, t: Double) = Pt(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)

        /** Shared silhouette: the plate and rim use the very same peel, with different orientation. */
        fun twistOutline(a: Pt): Path = path {
            move(Pt(a.x - 4, a.y - 2))
            curve(Pt(a.x + 9, a.y + 5), Pt(a.x + 9, a.y - 11), Pt(a.x + 17, a.y - 1))
            curve(Pt(a.x + 8, a.y + 20), Pt(a.x + 1, a.y + 12), Pt(a.x + 3, a.y + 12))
            line(Pt(a.x + 6, a.y + 23))
            curve(Pt(a.x + 5, a.y + 4), Pt(a.x - 1, a.y + 13), Pt(a.x - 2, a.y + 10))
            curve(Pt(a.x - 4, a.y - 2), Pt(a.x + 12, a.y - 2), Pt(a.x + 6, a.y - 6))
            close()
        }
    }
}
