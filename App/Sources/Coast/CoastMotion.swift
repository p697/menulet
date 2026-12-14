import Catalog
import Engine
import Foundation

/// Frames are a pure function of the move and time. A moving glass redraws independently
/// from the guest, menu, shelf and storage. Stationary frames have no running clock.
struct CoastMotion: Identifiable {
    enum Phase: Equatable {
        case automatic
        case holding
        case released(at: Double)
        case pressing
        case circling
        case shaking
        case decanting(at: Double)
        case lifting(at: Double)
        case bloom
    }

    let id = UUID()
    let before: CoastCup
    var after: CoastCup
    var move: CoastCup.Move {
        didSet {
            // A long pour can be stopped at a tiny amount. Retain the
            // instrument the player picked up until it leaves the frame.
            if phase == .holding, case .pour(_, let aim) = oldValue { heldAim = aim }
        }
    }
    private(set) var heldAim: Double?
    let start: TimeInterval
    var phase: Phase = .automatic
    var x = 0.0
    var turns = 0.0
    var depth = 0.0 {
        didSet {
            if phase == .pressing, before.sugar != nil, depth >= 0.8 {
                sugarPressure = max(sugarPressure, 0.20 + 0.80 * Self.ease((depth - 0.8) / 0.143))
            }
        }
    }
    private(set) var sugarPressure = 0.0
    var pressed = false
    var reduced = false
    /// Finger release relative to the rim. Nil keeps the original overhead toss.
    var garnishOrigin: CGPoint? = nil

    private(set) var grip = ShakeGrip()
    var shakeReversals: Int { grip.reversals }
    var shakeTravel: Double { grip.travel }

    /// Call with displacement from the start of the gesture, in stroke
    /// lengths, and the same monotonic clock as start. Screen y is down.
    mutating func trackShake(x: Double, y: Double, at seconds: TimeInterval) {
        guard phase == .shaking, !reduced, x.isFinite, y.isFinite, seconds.isFinite else { return }
        grip.track(SIMD2(min(2, max(-2, x)), min(2, max(-2, y))), at: max(0, seconds - start))
    }

    /// The glass is off paper at this time. The stage may reserve space
    /// for a tall head without resizing a visible glass or a held shaker.
    var shakeTransfer: Double {
        switch phase {
        case .shaking: return .infinity
        case .decanting(let end): return reduced ? end : ShakeGrip.transfer(after: end)
        default: return duration * 0.65
        }
    }

    /// Only acid entering a still-blue infusion has an advancing violet front.
    /// Cap the effect at the same concentration as the pigment model.
    private func infusionDose(_ id: IngredientID) -> Double? {
        guard (id == "lemon_juice" || id == "lime_juice"), before.layer == nil else { return nil }
        let tea = before.amount("pea_tea")
        guard tea > 0 else { return nil }
        let acid = before.amount("lemon_juice") + before.amount("lime_juice")
        let threshold = CoastPigment.violetThreshold(tea: tea)
        return acid < threshold ? threshold : nil
    }

    /// Small bitters portions leave one drop at a time. A recipe using
    /// bitters as its base spirit keeps the full bottle.
    var usesPipette: Bool {
        guard case .pour(let id, let ml) = move,
              (heldAim ?? ml) <= Drops.maximum + 0.0001 else { return false }
        return Catalog.shared[id]?.kind == .bitters
    }

    /// The audio starts at actual contact, after detachment and free fall.
    /// This property is read when scheduling a sound, never for each pixel.
    var pipetteTouches: [TimeInterval] {
        guard usesPipette, case .pour(_, let ml) = move else { return [] }
        let target = phase == .holding ? before.remaining : ml
        return (0..<Drops.count(for: target)).map { index in
            Drops.first + Drops.spacing * Double(index) + Drops.flight
        }
    }

    func pourTime(to volume: Double) -> TimeInterval {
        guard case .pour(_, let ml) = move else { return 0 }
        if usesPipette { return Drops.releaseTime(for: min(volume, before.remaining)) }
        return CoastFlow.time(to: volume, aim: ml)
    }

