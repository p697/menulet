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
    /** Another bottle. */
    fun change() {}
    fun finish() {}
    /** The next glass has landed. */
    fun arrive() {}
    object None : PaintSenses
}

/**
 * The glass being painted: how much is poured, how wet the paper is, how the surface sways (iOS `PaintStage`, without its
 * pictures). Nothing moves on its own: [step] answers false once the paint has settled.
 */
class PaintMotion(private val senses: PaintSenses = PaintSenses.None, private val isReady: (String) -> Boolean) {
    enum class Entrance { Pencil, Wet, Painted, Flooded }

    class Pose {
        /** How far the page's own colour still covers it, after a drop from the card ran over it. */
        var flood = 0.0
        var gate = 0.0; var dry = 0.0; var tilt = 0.0; var ring = 0.0; var x = 0.0; var time = 2.0
        var streamTop = 9.0; var streamHead = -.4; var stream = 0.0; var streamColor = Pigment.white
        var light = PaintLight.noon
    }

    var drink: PaintDrink? = null; private set
    /** 0 is a pencil drawing, 1 a finished drink. */
    var poured = 0.0; private set
    /** The paint going in right now, by index. */
    var pouring: Int? = null; private set
    /** Someone has poured by hand for long enough to know how. */
    var isPractised = false; private set
    /** One glass is sliding out for the next. */
    val isTurning get() = turn != null
    /** The drink on the page, or the one on its way to it. */
    val heading: PaintDrink? get() = turn?.next ?: drink
    var pose = Pose(); private set
    /** Whether Reduce Motion is on. */
    var still = false
        set(value) { field = value; if (value) lean = 0.0 }

    private class Turn(var next: PaintDrink, val direction: Double, val dry: Double, var speed: Double) { var waited = 0.0 }

    private var target = PaintLight.noon
    private var held = false
    private var pressed = 0.0
    private var practice = 0.0
    private var auto = false
    private var until = 1.0
    private var rest = 0.0
    private var runs = false
    private var opened = false
    private var rinsing = false
    private var rinse = 0.0
    private var dragging = false
    private var grip = 0.0
    private var streamHead = -.4
    private var slide = 0.0
    private var sway = 0.0
    private var lean = 0.0
    private var felt = 0.0
    /** How the phone has been held of late. Against that the drink tips, and in a moment it lies level again. */
    private var usual: Double? = null
    /** How far the surface is asked to tip. */
    internal val leaning get() = lean
    private var turn: Turn? = null
    private var landing = false

    /** Puts a drink on the page. The one already there keeps its paint. */
    fun show(next: PaintDrink, entrance: Entrance) {
        if (drink?.id == next.id && turn == null) return
        silence()
        turn = null
        drink = next
        begin(entrance)
    }

    /** The first drink of the day pours itself, once. */
    fun pourItself() {
        if (still || opened || poured >= 1 || held) return
        opened = true; auto = true; until = 1.0
    }

    /** Slides the next glass in from `direction` (1 is from the right). A glass that was thrown leaves at that `speed`. */
    fun turn(next: PaintDrink, direction: Double, speed: Double = 0.0) {
        // Swiped again before this one is gone: the next one is another.
        turn?.let { if (it.next.id != next.id) { it.next = next; it.waited = 0.0 }; return }
        if (drink == null || next.id == drink?.id) return
        silence()
        if (still) { show(next, Entrance.Painted); return }
        turn = Turn(next, direction, pose.dry, abs(speed).coerceIn(3.2, 9.0))
        dragging = false
    }

    fun hold() {
        val drink = drink ?: return
        if (turn != null || !isReady(drink.id)) return
        opened = true; held = true; pressed = 0.0; auto = false
    }

    fun release() { held = false; hush() }

    /** Finishes the drink at once, for a tap where holding is not possible. */
    fun finish() { silence(); rinsing = false; poured = 1.0; pose.dry = 0.0; isPractised = true }

    /** The glass follows a finger; `offset` is in page widths. */
    fun drag(offset: Double) {
        if (turn != null) return
        // A finger that came down while the last glass was leaving takes hold of this one where it stands.
        if (!dragging) { dragging = true; grip = offset - pose.x }
        auto = false
        val next = offset - grip
        sway += (next - pose.x) * 3.2
        pose.x = next
    }

    fun endDrag() { dragging = false }

