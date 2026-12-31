package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** The hour's light on the page. By the window, which way it falls follows the clock; at night a lamp stands over it. */
data class PaintLight(val sun: Double, val reach: Double, val night: Double, val noon: Double, val sky: Pigment) {
    fun toward(other: PaintLight, t: Double): PaintLight {
        fun mix(a: Double, b: Double) = a + (b - a) * t
        return PaintLight(mix(sun, other.sun), mix(reach, other.reach), mix(night, other.night), mix(noon, other.noon), sky.mix(other.sky, t))
    }

    fun isNear(other: PaintLight) = abs(sun - other.sun) + abs(reach - other.reach) + abs(night - other.night) + abs(noon - other.noon) < .01

    companion object {
        private val dawn = PaintLight(1.0, 1.05, 0.0, 0.0, Pigment(.955, .945, .965))
        val noon = PaintLight(.35, .35, 0.0, 1.0, Pigment.white)
        private val dusk = PaintLight(-1.0, 1.5, 0.0, 0.0, Pigment(.985, .915, .86))
        /** After dinner with the lights on: hardly a shadow, warm white paper. */
        private val evening = PaintLight(-.55, .7, 0.0, .72, Pigment(.985, .945, .905))
        val lamp = PaintLight(-.8, .85, 1.0, 1.0, Pigment.white)
        fun daylight(hour: Int) = when (hour) { in 5..10 -> dawn; in 11..15 -> noon; in 16..19 -> dusk; else -> evening }
    }
}

/** What a pour sounds and feels like. Only a hand on the glass is answered. */
interface PaintSenses {
    fun start(height: Double) {}
    fun fill(height: Double) {}
    fun stop() {}
    /** Another bottle, or fruit on the rim. */
    fun change() {}
    /** Ice against glass: how hard, and how large the lump. */
    fun ice(strength: Double, size: Double) {}
    /** A dash, or a slice of something. */
    fun drop() {}
    fun finish() {}
    /** The next glass has landed, or one great lump of ice. */
    fun arrive() {}
    /** A hand has filled the glass. Said with the last drop, before the fruit and the picture, which may never be seen. */
    fun filled() {}
    object None : PaintSenses
}

/**
 * The page a glass stands on (iOS `PaintStage`, without its pictures): what a hand asks of it, how the glass slides and sways,
 * and the hour's light. What happens in the glass is [PourGlass]. Nothing moves on its own: [step] answers false once the
 * paint has settled. The water of a glass is worked out on `cells` across.
 */
class PaintMotion(private val senses: PaintSenses = PaintSenses.None, private val cells: Int = 58, private val isReady: (String) -> Boolean) {
    /** `Waiting` stands empty until someone pours it, also where nothing moves. */
    enum class Entrance { Pencil, Waiting, Wet, Painted, Flooded }

    class Pose {
        /** How far the page's own colour still covers it, after a drop from the card ran over it. */
        var flood = 0.0
        /** How far the surface tips, and how far across the page the glass stands. */
        var tilt = 0.0; var x = 0.0; var time = 2.0
        var light = PaintLight.noon
    }

    var drink: PaintDrink? = null; private set
    /** What is in the glass, and what is on its way there. */
    var glass: PourGlass? = null; private set
    /** 0 is a pencil drawing, 1 a finished drink. */
    val poured get() = glass?.poured ?: 0.0
    /** The paint going in right now, by index. */
    val pouring get() = glass?.pouring
    /** A hand is filling the glass, or the last of it is still on its way in. */
    val isUnderWay get() = glass?.let { !it.isDrinking && (if (it.poured >= 1) !it.isDressed else held && it.poured > 0) } ?: false
    /** Someone has poured by hand for long enough to know how. */
    var isPractised = false; private set
    /** One glass is sliding out for the next. */
    val isTurning get() = turn != null
    /** The drink on the page, or the one on its way to it. */
    val heading: PaintDrink? get() = turn?.next ?: drink
    var pose = Pose(); private set
    /** Whether Reduce Motion is on. */
    var still = false
        set(value) { field = value; glass?.isStill = value; if (value) lean = 0.0 }

    private class Turn(var next: PaintDrink, val direction: Double, var speed: Double, var entrance: Entrance) { var waited = 0.0 }

