package com.ziweiliu.xiaojiudan.core

import kotlin.math.*

/** A turn in space, kept at unit length. */
class Turn(x: Double, y: Double, z: Double, w: Double) {
    val x: Double; val y: Double; val z: Double; val w: Double

    init {
        val long = sqrt(x * x + y * y + z * z + w * w).coerceAtLeast(1e-12)
        this.x = x / long; this.y = y / long; this.z = z / long; this.w = w / long
    }

    /** First `other`, then this. */
    operator fun times(other: Turn) = Turn(
        w * other.x + other.w * x + y * other.z - z * other.y,
        w * other.y + other.w * y + z * other.x - x * other.z,
        w * other.z + other.w * z + x * other.y - y * other.x,
        w * other.w - x * other.x - y * other.y - z * other.z)

    fun dot(other: Turn) = x * other.x + y * other.y + z * other.z + w * other.w

    /** Where each axis points after it, one column after another. */
    fun columns(out: DoubleArray) {
        out[0] = 1 - 2 * (y * y + z * z); out[1] = 2 * (x * y + z * w); out[2] = 2 * (x * z - y * w)
        out[3] = 2 * (x * y - z * w); out[4] = 1 - 2 * (x * x + z * z); out[5] = 2 * (y * z + x * w)
        out[6] = 2 * (x * z + y * w); out[7] = 2 * (y * z - x * w); out[8] = 1 - 2 * (x * x + y * y)
    }

    companion object { val none = Turn(0.0, 0.0, 0.0, 1.0) }
}

/**
 * One lump of ice (iOS `PourIce`): a rounded cube that tumbles, slides, leans on its neighbours and floats. Lengths are in
 * sides of the print, down is positive, and z comes toward the reader. Its numbers are plain fields: a glass of crushed ice
 * asks for them some hundred thousand times a second.
 */
