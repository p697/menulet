import CoreGraphics
import Foundation

/// One shared stroke drives the shell, inertial ice and liquid. Fixed-step trajectories are
/// prepared once, so seeking a tutorial frame gives the same collisions as playing it forwards.
struct MixingShake {
    let phase: Double
    static let gravity = 280.0
    private static let steps = Int(MixingStoryboard.shakeDuration * 240)
    private struct Frame {
        let ice: [Double]
        let force: Double
        let slosh: Double
        let sloshVelocity: Double
    }
    var lift: Double {
        MixingMotionCurve.progress(phase, from: 0, to: 0.16)
            * (1 - MixingMotionCurve.progress(phase, from: 0.84, to: 1))
    }
    var activity: Double { Self.envelope(phase) }
    var stroke: Double { Self.drive(phase) }
    private static func envelope(_ p: Double) -> Double {
        MixingMotionCurve.progress(p, from: 0.18, to: 0.27)
            * (1 - MixingMotionCurve.progress(p, from: 0.72, to: 0.82))
    }
    private static func cycle(_ p: Double) -> Double {
        MixingStoryboard.unit(p, from: 0.18, to: 0.82) * .pi * 12
    }
    /// A small wrist arc joins each outward stroke to its return instead of retracing a rail.
    var wristArc: Double { (1 - cos(Self.cycle(phase))) * 0.5 * activity }
    private static func drive(_ p: Double) -> Double {
        let cycle = cycle(p)
        return (sin(cycle) + 0.10 * sin(cycle * 2)) / 1.1 * envelope(p)
    }
    private static func shellPosition(_ p: Double) -> Double { -34 * drive(p) }

    private static let frames: [Frame] = {
        let dt = MixingStoryboard.shakeDuration / Double(steps), h = 1 / Double(steps)
        var positions = (0..<5).map { 29.0 - Double($0 / 2) * 25 }
        var velocities = Array(repeating: 0.0, count: 5)
        var force = 0.0
        var slosh = 0.0, sloshVelocity = 0.0
        var frames: [Frame] = []
        for tick in 0...steps {
            let p = Double(tick) * h
            let acceleration = (shellPosition(p + h) - 2 * shellPosition(p) + shellPosition(p - h)) / (dt * dt)
            force += (acceleration - force) * (1 - exp(-dt / 0.085))
            // A damped bulk-flow response, not instantaneous hydrostatic equilibrium under
            // a rapidly reversing acceleration. Surface tension, wall drag and the ice bed
            // retain momentum while the liquid surges between both ends of the sealed chamber.
            let target = tanh(force / (gravity * 4.5))
            let frequency = 11.0
            sloshVelocity += (frequency * frequency * (target - slosh)
                - 2 * 0.85 * frequency * sloshVelocity) * dt
            slosh += sloshVelocity * dt
            if p >= 0.18 && p <= 0.82 {
                for i in positions.indices {
                    let row = Double(i / 2)
                    let top = -141 + row * 18, bottom = 27 - row * 20
                    velocities[i] += (gravity * cos(66 * .pi / 180) - acceleration) * dt
                    velocities[i] *= exp(-2.4 * dt)
                    positions[i] += velocities[i] * dt
                    if positions[i] < top {
                        positions[i] = top
                        velocities[i] = abs(velocities[i]) * 0.18
                    } else if positions[i] > bottom {
                        positions[i] = bottom
                        velocities[i] = -abs(velocities[i]) * 0.20
                    }
                }
            }
            frames.append(Frame(ice: positions, force: force, slosh: slosh, sloshVelocity: sloshVelocity))
        }
        return frames
    }()

    private var sample: (Frame, Frame, Double) {
        let t = min(1, max(0, phase)) * Double(Self.steps)
        let i = min(Self.steps - 1, Int(t))
        return (Self.frames[i], Self.frames[i + 1], t - Double(i))
    }
    var inertialForce: Double {
        guard phase > 0.18, phase < 0.94 else { return 0 }
        let (a, b, t) = sample
        return (a.force + (b.force - a.force) * t)
            * (1 - MixingMotionCurve.progress(phase, from: 0.82, to: 0.94))
    }
    private var recovery: Double {
        MixingMotionCurve.progress(phase, from: 0.18, to: 0.27)
            * (1 - MixingMotionCurve.progress(phase, from: 0.82, to: 0.94))
    }
    var liquidTravel: Double {
        let (a, b, t) = sample
        return tanh((a.slosh + (b.slosh - a.slosh) * t) * 1.7)
    }
    var surfaceActivity: Double { recovery }
    var liquidSpeed: Double {
        let (a, b, t) = sample
        return tanh((a.sloshVelocity + (b.sloshVelocity - a.sloshVelocity) * t) / 6)
    }
    func ice(index: Int, rest: CGPoint, size: Double) -> CGPoint {
        let weight = recovery
        guard weight > 0 else { return rest }
        let (a, b, t) = sample, i = index % 5
        let y = a.ice[i] + (b.ice[i] - a.ice[i]) * t
        let halfWidth = y < -85 ? 27 + (y + 159) / 74 * 6.5 : 33.5 - (y + 85) / 130 * 11.3
        let x = (i % 2 == 0 ? -1.0 : 1.0) * max(0, min(12, halfWidth - size * 0.72 - 1))
        return CGPoint(x: rest.x + (x - rest.x) * weight, y: rest.y + (y - rest.y) * weight)
    }
}
