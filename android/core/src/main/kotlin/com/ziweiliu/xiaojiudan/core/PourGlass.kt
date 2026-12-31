package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/**
 * One glass being poured (iOS `PourGlass`). First the ice, then each bottle in turn, then the fruit; and last the colour comes
 * up into the finished picture. Everything seen has a cause: a cube lies where it fell, the stream breaks on it, and what it
 * knocks into is heard. It knows nothing of pages, pictures or sound, and works everything out from the time that has passed.
 */
class PourGlass(val drink: PaintDrink, cells: Int = 58) {
    /** What a hand on the glass hears and feels. */
    sealed interface Cue {
        data object Bottle : Cue
        data class Ice(val strength: Double, val size: Double) : Cue
        data object Thud : Cue
        data object Drop : Cue
        data object Land : Cue
        data object Chime : Cue
    }

    class Drop(var x: Double, var y: Double, var vx: Double, var vy: Double, val r: Double, val color: Pigment,
        /** It falls onto the drink as a dash does, or is the last of a stream; the others are thrown up by it. */
        val dash: Boolean = false, val drip: Boolean = false)

    /** Fruit on its way to the rim. `there` is 1 while it is in the picture. */
    class Fruit(val box: List<Double>) {
        var there = 0.0; var up = 0.0; var across = 0.0; var turn = 0.0; var speed = 0.0; var bounce = 0.0
        var isOn = false
        val middle get() = (box[0] + box[2]) / 2
        val low get() = box[3]
    }

    class Stream(var x: Double) {
        var isOn = false; var isEnding = false
        var top = 9.0; var head = -1.0; var speed = 0.0; var fall = 0.0; var open = 0.0
        var color = Pigment.white; var flow = PourFlow.spirit
        /** Where it runs off a cube and into the drink. */
        var hasSide = false; var sideX = 0.0; var side0 = 0.0; var side1 = 0.0
    }

    private enum class Dressing { Waiting, Falling, Done }

    val water = PourWater(drink.cut, cells)
    /** Every bottle takes a moment to be picked up. With eight of them the hand has to be quicker, or the finger tires. */
    private val hurry = (drink.paints.indices.sumOf { if (drink.flow(it).drops) 1.3 else drink.beats[it] / 1.05 + .5 } / 8).coerceIn(1.0, 1.8)
    var poured = 0.0; private set
    var pouring: Int? = null; private set
    /** 0 is a drink still being made, 1 the finished picture. */
    var gate = 0.0; private set
    /** The marks on the paper round the glass, and how wet they are. */
    var wash = 0.0; private set
    var damp = 0.0; private set
    /** 1 while anything in the glass moves on its own account; the picture waits for 0. */
    var loose = 0.0; private set
    var foam = 0.0; private set
    var fizz = 0.0; private set
    val ice = drink.ice.map { it.copy() }
    var fruit = drink.rest.fruit.map(::Fruit); private set
    val drops = ArrayList<Drop>()
    /** The surface from wall to wall, and how fast each bit of it moves. */
    val wave = DoubleArray(64)
    private val rise = DoubleArray(64)
    var stream = Stream(0.0); private set
    /** Seconds since the glass was full. */
    private var since = 0.0
    private val cues = ArrayList<Cue>()
    /** The stream is on the drink, so it is heard. */
    var isLanding = false; private set
    var isGarnishing = false; private set
    var isDrinking = false; private set
    /** Full, with the last of the fruit in its place. */
    val isDressed get() = dressing == Dressing.Done
    /** The ice is on its way into the glass, and no bottle is. */
    val isIcing get() = begun && poured < .001 && ice.isNotEmpty() && (queue.isNotEmpty() || rest > 0)

    private val queue = ArrayDeque<Int>()
    private var time = 0.0; private var begun = false; private var pressed = 0.0; private var idle = 0.0; private var rest = 0.0
    private var nextIce = 0.0; private var chained = false
    private var dressing = Dressing.Waiting; private var dash = 0.0; private var dashes = 0; private var give = 0.0
    private var want: Double? = null
    private var drunk = 0.0
    private val random = PaintRandom(drink.id.fold(11uL) { seed, c -> seed * 31uL + c.code.toULong() })
    /** Out of sight above the page, where things are dropped from. */
    var above = .5
    /** Nothing falls and nothing sways. */
    var isStill = false
    var isHandheld = false