    /** A tap on the glass. An empty one takes a drop, which is how a hand finds out that it pours. */
    fun nudge() {
        if (still) return
        if (poured > .001) { sway += .55; pose.ring = max(pose.ring, .7); return }
        if (turn != null || auto || drink?.let { isReady(it.id) } != true) return
        auto = true; until = .05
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
    fun pause() { held = false; usual = null; lean = 0.0; hush() }

    fun silence() { held = false; auto = false; pouring = null; hush() }

    private fun begin(entrance: Entrance) {
        val light = pose.light
        pose = Pose().also { it.light = light }
        slide = 0.0; rest = 0.0; rinsing = false; pouring = null; dragging = false
        when (if (still) Entrance.Painted else entrance) {
            Entrance.Pencil -> poured = 0.0
            Entrance.Wet -> { poured = 1.0; pose.dry = 1.0 }
            Entrance.Flooded -> { poured = 1.0; pose.dry = 1.0; pose.flood = 1.0 }
            Entrance.Painted -> { poured = 1.0; pose.gate = 1.0 }
        }
    }

    private fun hush() { if (runs) { runs = false; senses.stop() } }

    /** Moves everything on by `dt`. False once nothing is left to move. A late frame is taken in short steps, or its springs would run away. */
    fun step(dt: Double): Boolean {
        var left = dt; var moving: Boolean
        do { moving = advance(min(left, STEP)); left -= STEP } while (moving && left > 1e-6)
        return moving
    }

    private fun advance(dt: Double): Boolean {
        val drink = drink ?: return false
        if (!isReady(drink.id) && turn == null) return false
        if (dt <= 0) return true
        pose.time += dt
        var moving = false

        turn?.let { turn ->
            turn.speed += dt * 14
            pose.x -= turn.direction * turn.speed * dt
            val t = min(1.0, abs(pose.x) / BEYOND)
            pose.dry = max(pose.dry, turn.dry + (1 - turn.dry) * t)
            pose.tilt += (.10 * turn.direction * t - pose.tilt) * min(1.0, dt * 12)
            if (t >= 1) { pose.x = -BEYOND * turn.direction; turn.waited += dt }
            // The next print may still be decoding; the empty page waits for it, but not for ever.
            if (turn.waited > 1.5 && !isReady(turn.next.id)) { this.turn = null; pose.dry = turn.dry; return true }
            if (t >= 1 && isReady(turn.next.id)) {
                this.turn = null
                this.drink = turn.next
                begin(Entrance.Wet)
                // It comes in as fast as the last one left.
                pose.x = BEYOND * turn.direction
                slide = -turn.direction * min(5.0, turn.speed)
                sway = -.5 * turn.direction
                landing = true
            }
            return true
        }

        if (held) {
            pressed += dt; moving = true
            // A full glass is emptied first, and only by someone who means it.
            if (poured >= 1 && !rinsing && pressed > .2) { rinsing = true; rinse = 0.0 }
        }
        if (rinsing) {
            // It goes down as if someone drank it.
            rinse = min(1.0, rinse + dt / .6)
            pose.gate = max(0.0, pose.gate - dt * 4)
            poured = 1 - rinse * rinse
            if (rinse >= 1) { rinsing = false; poured = 0.0; pose.dry = 0.0; pose.gate = 0.0 }
            moving = true
        }
        if (rest > 0) { rest -= dt; moving = true }
        if ((held || auto) && !rinsing && poured < 1 && rest <= 0) {
            pour(drink, dt); moving = true
        } else {
            if (rest <= 0) pouring = null
            if (pose.stream > 0) {
                pose.streamTop += dt * 4.6
                if (pose.streamTop > 1) { pose.stream = 0.0; pose.streamTop = 9.0 }
                moving = true
            }
            pose.ring *= exp(-dt * 1.7)
            if (pose.ring < .01) pose.ring = 0.0 else moving = true
        }
        if (poured >= 1 && !rinsing) {
            if (pose.gate < 1) { pose.gate = min(1.0, pose.gate + dt / (if (still) .3 else 1.5)); moving = true }
            if (pose.dry > 0) { pose.dry = max(0.0, pose.dry - dt / 1.5); moving = true }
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
        if (still) { sway = 0.0; pose.tilt = 0.0; pose.ring = 0.0 }
        val level = if (still) 0.0 else lean
        if (abs(level - pose.tilt) > .0006 || abs(sway) > .004) {
            sway += ((level - pose.tilt) * 62 - sway * 4.6) * dt
            pose.tilt = (pose.tilt + sway * dt).coerceIn(-.16, .16)
            moving = true
        }
        if (!pose.light.isNear(target)) { pose.light = pose.light.toward(target, 1 - exp(-dt * 2.4)); moving = true } else pose.light = target
        return moving
    }

    private fun pour(drink: PaintDrink, dt: Double) {
        if (pose.stream < .5 || pose.streamTop > -.4) { pose.streamTop = -.8; streamHead = -.4; pose.stream = 1.0 }
        streamHead = min(1.2, streamHead + dt * 4.2)
        pose.streamHead = streamHead
        val index = drink.index(poured)
        pose.streamColor = drink.paints[index].color
        if (pouring != index) { if (held) senses.change(); pouring = index; sway += .10 }
        if (streamHead > drink.level(max(poured, .0001))) {
            val start = if (index == 0) 0.0 else drink.marks[index - 1]; val end = drink.marks[index]
            // The page pours its own drink a little faster than a hand does.
            val speed = (end - start) / drink.beats[index] * (if (auto) 1.2 else 1.0)
            // The pour is heard and felt from the moment it lands.
            if (held && !runs) { runs = true; senses.start(drink.height(poured)) }
            poured = min(end, poured + dt * speed)
            pose.ring += (1 - pose.ring) * min(1.0, dt * 4)
            if (held) { practice += dt; if (practice > .6) isPractised = true }
            // One bottle is set down before the next is picked up.
            if (poured >= end - 1e-6 && poured < 1) { poured = end; rest = .16 }
        }
        if (runs) senses.fill(drink.height(poured))
        if (auto && poured >= until) auto = false
        if (poured >= 1) {
            if (held) senses.finish()
            silence()
            pose.ring = 1.0
            sway += .22
        }
    }

    companion object {
        /** Far enough over, in page widths, for a glass to be out of sight. */
        private const val BEYOND = .96
        private const val STEP = 1 / 60.0

        /** The colour takes from the moment the last drop lands, fast at first and slower as it dries. */
        fun bloom(gate: Double) = if (gate <= 0) 0.0 else .12 + .88 * (1 - (1 - gate).pow(1.8))
    }
}