    var duration: Double {
        switch phase {
        case .holding, .circling, .pressing, .shaking: return .infinity
        case .decanting: return shakeTransfer + (reduced ? 0.14 : ShakeGrip.strain)
        case .released(let seconds): return seconds + CoastFlow.withdrawal
        case .lifting(let seconds): return seconds + 0.34
        case .bloom: return reduced ? 0.18 : 2.65
        case .automatic:
            if reduced { return 0.14 }
            switch move {
            case .pour(let id, let ml):
                if usesPipette { return Drops.releaseTime(for: ml) + 0.45 }
                let transfer: Double
                if id == "soda_water", before.crown != nil { transfer = 1.37 }
                else if after.layer == id || infusionDose(id) != nil { transfer = 0.94 }
                else { transfer = min(0.74, 0.33 + ml / 240) }
                return CoastFlow.approach + transfer + CoastFlow.withdrawal
            case .leaves: return 0.87
            case .sugar(let amount):
                guard let amount else { return 0.12 }
                return amount.unit == .cube ? 0.82 : (amount.value == 1 ? 1.23 : 1.79)
            case .muddle: return 1.9
            case .garnish: return garnishOrigin == nil ? 0.67 : 0.38
            case .ice(let ice): return ice == .none ? 0.15 : 0.78
            case .mix(let technique): return technique == .shake ? 2.55 : 1.45
            default: return 0.16
            }
        }
    }

    func amount(at elapsed: Double) -> Double {
        guard case let .pour(_, ml) = move else { return 0 }
        if usesPipette {
            let target = phase == .holding ? before.remaining : ml
            return Drops.amount(at: elapsed, target: target)
        }
        if phase == .holding {
            return CoastFlow.heldVolume(elapsed: elapsed, aim: ml, room: before.remaining)
        }
        if case .released = phase { return ml }
        let fraction = reduced ? 1 : min(1, max(0, (elapsed - CoastFlow.approach) / (duration - CoastFlow.withdrawal - CoastFlow.approach)))
        // Smooth the first splash and the tail, keeping a steady middle.
        return ml * (0.5 * fraction + 0.5 * Self.ease(fraction))
    }

    static func ease(_ t: Double) -> Double {
        let value = min(1, max(0, t))
        return value * value * (3 - 2 * value)
    }