    // The glass.

    private val rimX = drink.rest.rim[0]; private val rimY = drink.rest.rim[1]; private val rimWide = drink.rest.rim[2]
    private val brim = drink.cut.profile.first()[0] / 100
    private val brimWide = drink.cut.halfWidth(brim * 100) / 100
    private val spout = drink.cut.cx / 100 - drink.cut.profile.first()[1] / 100 * .35
    private val bottom = drink.levels.first()
    private val rowsTaken = drink.rowsTaken

    fun middle(y: Double) = drink.cut.middle(y * 100) / 100
    fun halfWidth(y: Double): Double {
        if (y >= brim) return drink.cut.halfWidth(y * 100) / 100
        val t = ((y - rimY) / max(1e-4, brim - rimY)).coerceIn(0.0, 1.0); val lip = rimWide - .012
        return lip + (brimWide - lip) * t
    }
    val level get() = drink.level(max(poured, .0001))
    private val isFull get() = poured >= 1

    private val room = object : PourIce.Room() {
        override fun middle(y: Double) = this@PourGlass.middle(y)
        override fun halfWidth(y: Double) = this@PourGlass.halfWidth(y)
        override fun sense(x: Double, y: Double) { water.flow(x, y); runX = water.runX; runY = water.runY; runTurn = water.runTurn }
    }
    private val mood = PourWater.Mood()

    init { empty() }

    /** How far what is in the glass has come round to the picture of it. */
    val finish: Double get() = if (drink.isLayered) ease(0.0, 1.0, since * .8) else drink.finish(poured)

    /** The colours of the picture take over from the evenly stirred drink. */
    private val lateness: Double get() = .95 * if (drink.isLayered) ease(.25, 1.0, drink.share(drink.paints.size - 1, poured) * .35 + since * .7) else ease(.55, 1.0, poured)

    // Asked for.

    /** A pencil drawing, with everything still to come. */
    fun empty() {
        poured = 0.0; gate = 0.0; wash = 0.0; damp = 0.0; loose = 0.0; foam = 0.0; fizz = 0.0; since = 0.0; time = 2.0
        wave.fill(0.0); rise.fill(0.0)
        drops.clear(); stream = Stream(spout); cues.clear()
        pouring = null; begun = false; pressed = 0.0; idle = 0.0; rest = 0.0; chained = false; isLanding = false; isGarnishing = false
        dressing = Dressing.Waiting; give = 0.0; want = null; isDrinking = false; drunk = 0.0; dash = 0.0; dashes = 0
        for (lump in ice) { lump.isIn = false; lump.shown = 1.0 }
        // The first one in lies at the bottom.
        queue.clear(); queue.addAll(ice.indices.sortedByDescending { ice[it].homeY })
        nextIce = 0.0
        fruit = fruit.map { Fruit(it.box) }
        water.clear()
    }

    /** Everything in its place. `painted` is the finished picture; otherwise the colour is still to come up. */
    fun full(painted: Boolean) {
        empty()
        poured = 1.0; wash = 1.0; since = 9.0; gate = if (painted) 1.0 else 0.0; damp = if (painted) 0.0 else 1.0
        queue.clear()
        for (lump in ice) lump.goHome()
        for (piece in fruit) { piece.isOn = true; piece.there = 1.0 }
        dressing = Dressing.Done
        foam = if (drink.foams) foamHeight else 0.0
        water.fill(rowsTaken, brim, bottom)
    }

    fun hold(x: Double?) { pressed = 0.0; idle = 0.0; x?.let(::aim); if (!isFull && dressing == Dressing.Waiting) begun = true }
    /** The bottle follows the finger as far as the mouth of the glass. */
    fun aim(x: Double) { want = x.coerceIn(rimX - rimWide * .72, rimX + rimWide * .45) }
    fun release() { want = null; pressed = 0.0 }
    fun drain(): List<Cue> = if (cues.isEmpty()) emptyList() else cues.toList().also { cues.clear() }