    private var target = PaintLight.noon
    /** Where the print stands on the page, for a finger: its corner and its side. */
    private var printX = 0.0; private var printY = 0.0; private var printSide = 0.0
    private var held = false
    /** A hand did this, so it is heard and felt. */
    private var byHand = false
    private var wasFull = false
    private var stirring = false
    private var practice = 0.0
    private var auto = false
    private var until = 1.0
    private var runs = false
    private var opened = false
    private var dragging = false
    private var grip = 0.0
    private var slide = 0.0
    private var sway = 0.0
    private var lean = 0.0
    private var felt = 0.0
    /** How the phone has been held of late. Against that the drink tips, and in a moment it lies level again. */
    private var usual: Double? = null
    /** How far the surface is asked to tip. */
    internal val leaning get() = lean
    private var turn: Turn? = null
    /** The turn a finger took hold of. Let go the same way, the glass goes on where it was going. */
    private var caught: Turn? = null
    /** Where the glass was when the finger took hold of it. */
    private var from = 0.0
    private var landing = false

    /** Puts a drink on the page. The one already there keeps its paint, unless it is asked for as one that waits. */
    fun show(next: PaintDrink, entrance: Entrance) {
        if (drink?.id == next.id && turn == null && entrance != Entrance.Waiting) return
        silence()
        turn = null; caught = null
        drink = next
        begin(entrance)
    }

    /** The first drink of the day pours itself, once. */
    fun pourItself() {
        if (still || opened || poured >= 1 || held) return
        opened = true; auto = true; until = 1.0
    }

    /**
     * Slides the next glass in from `direction` (1 is from the right). A glass that was thrown leaves as fast as the finger let
     * it go. The next one comes full, unless it is one that still waits to be poured.
     */
    fun turn(next: PaintDrink, direction: Double, entrance: Entrance = Entrance.Wet) {
        // Swiped again before this one is gone: the next one is another.
        turn?.let { if (it.next.id != next.id) { it.next = next; it.entrance = entrance; it.waited = 0.0 }; return }
        if (drink == null || next.id == drink?.id) return
        silence()
        if (still) { show(next, if (entrance == Entrance.Waiting) entrance else Entrance.Painted); return }
        turn = Turn(next, direction, -slide * direction, entrance)
        dragging = false
    }

    /** Where the print stands on the page, in its pixels. */
    fun stands(x: Double, y: Double, side: Double) { printX = x; printY = y; printSide = side }
    private fun across(x: Double) = (x - printX) / printSide
    private fun along(y: Double) = (y - printY) / printSide

    /** A finger down, at `x` of the page where that is known. */
    fun hold(x: Double? = null) {
        val drink = drink ?: return
        if (turn != null || !isReady(drink.id)) return
        opened = true; held = true; byHand = true; auto = false
        glass?.hold(if (printSide > 0) x?.let(::across) else null)
    }

    /** The bottle goes along with the finger. */
    fun aim(x: Double) { if (held && printSide > 0) glass?.aim(across(x)) }

    fun release() { held = false; glass?.release(); hush() }

    /** A finger that starts slowly in the drink stirs it; `speed` is in pixels a second. False where it is a swipe. */
    fun beginStir(x: Double, y: Double, speed: Double): Boolean {
        val glass = glass ?: return false
        if (turn != null || still || printSide <= 0 || !glass.holds(across(x), along(y)) || abs(speed) / printSide >= 1.1) return false
        stirring = true
        byHand = true
        return true
    }

    fun stir(x: Double, y: Double, speedX: Double, speedY: Double) {
        if (stirring) glass?.stir(across(x), along(y), speedX / printSide, speedY / printSide)
    }

    fun endStir() { stirring = false }

    /** Finishes the drink at once, for a tap where holding is not possible. */
    fun finish() {
        if (turn != null) return
        silence(); byHand = true
        glass?.full(painted = still)
        isPractised = true
        // Asked for on a glass that came full, it is still this one that was meant.
        wasFull = false
        count()
    }

    /**
     * A finger comes down on a glass in flight and stops it where it is, coming or going. False where nothing is under way.
     * It stays in the hand until [endDrag].
     */
    fun grab(): Boolean {
        val turn = turn
        // One that is out of sight cannot be caught.
        if (if (turn != null) abs(pose.x) >= BEYOND else abs(pose.x) < .02) return false
        caught = turn; this.turn = null
        dragging = true; from = pose.x; grip = -from; slide = 0.0
        return true
    }

