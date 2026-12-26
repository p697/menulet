import Catalog
import Foundation
import simd

/// Rendering data shared by the timeline and the workbench. All lengths below
/// are in glass-space units. An ordinary rocks glass has an outside radius of 1.
struct AtelierUniforms: Equatable, Sendable {
    var vessel: AtelierVessel
    var cue = AtelierCue.still
    var time: Float = 0
    var progress: Float = 0
    var localTime: Float = 0
    var volume: Float = 0
    var fill: Float = 0.8
    var amount: Float = 0
    var jetDuration: Float = 1
    var label = 0
    var flow = SIMD3<Float>(repeating: 1)
    var ice: Ice = .none
    var decoration = 0
    var garnish: Float = 0
    var cap = 0
    var layer: Float = 0
    var fizz: Float = 0
    var bitter: Float = 0
    var juice: Float = 0
    var pigment = AtelierPigment.clear
    var mint: Float = 0
    var mintPressure: Float = 0
    var handMint: Float = -1
    var mintCount = 6
    var salt: Float = 0
    var rotation: Float = 0
    var squeeze = false
    var strainFromGlass = false
    var foam: Float = 0
    var straw = false
    var head: AeratedHead?
    var color = SIMD3<Float>(repeating: 1)
    var lower = SIMD3<Float>(repeating: 1)
    var dock: Float = 0
    var layerAge: Float = 0
    var bloom: Float = -2
    var reuseMeasure = false
    var keepMeasure = false
    var handPour: Float = -1
    var horizontalAim: Float = 0
    var releasing = false
    var handStir: Float = -1
    var activeDecoration = 0
    var placement = AtelierPlacement()
    var handoff: SIMD2<Float>?
    var infusion: AtelierFrame.Infusion?
    var handShake: AtelierFrame.HandShake?
    var interactive = false
    var fromPan = false
    var illustratedLevel: Float?
    var fineStrainer = false
    var alongSpoon = false
    var zest = 0
    var sweetener: AtelierSugar?
    var sugar: Float { sweetener?.remaining ?? 0 }
    var stained: Float { sweetener?.stained ?? 0 }
    /// Three drop ages in flight times (-1 is absent) and remaining charge.
    var droplets = SIMD4<Float>(-1, -1, -1, 1)
    var variation: Float = 0
    var suspension: Float = 0
    var night = false

    static let firstCube = 48
    static let cubeStride = 8
    static let maxCubes = 32
    static let mintAndLime = Garnish.mint.atelierBit | Garnish.limeWheel.atelierBit

    init(vessel: AtelierVessel) {
        self.vessel = vessel
    }