    /** A finger on the glass: an empty one gets its ice, a full one rings. False where there is nothing in it to touch. */
    fun tap(): Boolean {
        idle = 0.0
        give = 0.0
        if (isStill) return true
        if (poured < .001 && queue.isNotEmpty()) { begun = true; return true }
        if (poured <= .001 && ice.none { it.isIn }) return false
        for (lump in ice) if (lump.isIn) {
            lump.vy -= .10 + .08 * random.next()
            lump.vx += (random.next() - .5) * .16
            lump.spinZ += (random.next() - .5) * 2.4
        }
        if (poured > .001) loose = 1.0
        for (i in 0 until 64) rise[i] += sin(i / 63.0 * PI * 2) * .05
        if (ice.isNotEmpty()) cues += Cue.Ice(.35, ice[0].half)
        return true
    }

    /** A finger drawn through the drink, in sides a second. */
    fun stir(x: Double, y: Double, dx: Double, dy: Double) {
        if (poured <= .02 || isStill || isDrinking) return
        idle = 0.0
        give = 0.0
        loose = 1.0
        val level = level; val vx = dx.coerceIn(-1.6, 1.6); val vy = dy.coerceIn(-1.6, 1.6)
        water.push(x, max(y, level + .02), vx * .9, vy * .9, .035, .8)
        for (lump in ice) if (lump.isIn) {
            val k = exp(-((lump.x - x).pow(2) + (lump.y - y).pow(2)) / .012)
            lump.vx += vx * k * .22
            lump.vy += vy * k * .22
            lump.spinZ += vx * k * 5
        }
        rise[spot(x, level, 1)] -= abs(vx) * .05
        if (hypot(vx, vy) > .25 && ice.isNotEmpty() && random.next() < .10) cues += Cue.Ice(.22, ice[0].half)
    }

    /** Whether a point of the print is in the drink. */
    fun holds(x: Double, y: Double) =
        poured > .05 && !drink.isOpaque && abs(x - middle(y)) < halfWidth(y) && y > level - .05 && y < bottom + .04

    /** The whole glass is moved sideways. */
    fun lurch(v: Double) {
        if (isStill) return
        for (i in 0 until 64) rise[i] += (i / 63.0 - .5) * v
        for (lump in ice) lump.vx -= v * .25
    }

    // Time.

    /** False once nothing is left to move. */
    fun step(elapsed: Double, isDown: Boolean, auto: Boolean): Boolean {
        if (elapsed <= 0) return true
        val dt = min(elapsed, .1); val steady = min(dt, .034)
        if (isDown) press(dt)
        // A press is spent on the glass it filled: the picture comes up under the finger, and only another one drinks it.
        val held = isDown && !(isFull && !isDrinking && pressed < 0)
        // The last drops fall by themselves: nobody lets go of a glass that is one dash short.
        val wants = held || auto || begun && poured > .97 && !isFull && !isDrinking
        time += dt
        if (isDrinking) drinkUp(dt, held)
        val goes = wants && !isDrinking && dressing == Dressing.Waiting
        if (goes && !isFull) begun = true
        dropIce(dt)
        if (rest > 0) rest -= dt
        pour(dt * hurry, goes, wants)
        stream.x += ((want ?: spout) - stream.x) * min(1.0, dt * 9)
        froth(dt)
        dress(dt)
        colour(dt)
        val level = level; val done = isFull && !isDrinking
        moveIce(steady, level, held)
        ripple(steady)
        fly(steady, level)
        val busy = wants || stream.isOn || isDrinking || dressing == Dressing.Falling || dressing == Dressing.Done && gate < 1 || begun && queue.isNotEmpty() || drops.isNotEmpty() || rest > 0
        idle = if (busy) 0.0 else idle + dt
        val calm = calm
        if (poured > .0005 && (!done || loose > 0 || gate < 1)) {
            val floats = drink.float(poured); val late = lateness / .95
            mood.target = depth(drink.mixture(max(poured, .002)))
            mood.isLayered = drink.isLayered && drink.marks.size > 1 && poured > drink.marks[drink.marks.size - 2] || floats != null
            mood.toward = lateness
            mood.floatRow = floats?.first ?: 0.0
            mood.floatColour = floats?.let { takes(it.second, .92) }
            mood.settle = if (mood.isLayered) .05 + late * .9 else if (pouring != null) .22 + .5 * late * late else .75 + if (done) .5 else 0.0
            mood.rows = rowsTaken
            mood.damp = .55 + calm * 3
            mood.top = brim
            mood.floor = bottom
            water.step(steady, level, mood)
        }
        // The picture comes back over what moved, once it lies still again.
        if (loose > 0 && done && gate > .3 && (idle > 3.5 || water.energy < .06 && ice.all { it.astray < if (gate >= .99) .007 else .012 })) loose = max(0.0, loose - dt * .9)
        var high = 0.0; var fast = 0.0
        for (i in 0 until 64) { high = max(high, abs(wave[i])); fast = max(fast, abs(rise[i])) }
        val surface = high > .0004 || fast > .006
        if (done && gate >= 1 && dressing == Dressing.Done)
            return held || loose > 0 || surface && idle < 3 || damp > .002 || abs(foam - if (drink.foams) foamHeight else 0.0) > .0005
        val moves = surface || water.energy > .010 && poured > 0 || ice.any { it.isIn && (it.speed > .004 || it.spin > .06) }
        return busy || idle < .6 || moves && idle < 4
    }