    /** The glass follows a finger; `offset` is in page widths. */
    fun drag(offset: Double) {
        if (turn != null) return
        if (!dragging) { dragging = true; from = pose.x; grip = offset - from; slide = 0.0 }
        auto = false
        val next = offset - grip
        sway += (next - pose.x) * 3.2
        glass?.lurch((next - pose.x) * .9)
        pose.x = next
    }

    /**
     * Lets go of the glass, which keeps the finger's `speed` in page widths a second. The way to turn, 1 for the next glass
     * and -1 for the one before, or null where it only comes to its place or goes on where it was going. That is judged by
     * where the glass is, not by how far the finger went (`offset`).
     */
    fun endDrag(offset: Double = 0.0, speed: Double = 0.0): Double? {
        if (!dragging) return null
        dragging = false
        slide = speed.coerceIn(-9.0, 9.0)
        val before = caught; caught = null
        val thrown = pose.x + slide * .12
        // Thrown back from the side it is on, it is on its way home.
        if (abs(thrown) <= .2 || thrown * pose.x <= 0) return null
        // One that was arriving goes on arriving, unless it is sent back out or well past its place.
        if (before == null && abs(from) > .02 && abs(thrown) < if (from * thrown > 0) abs(from) + .04 else .3) return null
        val way = if (thrown < 0) 1.0 else -1.0
        if (before == null || before.direction != way) return way
        before.speed = -slide * way
        turn = before
        // Only a second throw asks for another one.
        return way.takeIf { -(offset + slide * .12) * way > .2 }
    }

    /** A tap on the glass. An empty one gets its ice, or a drop where it takes none, which is how a hand finds out that it pours. */
    fun nudge() {
        val glass = glass ?: return
        if (turn != null || !isReady(glass.drink.id)) return
        byHand = true
        opened = true
        if (!glass.tap() && !auto) { auto = true; until = .05 }
        if (poured > .001 && !still) sway += .35
    }

    fun light(next: PaintLight, atOnce: Boolean): Boolean {
        if (next == target && !atOnce) return false
        target = next
        if (atOnce || still) pose.light = next
        return true
    }

    /**
     * Which way the phone leans, from -1 (its left side down) to 1. The liquid sways when it is tipped and comes to rest level
     * in its glass. True when the drink has to move for it.
     */
    fun lean(gravityX: Double, gravityY: Double): Boolean {
        if (still) return false
        // Lying flat there is no down to follow.
        val upright = min(1.0, hypot(gravityX, gravityY) * 1.6)
        val next = (-gravityX * .42).coerceIn(-.13, .13) * upright
        val before = usual ?: run { usual = next; felt = next; return false }
        felt += (next - felt) * .35
        val now = before + (felt - before) * .05
        usual = now
        // A hand is never quite still; only a real tilt moves the drink.
        val tip = if (abs(felt - now) > .02) (felt - now).coerceIn(-.13, .13) else 0.0
        if (if (tip == 0.0) lean == 0.0 else abs(tip - lean) <= .012) return false
        lean = tip
        return true
    }

    /** The page is out of sight. A drink that was pouring itself goes on once it is back. */
    fun pause() { release(); usual = null; lean = 0.0 }

    fun silence() { held = false; auto = false; glass?.release(); hush() }

    private fun begin(entrance: Entrance) {
        val light = pose.light
        pose = Pose().also { it.light = light }
        slide = 0.0; dragging = false; caught = null; byHand = false; stirring = false
        val drink = drink ?: return
        val glass = glass?.takeIf { it.drink.id == drink.id } ?: PourGlass(drink, cells).also { glass = it }
        glass.isStill = still
        when (if (still && entrance != Entrance.Waiting) Entrance.Painted else entrance) {
            Entrance.Pencil, Entrance.Waiting -> glass.empty()
            Entrance.Wet -> glass.full(painted = false)
            Entrance.Flooded -> { glass.full(painted = false); pose.flood = 1.0 }
            Entrance.Painted -> glass.full(painted = true)
        }
        wasFull = glass.poured >= 1
    }