    func frame(at seconds: TimeInterval, catalog: Catalog) -> AtelierFrame {
        let t = max(0, seconds - start)
        if phase == .bloom || (reduced && phase != .holding) {
            return Self.still(after, catalog: catalog, bloom: phase == .bloom ? (reduced ? 2.65 : t) : nil)
        }
        let progress = min(1, t / duration)
        var result: AtelierFrame
        switch move {
        case let .pour(id, ml):
            if usesPipette, !reduced {
                let target = phase == .holding ? before.remaining : ml
                let release: Double? = if case let .released(at) = phase { at } else { nil }
                let dose = Drops.pose(at: t, target: target, release: release, room: before.remaining)
                var cup = before
                let volume = min(target, Double(dose.delivered) * Drops.maximum)
                if volume > 0 { try? cup.apply(.pour(id, volume), in: catalog) }
                result = Self.still(cup, catalog: catalog)
                let approach = Self.ease(t / CoastFlow.approach)
                let back = Self.ease((t - duration + CoastFlow.withdrawal) / CoastFlow.withdrawal)
                result.action = .dose(dose, color: catalog[id]?.color ?? "#99562B", strength: approach * (1 - back))
                break
            }
            var cup = before
            let now = amount(at: t)
            if now > 0 { try? cup.apply(.pour(id, now), in: catalog) }
            result = Self.still(cup, catalog: catalog)
            let tail = duration - CoastFlow.withdrawal
            let lifted = Self.ease(t / CoastFlow.approach)
            let lowering = Self.ease((t - tail) / CoastFlow.withdrawal)
            if !reduced {
                if now > 0, let dose = infusionDose(id), t < duration {
                    result.infusion = .init(
                        initial: CoastPigment(before, catalog: catalog).upper,
                        age: max(0, t - CoastFlow.approach), settling: lowering, dose: min(1, now / dose))
                }
                result.action = .pour(id: id.rawValue, color: catalog[id]?.color ?? "#E7EDE5",
                                      strength: lifted * (1 - lowering), x: x, seconds: t, releasing: t > tail)
            }
        case .ice(let ice):
            result = Self.still(after, catalog: catalog)
            if ice != .none { result.action = .ice(progress: progress) }
            result.fill = before.volume / before.capacity + (result.fill - before.volume / before.capacity) * Self.ease(progress)
        case .leaves(let count):
            result = Self.still(after, catalog: catalog)
            if count > 0 { result.action = .dropMint(progress: progress) }
        case .sugar(let portion):
            result = Self.still(after, catalog: catalog)
            if portion != nil { result.action = .dropSugar(progress: progress) }
        case .muddle:
            result = Self.still(after, catalog: catalog)
            if before.sugar?.pressed == false {
                let pressure: Double
                if phase == .pressing {
                    pressure = pressed ? sugarPressure : 0
                } else if case let .lifting(end) = phase {
                    pressure = pressed ? sugarPressure + (1 - sugarPressure) * Self.ease((t - end) / 0.11) : 0
                } else {
                    pressure = Double(AtelierSugar.crush(at: Float(progress)))
                }
                result.sweetener?.pressure = .unit(pressure)
            }
            if phase == .pressing {
                result.mintPressure = pressed ? 1 : Self.ease((depth - 0.585) / 0.28)
                result.action = .pressMint(depth: depth)
            } else if case let .lifting(end) = phase {
                result.action = .pressMint(depth: depth * (1 - Self.ease((t - end) / 0.34)))
            } else {
                result.mintPressure = Self.ease((progress - 0.27) / 0.56)
                result.action = .muddle(progress: progress)
            }
        case .garnish(let garnish):
            result = Self.still(after, catalog: catalog)
            result.action = .garnish(progress: progress)
            result.activeGarnish = garnish
            result.garnishOrigin = garnish.canPlaceByHand ? garnishOrigin : nil
        case .mix(let method):
            result = Self.still(after, catalog: catalog)
            var blend = Self.ease((progress - 0.12) / 0.65)
            if method == .shake, let gesture = grip.pose(at: t, phase: phase) {
                result.action = .shake(progress: gesture.progress)
                result.handShake = gesture.hand
                blend = gesture.blend
            } else if case .circling = phase {
                blend = Self.ease(abs(turns) / 1.25)
                result.action = .swirl(turns: turns, depth: Self.ease(t / 0.28))
            } else if case let .lifting(end) = phase {
                let u = Self.ease((t - end) / 0.34)
                blend = max(Self.ease(abs(turns) / 1.25), u)
                result.action = .swirl(turns: turns + (turns < 0 ? -1 : 1) * 0.09 * u, depth: 1 - u)
            } else {
                result.action = method == .shake ? .shake(progress: progress) : .stir(progress: progress)
            }
            if blend < 1 {
                let initial = CoastPigment(before, catalog: catalog)
                result.foam *= blend
                if let lower = initial.lower {
                    result.lowerFraction = initial.lowerFraction
                    result.lowerColor = Self.mix(lower, result.color, amount: blend)
                    result.color = Self.mix(initial.upper, result.color, amount: blend)
                }
            }
        default:
            result = Self.still(after, catalog: catalog)
        }
        // A held still has no independent clock. The last spring response
        // completes, then identical frames let the Metal canvas go idle.
        switch phase {
        case .shaking: result.time = min(t, grip.restTime)
        case .decanting(let release): result.time = t - max(0, min(t, release) - grip.restTime)
        default: result.time = t
        }
        return result
    }