    private val calm get() = ((idle - 1).coerceAtLeast(0.0) / 2).coerceAtMost(1.0)

    /** A full glass is emptied first, and only by someone who means it. */
    private fun press(dt: Double) {
        if (isDrinking) return
        pressed = if (isFull && dressing == Dressing.Done && gate > .9) pressed + dt else -99.0
        if (pressed <= .2) return
        isDrinking = true
        loose = 1.0
        drunk = 0.0
    }

    /** It goes down as if someone drank it. The ice stays. */
    private fun drinkUp(dt: Double, held: Boolean) {
        loose = 1.0
        gate = max(0.0, gate - dt * 3.2)
        wash = max(0.0, wash - dt * 1.4)
        if (gate < .3) for (piece in fruit) piece.isOn = false
        if (gate > 0) return
        drunk = min(1.0, drunk + dt / .8)
        poured = max(0.0, 1 - drunk * drunk * (3 - 2 * drunk))
        if (drunk < 1) return
        poured = 0.0
        isDrinking = false
        dressing = Dressing.Waiting
        since = 0.0
        rest = .25
        foam = 0.0
        fizz = 0.0
        chained = false
        begun = held
        water.clear()
        // What fell in is still there for the next one.
        for (lump in ice) lump.sunk = 0.0
    }

    /** The ice comes first, one lump after another. */
    private fun dropIce(dt: Double) {
        if (!begun || queue.isEmpty() || isDrinking) return
        if (isStill) {
            for (i in queue) { ice[i].goHome(); ice[i].shown = 0.0 }
            queue.clear()
            return
        }
        nextIce -= dt
        if (nextIce > 0) return
        val crushed = ice.size > 7; val alone = ice.size == 1
        // Crushed ice comes by the scoop.
        repeat(if (crushed) 2 else 1) {
            val lump = ice[queue.firstOrNull() ?: return@repeat]; val wide = max(0.0, halfWidth(rimY) - lump.half * 1.5)
            // Never two in one place: where there is no room yet, the next one waits for the last to fall.
            var found = false
            for (attempt in 0 until 6) {
                val angle = random.next() * 6.28
                val x = middle(rimY) + if (alone) .012 else cos(angle) * wide * .8
                val y = -above * .6 - .12 - if (crushed) random.next() * .08 else 0.0
                val z = if (alone) -.01 else sin(angle) * wide * .8
                if (ice.any { it.isIn && sqrt((it.x - x).pow(2) + (it.y - y).pow(2) + (it.z - z).pow(2)) < (it.half + lump.half) * 1.35 }) continue
                lump.x = x; lump.y = y; lump.z = z
                found = true
                break
            }
            if (!found) return
            queue.removeFirst()
            lump.isIn = true
            lump.vx = 0.0; lump.vy = 1.1; lump.vz = 0.0
            lump.turn(if (alone) Turn(.05, .36, -.05, .93) else Turn(random.next() - .5, random.next() - .5, random.next() - .5, random.next() - .5))
            fun any() = random.next() * 8 - 4
            lump.spinX = if (alone) .5 else any(); lump.spinY = if (alone) .5 else any(); lump.spinZ = if (alone) -.3 else any()
            nextIce = if (alone) .1 else if (crushed) .055 else .12 + lump.half * 1.6 + .05 * random.next()
        }
        if (queue.isEmpty()) rest = if (alone) .62 else if (crushed) .42 else .50
    }

