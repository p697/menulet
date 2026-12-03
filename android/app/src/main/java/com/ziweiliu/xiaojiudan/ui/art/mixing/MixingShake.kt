package com.ziweiliu.xiaojiudan.ui.art.mixing

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.tanh

/**
 * One shared stroke drives the shell, inertial ice and liquid. Fixed-step trajectories are
 * prepared once, so seeking a tutorial frame gives the same collisions as playing it forwards.
 */
internal class MixingShake(val phase: Double) {
    private class Frame(val ice: DoubleArray, val force: Double, val slosh: Double, val sloshVelocity: Double)

    val lift: Double get() =
        MixingMotionCurve.progress(phase, 0.0, 0.16) * (1 - MixingMotionCurve.progress(phase, 0.84, 1.0))
    val activity: Double get() = envelope(phase)
    val stroke: Double get() = drive(phase)

    /** A small wrist arc joins each outward stroke to its return instead of retracing a rail. */
    val wristArc: Double get() = (1 - cos(cycle(phase))) * 0.5 * activity

    private val sample: Triple<Frame, Frame, Double> get() {
        val t = min(1.0, max(0.0, phase)) * steps
        val i = min(steps - 1, t.toInt())
        return Triple(frames[i], frames[i + 1], t - i)
    }

    val inertialForce: Double get() {
        if (!(phase > 0.18 && phase < 0.94)) return 0.0
        val (a, b, t) = sample
        return (a.force + (b.force - a.force) * t) * (1 - MixingMotionCurve.progress(phase, 0.82, 0.94))
    }
    private val recovery: Double get() =
        MixingMotionCurve.progress(phase, 0.18, 0.27) * (1 - MixingMotionCurve.progress(phase, 0.82, 0.94))
    val liquidTravel: Double get() {
        val (a, b, t) = sample
        return tanh((a.slosh + (b.slosh - a.slosh) * t) * 1.7)
    }
    val surfaceActivity: Double get() = recovery
    val liquidSpeed: Double get() {
        val (a, b, t) = sample
        return tanh((a.sloshVelocity + (b.sloshVelocity - a.sloshVelocity) * t) / 6)
    }

    fun ice(index: Int, rest: Pt, size: Double): Pt {
        val weight = recovery
        if (weight <= 0) return rest
        val (a, b, t) = sample
        val i = index % 5
        val y = a.ice[i] + (b.ice[i] - a.ice[i]) * t
        val halfWidth = if (y < -85) 27 + (y + 159) / 74 * 6.5 else 33.5 - (y + 85) / 130 * 11.3
        val x = (if (i % 2 == 0) -1.0 else 1.0) * max(0.0, min(12.0, halfWidth - size * 0.72 - 1))
        return Pt(rest.x + (x - rest.x) * weight, rest.y + (y - rest.y) * weight)
    }

    companion object {
        const val gravity = 280.0
        private val steps = (MixingStoryboard.shakeDuration * 240).toInt()

        private fun envelope(p: Double): Double =
            MixingMotionCurve.progress(p, 0.18, 0.27) * (1 - MixingMotionCurve.progress(p, 0.72, 0.82))
        private fun cycle(p: Double): Double = MixingStoryboard.unit(p, 0.18, 0.82) * PI * 12
        private fun drive(p: Double): Double {
            val cycle = cycle(p)
            return (sin(cycle) + 0.10 * sin(cycle * 2)) / 1.1 * envelope(p)
        }
        private fun shellPosition(p: Double): Double = -34 * drive(p)

        private val frames: List<Frame> by lazy {
            val dt = MixingStoryboard.shakeDuration / steps
            val h = 1.0 / steps
            val positions = DoubleArray(5) { 29.0 - (it / 2) * 25.0 }
            val velocities = DoubleArray(5)
            var force = 0.0
            var slosh = 0.0
            var sloshVelocity = 0.0
            val frames = ArrayList<Frame>(steps + 1)
            for (tick in 0..steps) {
                val p = tick * h
                val acceleration = (shellPosition(p + h) - 2 * shellPosition(p) + shellPosition(p - h)) / (dt * dt)
                force += (acceleration - force) * (1 - exp(-dt / 0.085))
                // A damped bulk-flow response, not instantaneous hydrostatic equilibrium under
                // a rapidly reversing acceleration. Surface tension, wall drag and the ice bed
                // retain momentum while the liquid surges between both ends of the sealed chamber.
                val target = tanh(force / (gravity * 4.5))
                val frequency = 11.0
                sloshVelocity += (frequency * frequency * (target - slosh) - 2 * 0.85 * frequency * sloshVelocity) * dt
                slosh += sloshVelocity * dt
                if (p >= 0.18 && p <= 0.82) {
                    for (i in positions.indices) {
                        val row = (i / 2).toDouble()
                        val top = -141 + row * 18
                        val bottom = 27 - row * 20
                        velocities[i] += (gravity * cos(66 * PI / 180) - acceleration) * dt
                        velocities[i] *= exp(-2.4 * dt)
                        positions[i] += velocities[i] * dt
                        if (positions[i] < top) {
                            positions[i] = top
                            velocities[i] = abs(velocities[i]) * 0.18
                        } else if (positions[i] > bottom) {
                            positions[i] = bottom
                            velocities[i] = -abs(velocities[i]) * 0.20
                        }
                    }
                }
                frames += Frame(positions.copyOf(), force, slosh, sloshVelocity)
            }
            frames
        }
    }
}