    static func still(_ cup: CoastCup, catalog: Catalog, bloom: Double? = nil) -> AtelierFrame {
        let tint = CoastPigment(cup, catalog: catalog)
        let insert = (tint.crown ?? 0) > 0 ? ease(((bloom ?? 0) - 0.08) / 0.88) : 0
        var sweetener = cup.sugar.flatMap { AtelierSugar($0.amount) }
        if sweetener != nil {
            let bitters = cup.measures.prefix(CoastCup.limit).reduce(0.0) { value, measure in
                value + (catalog[measure.id]?.kind == .bitters ? measure.ml : 0)
            }
            sweetener?.hydrate(liquid: Float(cup.volume), bitters: Float(bitters))
            sweetener?.pressure = cup.sugar?.pressed == true ? 1 : 0
        }
        return AtelierFrame(glass: cup.glass, ice: cup.ice, fill: cup.volume / cup.capacity,
                            color: tint.upper, lowerColor: tint.lower, lowerFraction: tint.lowerFraction,
                            fizz: tint.fizz, foam: tint.foam, garnishes: cup.garnishes,
                            time: bloom ?? 0, bloom: bloom, mintLeaves: cup.mint == nil ? 0 : 1,
                            mintPressure: cup.mint?.pressed == true ? 1 : 0, mintCount: cup.mint?.leaves ?? 6,
                            crown: tint.crown, strawDepth: insert, garnishSides: cup.garnishSides, sweetener: sweetener)
    }

    private static func mix(_ a: String, _ b: String, amount: Double) -> String {
        guard let x = Int(a.dropFirst(), radix: 16), let y = Int(b.dropFirst(), radix: 16) else { return b }
        let rgb = [16, 8, 0].reduce(0) { value, shift in
            let left = Double((x >> shift) & 255)
            let right = Double((y >> shift) & 255)
            return value * 256 + Int((left + (right - left) * amount).rounded())
        }
        return String(format: "#%06X", rgb)
    }
}

/// The counter advances at detachment. In the glass, the same dose
/// arrives a fraction later and can finish falling during withdrawal.
private enum Drops {
    static let size = 0.8
    static let maximum = 6 * size
    static let first = 0.327
    static let spacing = 0.38
    static let flight = 0.18

    static func count(for volume: Double) -> Int {
        guard volume > 0, volume.isFinite else { return 0 }
        return max(1, Int(ceil(min(volume, maximum) / size - 0.00001)))
    }

    static func releaseTime(for volume: Double) -> Double {
        let number = count(for: volume)
        return number == 0 ? 0 : first + Double(number - 1) * spacing
    }

    static func amount(at seconds: Double, target: Double) -> Double {
        guard seconds >= first else { return 0 }
        let count = 1 + floor((seconds - first) / spacing + 0.000001)
        return min(maximum, target, size * count)
    }

    static func pose(at seconds: Double, target: Double, release: Double?, room: Double) -> AtelierDose {
        var dose = AtelierDose()
        let number = count(for: target)
        for index in 0..<number {
            let volume = min(size, target - Double(index) * size)
            let age = (seconds - first - Double(index) * spacing) / flight
            dose.release(index, age: Float(age), share: Float(volume / maximum))
        }
        if let release, number < 6, room > target {
            // A bead that hasn't detached yet is drawn back into the
            // pipette. It never contributes liquid or an impact sound.
            let age = (release - first - Double(number) * spacing) / flight
            if age > -0.3 && age < 0 {
                let remaining = age - max(0, seconds - release) / flight
                dose.release(number, age: Float(remaining), share: Float(min(size, room - target) / maximum))
            }
        }
        return dose
    }
}

/// A single critically damped follower. Sampling the same gesture at 30 Hz
/// or 120 Hz uses the same closed-form motion, with no unbounded input log.
extension CoastMotion {
    struct ShakeGrip {
        private static let close = 0.30
        private static let raised = 0.49
        private static let finish = 0.36
        private static let uncap = 0.247
        static let strain = 0.88

        private var last = 0.0
        private var target = SIMD2<Double>.zero
        private var position = SIMD2<Double>.zero
        private var velocity = SIMD2<Double>.zero
        private var axis = SIMD2<Double>.zero
        private var peak = 0.0
        private var sign = 1.0
        private(set) var reversals = 0
        private(set) var travel = 0.0