    // The bottle.

    private var hitY = 0.0
    private var hitIce: PourIce? = null

    /** Where the stream lands: on the drink, or on a cube that stands in its way. */
    private fun landing(level: Double) {
        hitY = level; hitIce = null
        for (lump in ice) {
            if (!lump.isIn || lump.vy >= .5) continue
            val dx = (stream.x - lump.x) / (lump.reach * .96)
            if (abs(dx) >= 1) continue
            val top = lump.y - lump.reach * .86 * sqrt(1 - dx * dx)
            if (top < hitY - .012) { hitY = top; hitIce = lump }
        }
    }

    private fun pour(dt: Double, goes: Boolean, wants: Boolean) {
        isLanding = false
        val level = level
        var isPouring = false
        if (goes && !isFull && queue.isEmpty() && rest <= 0 && !stream.isEnding) {
            val index = drink.index(poured); val paint = drink.paints[index]; val flow = drink.flow(index)
            if (pouring != index) { pouring = index; cues += Cue.Bottle; dash = 0.0; dashes = 0 }
            val start = if (index == 0) 0.0 else drink.marks[index - 1]; val end = drink.marks[index]
            if (flow.drops) {
                // Three drops from the neck of a small bottle.
                dash += dt
                while (dashes < 3 && dash > dashes * .26) {
                    drops += Drop(stream.x + (dashes - 1) * .02, -.35, 0.0, .9, .0062, paint.color, dash = true)
                    dashes++
                }
                poured = min(end - 1e-5, max(poured, start + (end - start) * ((dash - .3) / .85).coerceIn(0.0, 1.0)))
                if (dash > 1.2) { poured = end; rest = .04; dash = 0.0; dashes = 0 }
            } else {
                isPouring = true
                if (!stream.isOn) stream = Stream(stream.x).apply { isOn = true; top = -1.1; head = -max(.2, above); speed = 2.2; open = if (index > 0 && chained) .55 else 0.0 }
                stream.color = paint.color
                stream.flow = flow
                chained = true
                // A bottle just tipped lets out a thread; held, it opens up.
                stream.open = min(1.0, stream.open + dt * 1.9)
                landing(level)
                stream.speed += dt * 5
                stream.head = min(hitY, stream.head + stream.speed * dt)
                if (stream.head >= hitY - .001) {
                    stream.head = hitY
                    isLanding = true
                    // The page pours its own drink a little faster than a hand does.
                    val pace = (end - start) / drink.beats[index] * (if (want == null && !isHandheld) 1.2 else 1.0) * (.5 + .62 * stream.open)
                    poured = min(end, poured + pace * dt)
                    if (poured >= end - 1e-6 && !isFull) { poured = end; rest = .06 }
                    land(paint.color, flow, dt, 1.0)
                }
            }
        } else if (pouring != null && rest <= 0 && (!goes || isFull)) pouring = null
        if (isPouring || !stream.isOn) { stream.isEnding = false; if (!stream.isOn) stream.hasSide = false; return }
        // The bottle is set upright: the tail follows down and breaks into drops.
        if (!stream.isEnding) {
            stream.isEnding = true
            stream.fall = if (wants) 2.0 else 1.0
            if (!wants) chained = false
            stream.top = max(stream.top, -.5)
            if (!isStill) for (i in 0 until 2) drops += Drop(stream.x, stream.top - .05 - .07 * i, 0.0, .8, .0036 - .0008 * i, stream.color, drip = true)
        }
        stream.fall += dt * 5.5
        stream.top += stream.fall * dt
        landing(level)
        stream.head = max(stream.head, min(hitY, stream.head + 3 * dt))
        if (stream.head >= hitY - .002) { stream.head = hitY; if (stream.top < hitY - .08) land(stream.color, stream.flow, dt, .5) }
        if (stream.top > stream.head) stream = Stream(stream.x)
    }