    init(_ frame: AtelierFrame) {
        let vessel = AtelierVessel(frame.glass)
        self.init(vessel: vessel)
        interactive = true
        time = Float(frame.time.isFinite ? max(0, frame.time).truncatingRemainder(dividingBy: 3600) : 0)
        ice = vessel.acceptsIce ? frame.ice : .none
        if vessel.acceptsMint {
            mint = .unit(frame.mintLeaves)
            mintCount = min(16, max(1, frame.mintCount))
            mintPressure = mint > 0 ? .unit(frame.mintPressure) : 0
        }
        if vessel.acceptsMint || vessel == .flute {
            sweetener = frame.sweetener
        }
        volume = .unit(frame.fill)
        if frame.usesIllustratedLevel { illustratedLevel = volume }
        fill = vessel == .coupe ? 0.89 : 0.94
        pigment = .mixture
        fizz = .unit(frame.fizz)
        foam = .unit(frame.foam)
        cap = foam > 0 ? 1 : 0
        color = .init(atelierHex: frame.color)
        lower = frame.lowerColor.map { .init(atelierHex: $0) } ?? color
        layer = frame.lowerColor == nil ? 0 : .unit(frame.lowerFraction)
        let hasPlacement = frame.garnishSides?.isEmpty == false || frame.garnishOrigin != nil
        var placedByHand = 0
        for item in frame.garnishes.prefix(12) {
            decoration |= item.atelierBit
            zest |= item.atelierFinish
            if hasPlacement || frame.garnishes.count >= 3 {
                let side = frame.garnishSides?[item.rawValue] ?? 0
                if side != 0 { placedByHand |= item.atelierBit }
                placement.seat(item, preferred: side)
            }
        }
        if !hasPlacement || (placement.rear != 0 && placedByHand & ~placement.rear == 0) {
            placement.preserveAutomaticFront()
        }
        salt = decoration & Garnish.saltRim.atelierBit != 0 ? 1 : 0
        garnish = 1
        if let age = frame.bloom, age.isFinite { bloom = Float(max(0, min(age, 2.5))) }

        switch frame.action {
        case .idle:
            break
        case .pour(let id, let tint, let strength, let x, let seconds, let release):
            cue = .bottle
            infusion = frame.infusion
            label = AtelierLabels.index(id)
            flow = .init(atelierHex: tint)
            handPour = .unit(strength)
            horizontalAim = x.isFinite ? Float(min(1, max(-1, x))) : 0
            releasing = release
            let elapsed = seconds.map { $0.isFinite ? min(3600, max(0, $0)) : 0 } ?? 1
            // The mouth is almost level on approach. Fold the elapsed time near
            // the instant of release, leaving the falling tail in flight.
            let active = max(-0.4, (Float(elapsed) - 0.143) * 2.74)
            let tail = (1 - handPour) * 0.45
            jetDuration = release ? max(0.04, active - tail) : max(1.4, active + 0.72)
            localTime = 0.67 + (release ? jetDuration + tail : active)
            progress = min(1, max(0, active / jetDuration))
            amount = 29 * jetDuration
        case .ice(let fraction):
            cue = .ice
            progress = .unit(fraction)
        case .dose(let dose, let tint, let strength):
            cue = .dose
            flow = .init(atelierHex: tint)
            droplets = dose.beads
            handPour = .unit(strength)
        case .dropSugar(let fraction):
            guard sweetener != nil, ice == .none else { return }
            cue = .sugarCube
            progress = .unit(fraction)
        case .dropMint(let fraction):
            guard vessel.acceptsMint, ice == .none else { return }
            cue = .add
            progress = .unit(fraction)
            mint = progress
            mintPressure = 0
        case .muddle(let fraction):
            guard vessel.acceptsMint, mint > 0 || sugar > 0, ice == .none else { return }
            cue = .muddle
            progress = .unit(fraction)
            localTime = 4.6 * progress
        case .pressMint(let depth):
            guard vessel.acceptsMint, mint > 0 || sugar > 0, ice == .none else { return }
            cue = .muddle
            handMint = .unit(depth)
        case .garnish(let fraction):
            cue = .garnish
            progress = .unit(fraction)
            let item = frame.activeGarnish ?? frame.garnishes.prefix(12).last
            activeDecoration = item?.atelierBit ?? 0
            if let point = frame.garnishOrigin, item?.canPlaceByHand == true {
                handoff = vessel.handoff(point)
            }
            garnish = progress
            if activeDecoration == Garnish.saltRim.atelierBit {
                if volume == 0 && ice == .none { cue = .rim }
                salt = cue == .rim ? progress.ease(0.36, 0.64) : progress
            }
        case .swirl(let turns, let depth):
            cue = .stir
            handStir = .unit(depth)
            let angle = Float(turns.isFinite ? turns.truncatingRemainder(dividingBy: 1) : 0)
            rotation = 2 * .pi * angle
        case .stir(let fraction):
            cue = .stir
            progress = .unit(fraction)
        case .shake(let fraction):
            // Let the shaker leave with the strained ice. A final decant
            // returns the liquid to the serving glass on the same camera.
            let u = Float.unit(fraction)
            if u < 0.065 {
                dock = -3.62 * u.ease(0, 0.065)
            } else if u < 0.655 {
                self.vessel = .shaker
                dock = 3.62 * (1 - u.ease(0.065, 0.127) + u.ease(0.595, 0.655))
                ice = .cubes
                handShake = frame.handShake
                if u < 0.205 {
                    cue = .seal
                    progress = u.ease(0.094, 0.205)
                } else if u < 0.525 {
                    cue = .shake
                    progress = (u - 0.205) / 0.32
                } else {
                    cue = .open
                    progress = (u - 0.525).ease(0, 0.115)
                }
            } else {
                dock = -3.62 * (1 - u.ease(0.655, 0.702))
                cue = .strain
                progress = (u - 0.655) / 0.345
                localTime = progress * 4.6
                amount = max(1, volume * 180)
                jetDuration = 3.18
                volume *= localTime.ease(0.95, 4.05)
            }
        }
        // Keep the original cup untouched while it exits for the shaker.
        // The emulsion comes back into that same cup during the strain.
        if case .shake(let amount) = frame.action, Float.unit(amount) < 0.655 { return }
        if let dose = frame.crown, dose.isFinite, vessel == .highball, ice == .none, volume > 0 {
            let emulsion = AeratedHead(
                volume: volume, dose: .unit(dose), strawDepth: .unit(frame.strawDepth))
            head = emulsion
            cap = 2
            pigment = .fizz
            foam = max(foam, 0.78)
            straw = emulsion.depth > 0
        }
    }