        var restTime: Double { max(Self.raised, last + 0.36) }

        static func transfer(after release: Double) -> Double {
            max(raised, release) + finish + uncap
        }

        private func follow(_ time: Double) -> (point: SIMD2<Double>, speed: SIMD2<Double>) {
            let dt = max(0, time - last)
            guard dt < 0.36 else { return (target, .zero) }
            let spring = 46.0
            let fade = exp(-spring * dt)
            let offset = position - target
            let rate = velocity + spring * offset
            return (target + (offset + rate * dt) * fade, (velocity - rate * (spring * dt)) * fade)
        }

        mutating func track(_ delta: SIMD2<Double>, at time: Double) {
            guard time >= last else { return }
            (position, velocity) = follow(time)
            last = time
            target = .init(tanh(1.25 * delta.x), tanh(1.2 * delta.y))

            // Measure motion along the player's first deliberate stroke.
            // Count a reversal only after leaving the extremum by ~22 pt.
            if axis == .zero {
                let magnitude = hypot(delta.x, delta.y)
                guard magnitude >= 0.16 else { return }
                axis = delta / magnitude
            }
            let projected = delta.x * axis.x + delta.y * axis.y
            let distance = (projected - peak) * sign
            if distance < -0.245 {
                reversals = min(10_000, reversals + 1)
                sign = -sign
            } else if distance <= 0 {
                return
            }
            travel = min(10_000, travel + abs(distance))
            peak = projected
        }

        typealias Pose = (progress: Double, hand: AtelierFrame.HandShake?, blend: Double)

        func pose(at time: Double, phase: Phase) -> Pose? {
            let end: Double
            switch phase {
            case .shaking: end = .infinity
            case .decanting(let release): end = max(Self.raised, release)
            default: return nil
            }
            // Reuse the automatic seal, opening and strain in their original
            // order. Only the time between a seated lid and release is free.
            if time < Self.close {
                // As soon as the tin enters the frame it starts to slide
                // with the finger. Only tilt after the lid is seated.
                let travel = CoastMotion.ease((time - 0.118) / 0.15)
                let hand = travel > 0
                    ? AtelierFrame.HandShake(point: follow(time).point, speed: .zero, lift: 0, slide: travel)
                    : nil
                return (0.205 * time / Self.close, hand, 0)
            }
            let finish = end + Self.finish
            let transfer = finish + Self.uncap
            if time >= transfer {
                let t = min(1, (time - transfer) / Self.strain)
                return (0.655 + 0.345 * t, nil, 1)
            }
            if time >= finish {
                return (0.525 + 0.13 * (time - finish) / Self.uncap, nil, 1)
            }

            let lift = CoastMotion.ease((time - Self.close) / (Self.raised - Self.close))
            let settled = CoastMotion.ease((time - end) / Self.finish)
            let height = lift * (1 - settled)
            let current = follow(time)
            var point = current.point
            var speed = SIMD2(tanh(current.speed.x * 0.105), tanh(current.speed.y * 0.105))
            if time > end {
                // The last short stroke follows the release direction, then
                // the shaker rotates upright before the lid can loosen.
                let release = follow(end)
                let direction = abs(release.speed.x) > 2 ? release.speed.x : -release.point.x
                let u = (time - end) / Self.finish
                let stroke = sin(.pi * u) * sin(2 * .pi * u) * (direction < 0 ? -1.0 : 1.0)
                point += SIMD2(0.41, -0.13) * stroke
                speed += SIMD2(0.63, -0.23) * stroke
            }
            let dose = lift * (0.23 + 0.61 * CoastMotion.ease(travel / 1.64))
            let blend = dose + (1 - dose) * settled
            let hand = AtelierFrame.HandShake(
                point: point, speed: speed, lift: height, slide: (1 - lift) * (1 - settled))
            return (0.205 + 0.32 * blend, hand, blend)
        }
    }
}