    /** Pushes the water, lets its colour in, and makes a small mess. */
    private fun land(color: Pigment, flow: PourFlow, dt: Double, part: Double) {
        val on = hitIce; val level = level; val takes = takes(color, .88); val x = on?.let(::edge) ?: stream.x
        val force = (if (on == null) 1.0 else .45) * stream.open * part; val deep = bottom - level; val down = min(deep * .55, .07)
        stream.hasSide = on != null
        if (on != null) { stream.sideX = x; stream.side0 = hitY; stream.side1 = max(level, hitY + .01) }
        // The steps of the clock are not all as long.
        val k = min(2.0, dt * 60)
        if (deep > .004) {
            val floats = flow === PourFlow.float; val gentle = if (floats) .12 else 1.0
            water.push(x + sin(time * 9) * .004, level + down * .35 * gentle, sin(time * 5.3) * .12 * force, (.62 + .5 * flow.force) * force * gentle, .013 + .4 * flow.width, min(1.0, .55 * k))
            water.stain(x, level + .006, takes, flow.weight, .010 + flow.width * if (floats) 6.0 else 1.1, .55 * force * k)
            if (!floats) water.stain(x + sin(time * 7) * .004, level + down * .45, takes, flow.weight, .009 + flow.width, .34 * force * k)
            if (flow.fizzes) water.push(middle(level) + sin(time * 2.7) * .09, level + deep * .6, 0.0, -.22, .04, .10 * k)
        } else water.stain(x, level + .004, takes, 0.0, .06, min(1.0, .6 * k))
        loose = 1.0
        if (isStill) return
        rise[spot(x, level, 2)] += (.10 + .20 * random.next()) * force * flow.force * dt * 3
        if (random.next() < dt * 7 * force * flow.force * if (deep < .03) 1.6 else 1.0) splash(x, level, 1, color, .45)
        if (on != null) {
            on.vy += .10 * dt * force
            on.spinZ += (stream.x - on.x) * dt * 20
        } else for (lump in ice) if (lump.isIn && abs(lump.x - x) < lump.reach + .02 && lump.y > level - lump.reach) {
            val way = if (lump.x < x) -1.0 else 1.0
            lump.vx += way * dt * .35 * force
            lump.spinZ += way * dt * 2.2 * force
        }
    }

    /** The side of a cube the stream runs down. */
    private fun edge(lump: PourIce): Double {
        val level = level; val m = middle(level); val h = halfWidth(level)
        return min(m + h * .9, max(m - h * .9, lump.x + (if (stream.x < lump.x) -1 else 1) * lump.reach * 1.02))
    }

    private fun spot(x: Double, level: Double, margin: Int) = (((x - middle(level)) / halfWidth(level) * .5 + .5) * 63).toInt().coerceIn(margin, 63 - margin)

    private fun splash(x: Double, y: Double, count: Int, color: Pigment, k: Double) = repeat(count) {
        if (drops.size < 15) drops += Drop(x, y - .004, (random.next() - .5) * .34 * k * 1.6, -(.30 + .42 * random.next()) * sqrt(k) * 1.05, .0016 + .0026 * random.next(), color)
    }

    private fun knock(x: Double, k: Double) {
        val n = spot(x, level, 3)
        for (i in -3..3) rise[n + i] += k * exp(-i * i / 5.0)
    }

    // What moves by itself.

    private val foamHeight get() = min(.040, halfWidth(brim) * .30)

    private fun froth(dt: Double) {
        val head = if (drink.foams && !isDrinking) foamHeight * ease(.42, .97, poured) else 0.0
        foam += (head - foam) * min(1.0, dt * 3)
        if (!drink.bubbles) return
        val most = if (pouring?.let { drink.flow(it).fizzes } == true) 1.5 else if (isFull) .38 else 0.0
        fizz += (most - fizz) * min(1.0, dt * if (most > fizz) 2.4 else .35)
    }