    /// Use one rising surface through the rim. The first part of the soda
    /// fills the headspace, then the aerated layer grows outside the glass.
    /// Releasing the bottle cannot cause an extra rise or a late kick.
    struct AeratedHead: Equatable, Sendable {
        let surface: Float
        let rise: Float
        let depth: Float
        let line: Float

        init(volume: Float, dose: Float, strawDepth: Float) {
            let rig = AtelierVessel.highball.rig
            let span = rig.rim - rig.bottom
            let base = max(0, volume - dose * (30 / 360))
            let resting = min(0.94, base * 1.576)
            let foam = 0.917 * rig.outer / 0.608
            let delivered = dose * 0.62 + dose.ease(0, 1) * 0.38
            let total = span * resting + (0.133 * span + foam) * delivered
            let height = min(span - 0.003, total)
            line = height / span
            surface = rig.bottom + height
            rise = min(foam, total - height)
            depth = dose > 0 ? strawDepth : 0
        }
    }

    var iceCode: Float {
        switch ice {
        case .none, .hot: 0
        case .bigCube: 1
        case .sphere: 4
        case .cubes: 2
        case .crushed: 3
        }
    }

    /// w, h and the sample count are assigned immediately before encoding.
    /// Records stay below Metal's 4 KB inline constant limit. Offsets 40...47
    /// hold utensil contacts, 48...303 hold at most 32 rigid body transforms.
    func packed(width: Int, height: Int? = nil, samples: Int, iceBook: AtelierIce?) -> [Float] {
        var data = [Float](repeating: 0, count: 360)
        data[0] = Float(width)
        data[1] = Float(height ?? width * 4 / 3)
        data[2] = Float(vessel.rawValue)
        data[3] = interactive ? (fromPan && cue == .bottle ? 2 : 1) : 0
        data[4] = time
        data[5] = Float(samples)
        data[6] = reuseMeasure ? 1 : 0
        data[7] = keepMeasure ? 1 : 0
        data[8] = Float(cue.rawValue)
        data[9] = progress
        data[10] = localTime
        data[11] = volume
        data[12] = fill
        data[13] = amount
        data[14] = jetDuration
        data[15] = Float(AtelierLabels.validIndex(label))
        data[16] = flow.x
        data[17] = flow.y
        data[18] = flow.z
        data[19] = iceCode
        data[20] = Float(decoration)
        data[21] = garnish
        data[22] = Float(cap)
        data[23] = layer
        data[24] = fizz
        data[25] = bitter
        data[26] = juice
        data[27] = Float(pigment.rawValue)
        data[28] = mint
        data[29] = salt
        data[30] = rotation
        data[31] = squeeze ? 1 : 0
        data[32] = strainFromGlass ? 1 : 0
        data[33] = foam
        data[34] = straw ? 1 : 0
        data[35] = color.x
        data[36] = color.y
        data[37] = color.z
        data[38] = dock
        data[39] = layerAge
        data[43] = Float(zest)
        data[44] = sugar
        data[45] = stained
        data[304] = bloom
        data[305] = lower.x
        data[306] = lower.y
        data[307] = lower.z
        data[308] = handPour
        data[309] = horizontalAim
        data[310] = releasing ? 1 : 0
        data[311] = handStir
        data[312] = Float(activeDecoration)
        data[313] = fineStrainer ? 1 : 0
        data[314] = variation
        data[315] = suspension
        let rig = vessel.rig
        data[316] = !interactive && vessel == .highball && cap == 2 ? 0.608 : rig.outer
        data[317] = rig.rim
        data[318] = rig.bottom
        data[319] = Float(AtelierLabels.side)
        data[320] = night ? 1 : 0
        data[322] = alongSpoon ? 1 : 0
        data[323] = handMint
        data[324] = mintPressure
        data[325] = Float(mintCount)
        if let head {
            data[326] = head.surface
            data[327] = head.rise
            data[328] = head.depth
        }
        if interactive {
            let camera = vessel.camera()
            data[329] = camera.x
            data[330] = camera.y
            data[331] = camera.z
        }
        if let infusion {
            let initial = SIMD3<Float>(atelierHex: infusion.initial)
            data[332] = initial.x
            data[333] = initial.y
            data[334] = initial.z
            data[335] = infusion.age.isFinite ? Float(min(60, max(0, infusion.age))) : 0
            data[336] = .unit(infusion.settling)
            data[337] = .unit(infusion.dose)
        }
        data[338] = Float(placement.left)
        data[339] = Float(placement.right)
        data[340] = Float(placement.rear)
        if let handoff {
            data[341] = handoff.x
            data[342] = handoff.y
            data[343] = Float(activeDecoration)
        }
        if let handShake {
            data[344] = 1
            data[345] = handShake.lift
            data[346] = handShake.pivot.x
            data[347] = handShake.pivot.y
            data[348] = handShake.pivot.z
            data[349] = handShake.tilt
            data[350] = handShake.roll
            data[351] = handShake.speed.x
            data[352] = handShake.speed.y
        }
        if let sweetener {
            data[353] = sweetener.teaspoons
            data[354] = sweetener.pressure
            data[355] = sweetener.damp
        }
        if let illustratedLevel {
            data[47] = rig.bottom + (rig.rim - rig.bottom) * illustratedLevel
            if cue == .stir {
                // A printed step shows the entire short spoon, including
                // its finial, without moving the camera between drawings.
                let view = vessel.camera()
                data[359] = view.y + view.x * 0.54 - rig.depth
            }
        } else if interactive && vessel == .flute {
            data[47] = fluteSurface
        }
        if cue == .stir { spoon(into: &data) }
        if cue == .dose {
            data[40] = droplets.x
            data[41] = droplets.y
            data[42] = droplets.z
            data[46] = droplets.w
        }
        if iceCode > 0 && vessel != .shaker { iceBook?.place(self, into: &data) }
        return data
    }