class PourIce(
    /** Half its edge, and how round the edge is. */
    val half: Double, val round: Double,
    /** 0 is a clean cube, 1 a crushed lump. */
    val rough: Double,
    /** Where it lies in the finished picture. */
    var homeX: Double, var homeY: Double, var homeZ: Double, val homeTurn: Turn, private val index: Int,
) {
    val seed = 1.7 + index * 2.31
    var x = homeX; var y = homeY; var z = homeZ
    var vx = 0.0; var vy = 0.0; var vz = 0.0
    var turn: Turn = homeTurn; private set
    var spinX = 0.0; var spinY = 0.0; var spinZ = 0.0
    var isIn = false
    /** How much of it is there. Only a glass that may not move lets its ice fade in. */
    var shown = 1.0
    /** How much of it is under the surface. */
    var sunk = 0.0
    /** The hardest knock it took in this step, and when it was last heard. */
    var bump = 0.0; var heard = -1.0

    /** Its three axes, one after another. */
    val axes = DoubleArray(9)
    private val was = DoubleArray(9)
    private var fromX = 0.0; private var fromY = 0.0; private var fromZ = 0.0
    private var fromTurn = Turn.none
    private var landing = 0.0; private var pace = 0.0; private var before = 0.0
    /** A cube turned by a quarter is the same cube: it goes home by the shortest of these. A ball has no sides to line up. */
    private val homes = if (round < half) twins.map { homeTurn * it } else listOf(homeTurn)

    init { homeTurn.columns(axes) }

    /** How wide it stands in the stream. */
    val reach get() = half * 1.12
    val speed get() = sqrt(vx * vx + vy * vy + vz * vz)
    val spin get() = sqrt(spinX * spinX + spinY * spinY + spinZ * spinZ)
    /** How far it is from its place in the picture, turning counted a little. */
    val astray get() = abs(x - homeX) + abs(y - homeY) + spin * .02

    fun copy() = PourIce(half, round, rough, homeX, homeY, homeZ, homeTurn, index)
    fun turn(to: Turn) { turn = to; to.columns(axes) }

    /** Lies where the picture has it. */
    fun goHome() {
        isIn = true; x = homeX; y = homeY; z = homeZ; turn(homeTurn)
        vx = 0.0; vy = 0.0; vz = 0.0; spinX = 0.0; spinY = 0.0; spinZ = 0.0
    }

    /** What the ice stands in for this moment. */
    abstract class Room {
        var rim = 0.0; var floor = 1.0; var level = 1.0
        var isWet = false; var isDone = false
        /** 0–1: how strongly each lump is drawn to its place in the picture, and how far it may pass through the others for it. */
        var home = 0.0; var give = 0.0
        /** Dies down when nobody has touched the glass for a while. */
        var calm = 0.0
        /** The way the drink runs where [sense] was last asked, and how it turns there. */
        var runX = 0.0; var runY = 0.0; var runTurn = 0.0
        abstract fun middle(y: Double): Double
        abstract fun halfWidth(y: Double): Double
        abstract fun sense(x: Double, y: Double)
    }

    private fun turnBy(bx: Double, by: Double, bz: Double) { turn(Turn(bx / 2, by / 2, bz / 2, 1.0) * turn) }

    private fun push(rx: Double, ry: Double, rz: Double, nx: Double, ny: Double, nz: Double, d: Double): Double {
        val tx = ry * nz - rz * ny; val ty = rz * nx - rx * nz; val tz = rx * ny - ry * nx
        val inertia = half * half * (2.0 / 3); val amount = d / (1 + (tx * tx + ty * ty + tz * tz) / inertia)
        x += nx * amount; y += ny * amount; z += nz * amount
        val k = amount / inertia
        turnBy(tx * k, ty * k, tz * k)
        return amount
    }

    private fun rub(rx: Double, ry: Double, rz: Double, nx: Double, ny: Double, nz: Double, pressed: Double, grip: Double) {
        val m = axes; val o = was
        val lx = m[0] * rx + m[1] * ry + m[2] * rz; val ly = m[3] * rx + m[4] * ry + m[5] * rz; val lz = m[6] * rx + m[7] * ry + m[8] * rz
        val wx = x + rx - fromX - (o[0] * lx + o[3] * ly + o[6] * lz)
        val wy = y + ry - fromY - (o[1] * lx + o[4] * ly + o[7] * lz)
        val wz = z + rz - fromZ - (o[2] * lx + o[5] * ly + o[8] * lz)
        val along = wx * nx + wy * ny + wz * nz
        val sx = wx - nx * along; val sy = wy - ny * along; val sz = wz - nz * along; val far = sqrt(sx * sx + sy * sy + sz * sz)
        if (far > 1e-7) push(rx, ry, rz, -sx / far, -sy / far, -sz / far, min(far, grip * pressed))
    }

    /** Falls, floats, and is drawn home. */
    private fun drift(h: Double, room: Room) {
        var wet = 0.0; var liftX = 0.0; var liftZ = 0.0
        val m = axes
        if (room.isWet) for (c in 0 until 8) {
            val a = points[c * 3] * half * .8; val b = points[c * 3 + 1] * half * .8; val d = points[c * 3 + 2] * half * .8
            val rx = m[0] * a + m[3] * b + m[6] * d; val ry = m[1] * a + m[4] * b + m[7] * d; val rz = m[2] * a + m[5] * b + m[8] * d
            val under = ((y + ry - room.level) / (half * .5) + .5).coerceIn(0.0, 1.0) / 8
            wet += under
            val up = -3.6 / .9 * under
            liftX -= rz * up; liftZ += rx * up
        }
        sunk = wet
        var pullX = 0.0; var pullY = 3.6 * (1 - wet / .9); var pullZ = 0.0
        val inertia = half * half * (2.0 / 3)
        spinX += liftX * (h / inertia); spinZ += liftZ * (h / inertia)
        if (room.home > 0) {
            val g = room.home * if (room.isDone) 70 else 14
            pullX = (homeX - x) * g
            pullZ = (homeZ - z) * g
            pullY += ((homeY - y) * g - pullY) * if (room.isDone) 1.0 else room.home
            var best = homes[0]; var near = -1.0
            for (i in homes.indices) { val d = abs(homes[i].dot(turn)); if (d > near) { near = d; best = homes[i] } }
            // The turn that leads from here to there.
            val q = turn; val k = (if (best.dot(q) < 0) -2 else 2) * g * h
            spinX += (best.x * q.w - best.w * q.x - best.y * q.z + best.z * q.y) * k
            spinY += (best.y * q.w - best.w * q.y - best.z * q.x + best.x * q.z) * k
            spinZ += (best.z * q.w - best.w * q.z - best.x * q.y + best.y * q.x) * k
        }
        if (wet > .1) {
            room.sense(x, y)
            vx += (room.runX - vx) * min(1.0, h * 2)
            vy += (room.runY * .5 - vy) * min(1.0, h * 1.1)
            spinZ += room.runTurn * h * 5
        }
        val held = if (room.isDone) 9 * room.home else 0.0; val still = room.calm * 6
        val drag = exp(-(held + .15 + 4.05 * wet + still) * h)
        vx = (vx + pullX * h) * drag; vy = (vy + pullY * h) * drag; vz = (vz + pullZ * h) * drag
        val turning = spin; val limit = 15 - 11 * wet
        val slow = exp(-(.5 + 2.9 * wet + held + still) * h) * if (turning > limit) limit / turning else 1.0
        spinX *= slow; spinY *= slow; spinZ *= slow
        fromX = x; fromY = y; fromZ = z; fromTurn = turn
        axes.copyInto(was)
        pace = speed
        before = vy
        x += vx * h; y += vy * h; z += vz * h
        turnBy(spinX * h, spinY * h, spinZ * h)
    }

    /** Stays inside the wall and on the floor. */
    private fun lean(room: Room, loose: Double) {
        val reach = half - round; val isCube = reach > 1e-6; val m = axes
        for (c in 0 until if (isCube) 8 else 1) {
            val a = if (isCube) points[c * 3] * reach else 0.0; val b = if (isCube) points[c * 3 + 1] * reach else 0.0; val d = if (isCube) points[c * 3 + 2] * reach else 0.0
            var rx = m[0] * a + m[3] * b + m[6] * d; var ry = m[1] * a + m[4] * b + m[7] * d; var rz = m[2] * a + m[5] * b + m[8] * d
            val row = y + ry
            // What is dropped in comes down over the mouth of the glass and never beside it, so the wall goes on above the rim.
            val ax = x + rx - room.middle(row); val az = z + rz; val far = sqrt(ax * ax + az * az); val most = max(.002, room.halfWidth(row) - round)
            if (far > most && far > 1e-6) {
                val slope = if (row > room.rim) (room.halfWidth(row + .004) - room.halfWidth(row - .004)) / .008 else 0.0; val long = sqrt(1 + slope * slope)
                val nx = -ax / far / long; val ny = slope / long; val nz = -az / far / long
                bump = max(bump, -(vx * nx + vy * ny + vz * nz))
                val pressed = push(rx, ry, rz, nx, ny, nz, (far - most) / long * (if (room.isDone) .5 else 1.0) * loose)
                rub(rx, ry, rz, nx, ny, nz, pressed, .10)
            }
            rx = m[0] * a + m[3] * b + m[6] * d; ry = m[1] * a + m[4] * b + m[7] * d; rz = m[2] * a + m[5] * b + m[8] * d
            val over = y + ry + round - room.floor
            if (over > 0 && !(room.isDone && room.home > .6)) {
                bump = max(bump, vy)
                val pressed = push(rx, ry, rz, 0.0, -1.0, 0.0, over)
                rub(rx, ry, rz, 0.0, -1.0, 0.0, pressed, .28)
                landing = vy
            }
        }
    }

    private fun settle(h: Double) {
        vx = (x - fromX) / h; vy = (y - fromY) / h; vz = (z - fromZ) / h
        // Lumps pressed into each other part at a walk: being set free is not a throw.
        val fast = speed; val most = max(pace, .9)
        if (fast > most) {
            val k = most / fast
            vx *= k; vy *= k; vz *= k
            x = fromX + vx * h; y = fromY + vy * h; z = fromZ + vz * h
        }
        vy = max(vy, min(-.55, before))
        if (landing > .35 && vy > -.05) vy -= landing * .16
        landing = 0.0
        val a = turn; val b = fromTurn; val k = (if (a.dot(b) < 0) -2 else 2) / h
        spinX = (a.x * b.w - a.w * b.x - a.y * b.z + a.z * b.y) * k
        spinY = (a.y * b.w - a.w * b.y - a.z * b.x + a.x * b.z) * k
        spinZ = (a.z * b.w - a.w * b.z - a.x * b.y + a.y * b.x) * k
    }

    companion object {
        /** The corners of a cube, then the middles of its edges. */
        private val points: DoubleArray = buildList {
            val two = listOf(-1.0, 1.0)
            for (a in two) for (b in two) for (c in two) { add(a); add(b); add(c) }
            for (a in two) for (b in two) { addAll(listOf(a, b, 0.0)); addAll(listOf(a, 0.0, b)); addAll(listOf(0.0, a, b)) }
        }.toDoubleArray()

        private val twins: List<Turn> = run {
            val s = sqrt(.5); val quarters = listOf(Turn(s, 0.0, 0.0, s), Turn(0.0, s, 0.0, s))
            val all = mutableListOf(Turn.none); var next = 0
            while (next < all.size && all.size < 24) {
                for (quarter in quarters) { val turned = all[next] * quarter; if (all.none { abs(it.dot(turned)) > .99 }) all += turned }
                next++
            }
            all
        }

        /** Lumps drawn over one another in the picture stand one behind the other in the glass. */
        internal fun arrange(ice: List<PourIce>, tilt: Double, room: (Double) -> Double) {
            ice.forEachIndexed { i, lump -> lump.homeZ = if (ice.size > 1) (if (i % 2 == 0) .35 else -.35) * lump.half else 0.0 }
            repeat(60) {
                for (i in ice.indices) for (j in i + 1 until ice.size) {
                    val a = ice[i]; val b = ice[j]
                    val dx = b.homeX - a.homeX; val dy = b.homeY - a.homeY; val dz = b.homeZ - a.homeZ
                    val far = sqrt(dx * dx + dy * dy + dz * dz); val near = (a.half + b.half) * 1.05
                    if (far < near) {
                        val step = (if (dz < 0) -1.0 else 1.0) * (near - far) * .3
                        a.homeZ -= step
                        b.homeZ += step
                    }
                    for (lump in arrayOf(a, b)) { val most = max(0.0, room(lump.homeY) - lump.half * 1.15); lump.homeZ = min(most, max(-most, lump.homeZ)) }
                }
            }
            // Seen from a little above, what stands nearer is drawn lower.
            for (lump in ice) { lump.homeY -= lump.homeZ * tilt; lump.x = lump.homeX; lump.y = lump.homeY; lump.z = lump.homeZ }
        }

        fun step(ice: List<PourIce>, dt: Double, room: Room) {
            val live = ice.count { it.isIn }
            if (live == 0 || dt <= 0) return
            val steps = if (live > 7) 4 else 8; val h = dt / steps
            for (lump in ice) lump.bump = 0.0
            repeat(steps) {
                for (i in ice.indices) if (ice[i].isIn) ice[i].drift(h, room)
                val loose = 1 - room.give; val soft = (if (room.isDone) 1 - room.home * .9 else 1.0) * loose
                for (a in ice.indices) if (ice[a].isIn) for (b in ice.indices) if (a != b && ice[b].isIn) touch(ice[a], ice[b], soft)
                for (i in ice.indices) if (ice[i].isIn) { ice[i].lean(room, loose); ice[i].settle(h) }
            }
        }

        /** The corners and edges of `a` against the round-edged sides of `b`. */
        private fun touch(a: PourIce, b: PourIce, soft: Double) {
            val far0 = (a.half + b.half) * 1.74; val gx = a.x - b.x; val gy = a.y - b.y; val gz = a.z - b.z
            if (soft <= 0 || gx * gx + gy * gy + gz * gz >= far0 * far0) return
            val ka = a.half - a.round; val kb = b.half - b.round; val near = a.round + b.round; val isCube = ka > 1e-6
            val m = a.axes; val o = b.axes
            for (p in 0 until if (isCube) 20 else 1) {
                val px = if (isCube) points[p * 3] * ka else 0.0; val py = if (isCube) points[p * 3 + 1] * ka else 0.0; val pz = if (isCube) points[p * 3 + 2] * ka else 0.0
                val rx = m[0] * px + m[3] * py + m[6] * pz; val ry = m[1] * px + m[4] * py + m[7] * pz; val rz = m[2] * px + m[5] * py + m[8] * pz
                val bx = a.x - b.x + rx; val by = a.y - b.y + ry; val bz = a.z - b.z + rz
                val lx = o[0] * bx + o[1] * by + o[2] * bz; val ly = o[3] * bx + o[4] * by + o[5] * bz; val lz = o[6] * bx + o[7] * by + o[8] * bz
                val qx = abs(lx) - kb; val qy = abs(ly) - kb; val qz = abs(lz) - kb; val most = max(qx, max(qy, qz))
                if (most > near) continue
                var ux = 0.0; var uy = 0.0; var uz = 0.0; var deep: Double
                if (most <= 0) {
                    if (qx == most) ux = if (lx < 0) -1.0 else 1.0 else if (qy == most) uy = if (ly < 0) -1.0 else 1.0 else uz = if (lz < 0) -1.0 else 1.0
                    deep = near - most
                } else {
                    ux = max(qx, 0.0) * if (lx < 0) -1 else 1; uy = max(qy, 0.0) * if (ly < 0) -1 else 1; uz = max(qz, 0.0) * if (lz < 0) -1 else 1
                    val far = sqrt(ux * ux + uy * uy + uz * uz)
                    deep = near - far
                    if (deep <= 0) continue
                    ux /= far; uy /= far; uz /= far
                }
                val nx = o[0] * ux + o[3] * uy + o[6] * uz; val ny = o[1] * ux + o[4] * uy + o[7] * uz; val nz = o[2] * ux + o[5] * uy + o[8] * uz
                a.bump = max(a.bump, -((a.vx - b.vx) * nx + (a.vy - b.vy) * ny + (a.vz - b.vz) * nz))
                deep = min(deep, .004) * .5 * soft
                val la = a.push(rx, ry, rz, nx, ny, nz, deep); val lb = b.push(bx, by, bz, -nx, -ny, -nz, deep)
                a.rub(rx, ry, rz, nx, ny, nz, la, .12)
                b.rub(bx, by, bz, -nx, -ny, -nz, lb, .12)
            }
        }
    }
}