    /** The last touch. */
    private fun dress(dt: Double) {
        if (isFull && dressing == Dressing.Waiting && !stream.isOn && drops.none { it.dash }) {
            dressing = Dressing.Falling
            isGarnishing = fruit.isNotEmpty()
            since = 0.0
            pouring = null
            begun = false
        }
        if (dressing == Dressing.Waiting) { fadeFruit(dt); return }
        if (!isDrinking) since += dt
        if (dressing == Dressing.Falling) fruit.forEachIndexed { i, piece ->
            if (piece.isOn || since <= .28 + i * .34) return@forEachIndexed
            piece.isOn = true
            piece.there = if (isStill) 0.0 else 1.0
            if (isStill) return@forEachIndexed
            piece.up = -max(.5, above + piece.low * .6)
            piece.speed = .6
            piece.turn = if (i % 2 == 0) .45 else -.55
            piece.across = if (i % 2 == 0) 0.0 else .10
        }
        fadeFruit(dt)
        if (dressing == Dressing.Falling && fruit.all { it.isOn && it.up >= -.004 && it.there >= 1 } && since > if (fruit.isEmpty()) .10 else 0.0) {
            dressing = Dressing.Done
            isGarnishing = false
            if (fruit.isEmpty()) cues += Cue.Chime
        }
        if (dressing == Dressing.Done && !isDrinking && gate < 1) gate = min(1.0, gate + dt / if (isStill) .4 else 1.7)
    }

    /** 0–1: how far a piece still has to fall, for its turn and its drift. */
    fun height(piece: Fruit) = (-piece.up / .62).coerceIn(0.0, 1.0)
    /** The angle a piece is held at, in radians. */
    fun angle(piece: Fruit) = if (piece.up < 0) piece.turn * height(piece) else sin(time * 26) * piece.bounce * .35

    private fun fadeFruit(dt: Double) = fruit.forEachIndexed { i, piece ->
        if (piece.isOn) {
            if (piece.there < 1) piece.there = min(1.0, piece.there + dt * 3.2)
            if (piece.up < 0) {
                piece.speed += dt * 4.6
                piece.up = min(0.0, piece.up + piece.speed * dt)
                if (piece.up < 0) return@forEachIndexed
                val x = piece.middle
                knock(x, .05)
                splash(x.coerceIn(rimX - rimWide * .6, rimX + rimWide * .6), level, 3, drink.signature, .5)
                for (lump in ice) if (lump.isIn) lump.vy += .05 * exp(-(lump.x - x).pow(2) / .01)
                loose = 1.0
                piece.bounce = .16
                cues += if (i == fruit.size - 1) Cue.Chime else Cue.Drop
                cues += Cue.Land
            } else if (piece.bounce > 0) {
                piece.bounce *= exp(-dt * 7)
                if (piece.bounce < .004) piece.bounce = 0.0
            }
        } else if (piece.there > 0) {
            piece.there = max(0.0, piece.there - dt * 3.2)
            piece.up = if (piece.there > 0) -(1 - piece.there) * .10 else 0.0
        }
    }

    /** The marks round the glass spread with what has gone in, and dry with the picture. */
    private fun colour(dt: Double) {
        val to = if (isDrinking) wash else if (dressing == Dressing.Done) 1.0 else poured
        wash += (to - wash) * min(1.0, dt * 2.2)
        val wet = if (gate > .15 || poured < .002) 0.0 else 1.0
        damp += (wet - damp) * min(1.0, dt * if (wet > 0) 3.0 else 1.6)
        if (damp < .002) damp = 0.0
    }