    /// Invert the integral of πr² from the heel to the serving line.
    /// The inner wall matches tulipRadius in Metal. A sugar cube displaces
    /// only the submerged part of its volume. Once per frame, never per ray.
    var fluteSurface: Float {
        let rig = AtelierVessel.flute.rig
        let belly: Float = 2.52 - rig.bottom
        let radius = rig.outer - 0.024
        let slope: Float = 0.047 / (rig.rim - rig.bottom - belly)
        let top = (rig.rim - rig.bottom) * fill
        guard volume > 0 else { return rig.bottom }
        guard volume < 1 else { return rig.bottom + top }
        let side: Float = 0.246 * cbrt(sugar)
        func capacity(_ height: Float) -> Float {
            let lower = min(height, belly)
            let upper = max(0, height - belly)
            let cone = slope * upper
            let bowl = radius * radius * lower * lower / belly * (1 - lower / (3 * belly))
            let neck = upper * (radius * radius - radius * cone + cone * cone / 3)
            let submerged = min(side, max(0, height - 0.115 * sugar))
            return .pi * (bowl + neck) - side * side * submerged
        }
        let intended = capacity(top) * volume
        var low: Float = 0, high = top
        for _ in 0..<14 {
            let mid = (low + high) * 0.5
            if capacity(mid) < intended { low = mid } else { high = mid }
        }
        return rig.bottom + (low + high) * 0.5
    }

    /// The spoon bowl glides along the glass, its stem leaning inwards toward
    /// a small pivot above the centre. The lip on a wine glass narrows on exit.
    func spoon(into data: inout [Float]) {
        let rig = vessel.rig
        let contact = handStir >= 0 ? handStir : progress.ease(0.016, 0.237) - progress.ease(0.774, 0.990)
        let angle = spoonAngle
        let play: Float = vessel == .wine ? 0.023 : 0.014
        let height =
            rig.depth + (rig.rim + 3.06 - rig.depth) * (1 - contact)
            + play * contact * sin(angle + 0.14)
        let radius = rig.radius - (vessel == .wine ? 0.124 * height.ease(2.38, 2.99) : 0)
        let lean = asin((radius - 0.024) / rig.grip) * (0.31 + 0.69 * contact.ease(0.39, 0.95))
        data[40] = radius * cos(angle)
        data[41] = height
        data[42] = radius * sin(angle)
        data[46] = lean
    }

    var spoonAngle: Float {
        if handStir >= 0 { return 0.624 + rotation }
        let t = min(1, max(0, (progress - 0.232) / 0.543))
        let a: Float = 0.144
        let p = t < a ? 0.5 * t * t / a : t > 1 - a ? 1 - a - 0.5 * (1 - t) * (1 - t) / a : t - 0.5 * a
        return 0.624 + rotation + (vessel == .wine || interactive ? 2 : 4) * .pi * p / (1 - a)
    }
}