    private fun count() {
        val glass = glass ?: return
        val full = glass.poured >= 1 && !glass.isDrinking
        if (full && !wasFull && byHand) senses.filled()
        wasFull = full
    }

    private fun hush() { if (runs) { runs = false; senses.stop() } }

    /** Heard and felt, as long as it was a hand that did it. */
    private fun answer(glass: PourGlass) {
        val height = glass.drink.height(glass.poured)
        if (glass.isLanding) { if (held && !runs) { runs = true; senses.start(height) } } else if (runs && (!held || glass.pouring == null || !glass.stream.isOn)) hush()
        if (runs) senses.fill(height)
        for (cue in glass.drain()) if (byHand) when (cue) {
            PourGlass.Cue.Bottle -> if (held) senses.change()
            is PourGlass.Cue.Ice -> senses.ice(cue.strength, cue.size)
            PourGlass.Cue.Thud -> senses.arrive()
            PourGlass.Cue.Drop -> senses.drop()
            PourGlass.Cue.Land -> senses.change()
            PourGlass.Cue.Chime -> senses.finish()
        }
    }

    /** Moves everything on by `dt`. False once nothing is left to move. A late frame is taken in short steps, or its springs would run away. */
    fun step(dt: Double): Boolean {
        val drink = drink ?: return false
        if (!isReady(drink.id) && turn == null) return false
        if (dt <= 0) return true
        var moving = false
        val glass = glass
        if (turn == null && glass != null) {
            glass.isHandheld = held
            if (printSide > 0) glass.above = (printY / printSide).coerceIn(.1, 1.6)
            moving = glass.step(dt, held, auto)
            if (auto && glass.poured >= until) auto = false
            answer(glass)
            count()
            if (held && glass.isLanding) { practice += dt; if (practice > .6) isPractised = true }
        }
        var left = dt; var slides: Boolean
        do { slides = advance(min(left, STEP)); left -= STEP } while (slides && left > 1e-6)
        return moving || slides
    }

    private fun advance(dt: Double): Boolean {
        pose.time += dt
        var moving = false

        turn?.let { turn ->
            turn.speed = min(9.0, turn.speed + dt * 22)
            pose.x -= turn.direction * turn.speed * dt
            val t = min(1.0, abs(pose.x) / BEYOND)
            pose.tilt += (.10 * turn.direction * t - pose.tilt) * min(1.0, dt * 12)
            if (t >= 1) { pose.x = -BEYOND * turn.direction; turn.waited += dt }
            // The next print may still be decoding; the empty page waits for it, but not for ever.
            if (turn.waited > 1.5 && !isReady(turn.next.id)) { this.turn = null; slide = 0.0; return true }
            if (t >= 1 && isReady(turn.next.id)) {
                this.turn = null
                this.drink = turn.next
                begin(turn.entrance)
                // It comes in as fast as the last one left.
                pose.x = BEYOND * turn.direction
                slide = -turn.direction * min(5.0, turn.speed)
                sway = -.5 * turn.direction
                landing = true
            }
            return true
        }

        if (pose.flood > 0) { pose.flood = max(0.0, pose.flood - dt / .62); moving = true }
        if (!dragging && (abs(pose.x) > .0005 || abs(slide) > .0005)) {
            // Response 0.42 s, damping 0.84.
            val pull = -pose.x * 224 - slide * 25
            slide += pull * dt
            pose.x += slide * dt
            sway += pull * dt * .02
            moving = true
            if (landing && abs(pose.x) < .02) { landing = false; senses.arrive() }
        }
        if (still) { sway = 0.0; pose.tilt = 0.0 }
        val level = if (still) 0.0 else lean
        if (abs(level - pose.tilt) > .0006 || abs(sway) > .004) {
            sway += ((level - pose.tilt) * 62 - sway * 4.6) * dt
            pose.tilt = (pose.tilt + sway * dt).coerceIn(-.16, .16)
            moving = true
        }
        if (!pose.light.isNear(target)) { pose.light = pose.light.toward(target, 1 - exp(-dt * 2.4)); moving = true } else pose.light = target
        return moving
    }

    companion object {
        /** Far enough over, in page widths, for a glass to be out of sight. */
        private const val BEYOND = .96
        private const val STEP = 1 / 60.0
    }
}