    private fun moveIce(dt: Double, level: Double, held: Boolean) {
        for (lump in ice) if (lump.isIn && lump.shown < 1) lump.shown = min(1.0, lump.shown + dt * 4)
        if (isStill || ice.none { it.isIn }) return
        val done = isFull && !isDrinking
        // The finished picture is not disturbed by what lies under it.
        if (done && gate >= 1 && loose <= 0) return
        val home = if (isDrinking) 0.0 else if (done) (if (dressing == Dressing.Done) 1.0 else .8) else ease(.62, 1.0, poured) * .45; val end = drink.cut.profile.last()
        give = if (done && dressing == Dressing.Done && !held && water.energy < .06) min(1.0, give + dt * .7) else 0.0
        room.rim = rimY; room.floor = end[0] / 100 + end[3] * end[1] / 100 * .25; room.level = level
        room.isWet = poured > .001; room.isDone = done
        room.home = if (done && held) home * .5 else home; room.give = give; room.calm = calm
        PourIce.step(ice, dt, room)
        for (lump in ice) {
            if (!lump.isIn) continue
            if (lump.bump > .10 && time - lump.heard > .07) {
                lump.heard = time
                cues += Cue.Ice((lump.bump * .8).coerceIn(.05, .9), lump.half)
                if (lump.bump > .5 && ice.size == 1 && poured < .001) cues += Cue.Thud
            }
            if (poured <= .001) continue
            if (lump.sunk > 0 && lump.sunk < 1 && abs(lump.vy) > .05) knock(lump.x, lump.vy * dt * .6)
            if (lump.sunk > .2 && (poured < .999 || loose > .5)) water.push(lump.x, max(lump.y, level + .01), lump.vx, lump.vy, lump.reach * .5, if (poured < .999) .35 else .2)
        }
    }

    private fun ripple(dt: Double) {
        if (isStill) return
        val h = dt / 4; val slow = exp(-h * (3.4 + calm * 6))
        repeat(4) {
            for (i in 0 until 64) rise[i] += ((wave[max(0, i - 1)] + wave[min(63, i + 1)] - 2 * wave[i]) * 1500 - wave[i] * 16) * h
            var mean = 0.0
            for (i in 0 until 64) { rise[i] *= slow; wave[i] += rise[i] * h; mean += wave[i] / 64 }
            for (i in 0 until 64) wave[i] = (wave[i] - mean).coerceIn(-.02, .02)
        }
    }

    private fun fly(dt: Double, level: Double) {
        for (i in drops.indices.reversed()) {
            val drop = drops[i]; val falls = drop.dash || drop.drip
            drop.vy += dt * 2.9
            drop.x += drop.vx * dt
            drop.y += drop.vy * dt
            if (falls) landing(level)
            if (drop.vy > 0 && drop.y > (if (falls) hitY else level) && abs(drop.x - middle(level)) < halfWidth(level) * .96) {
                if (poured > .001 || drop.dash) {
                    if (!isStill) knock(drop.x, if (drop.dash) .035 else .008)
                    if (falls) {
                        water.stain(drop.x, level + .012, takes(drop.color), if (drop.dash) .9 else .1, if (drop.dash) .016 else .008, .9)
                        water.push(drop.x, level + .02, 0.0, .35, .014, .7)
                        loose = 1.0
                    }
                }
                if (drop.dash) cues += Cue.Drop
                drops.removeAt(i)
                continue
            }
            // Thrown up inside the glass, it stays inside.
            if (!falls && abs(drop.x - middle(drop.y)) > halfWidth(drop.y) - .006) drop.vx *= -.3
            if (drop.y > 1.1) drops.removeAt(i)
        }
    }

    companion object {
        /** What a colour takes from white light. */
        internal fun depth(c: Pigment, by: Double = 1.0) = doubleArrayOf(-ln(max(c.r, .02)) * by, -ln(max(c.g, .02)) * by, -ln(max(c.b, .02)) * by)

        /** The same of a paint. Thinned, a black coffee is not grey but the warm brown it was all along. */
        internal fun takes(c: Pigment, by: Double = 1.0): DoubleArray {
            val (r, g, b) = depth(c); val mean = (r + g + b) / 3
            val grey = (1 - (max(r, max(g, b)) - min(r, min(g, b))) / max(mean, .01) / .9).coerceIn(0.0, 1.0) * ((mean - .7) / .9).coerceIn(0.0, 1.0)
            return doubleArrayOf(r * (1 - .42 * grey) * by, g * (1 + .04 * grey) * by, b * (1 + .38 * grey) * by)
        }

        internal fun ease(a: Double, b: Double, x: Double): Double { val t = ((x - a) / (b - a)).coerceIn(0.0, 1.0); return t * t * (3 - 2 * t) }
    }
}
