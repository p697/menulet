import Catalog
import Engine
import Foundation
import Ink
import simd

/// Compile one bounded Metal timeline. Special equipment without a dedicated
/// mesh uses a working glass, with quantities and captions from the original score.
struct AtelierSequence: Sendable {
    private struct Liquid: Sendable {
        var level: Float = 0
        var millilitres: Float = 0
        var dashVolume: Float = 0
        var bitter: Float = 0
        var juice: Float = 0
        var layer: Float = 0
        var bubbles: Float = 0
        var tint = SIMD3<Float>(repeating: 1)
    }

    private struct Shot: Sendable {
        var frame: AtelierUniforms
        let start: Double
        let duration: Double
        let before: Liquid
        let after: Liquid
        let onset: Float?
        var incoming: Float = 0
        var outgoing: Float = 0
    }

    private let shots: [Shot]
    private let serve: Double

    init?(_ board: MixingStoryboard) {
        let spec = board.drink
        let look = spec.look
        guard (1...48).contains(board.beats.count), (1...16).contains(board.ingredients.count),
            board.duration <= 3600,
            board.ingredients.allSatisfy({ (0...700).contains($0.millilitres) }),
            board.beats.allSatisfy({ beat in
                // MixingStoryboard.frame walks individual drops. Reject an
                // excessive count before asking it for even the first state.
                if let i = beat.action.ingredient, !board.ingredients.indices.contains(i) { return false }
                if case .dose(_, let count) = beat.action { return (1...12).contains(count) }
                if case .pour(_, let part, _) = beat.action { return (0...1).contains(part) }
                return beat.quantity.isFinite
            }),
            var composition = AtelierUniforms(presentation: spec, live: true),
            board.beats.last?.action == .serve
        else { return nil }
        let serving = composition.vessel
        let source: AtelierVessel = board.shaken ? .shaker : board.usesMixingVessel ? .mixingGlass : serving
        let ids = Set(board.ingredients.map(\.identity))
        let material = Self.material(ids, vessel: serving, rise: look.foamRise)
        let layered = look.layered && material != .sunrise && look.colors.count > 1
        let pigment: AtelierPigment = layered ? .mixture : material
        if layered, let base = look.colors.first { composition.lower = .init(atelierHex: base) }
        if pigment == .mixture && !layered { composition.develop(ids) }
        let decor = composition.decoration
        let states = (0...board.beats.count).map { board.frame(at: board.start(of: $0)) }
        let total = states.last?.liquids.reduce(0) { $0 + $1.serving } ?? 0
        guard total > 0 else { return nil }
        let sideVolume = states.last?.liquids.reduce(0) { $0 + $1.sidecar } ?? 0
        let targetColor = composition.color
        let returning = board.beats.firstIndex { $0.action == .returnToMixing }
        var foamy = false
        var sweetener: AtelierSugar?
        var placed: Float = 0
        var onset: Float?
        var result: [Shot] = []
        result.reserveCapacity(board.beats.count)
        let mintIndex = board.ingredients.firstIndex { $0.identity == "mint" }
        let colors = board.ingredients.map(Self.flow)
        let ingredients = board.ingredients.map { item in
            let id = IngredientID(item.identity)
            return (bitters: Catalog.shared[id]?.kind == .bitters,
                    sparkling: CoastCup.fizzy(id, in: .shared))
        }

        func liquid(_ state: MixingStoryboard.Frame, serving: Bool, vessel: AtelierVessel, sidecar: Bool) -> Liquid {
            var out = Liquid()
            var tint = SIMD3<Float>.zero
            for (i, amounts) in state.liquids.enumerated() {
                let value = Float(sidecar ? amounts.sidecar : serving ? amounts.serving : amounts.mixing)
                if value <= 0 { continue }
                let ingredient = board.ingredients[i]
                let id = ingredient.identity
                out.level += value
                if ingredients[i].bitters { out.dashVolume += value }
                if ingredients[i].sparkling { out.bubbles += value }
                if ["campari", "aperol", "cola", "espresso", "coffee_liqueur"].contains(id) { out.bitter += value }
                if ["orange_juice", "bourbon", "lime_juice", "cream"].contains(id) { out.juice += value }
                if pigment == .sunrise && id == "grenadine" { out.layer += value }
                if sidecar || pigment == .mixture { tint += value * colors[i] }
            }
            if sidecar && out.level > 0 {
                out.tint = tint / out.level
            } else if pigment == .mixture && out.level > 0 {
                let mix = tint / out.level
                out.tint = mix + (targetColor - mix) * (out.level / Float(total)).ease(0.20, 0.99)
            } else {
                out.tint = targetColor
            }
            if layered && serving && !sidecar && out.level > 0 {
                // The shader has two colour bands. Keep the bottom pour in place
                // while the subsequent ingredients build up above it.
                out.layer = min(1, Float(total) / Float(look.colors.count) / out.level)
                out.tint = targetColor
            }
            let capacity: Float = vessel == .shaker ? 188 : vessel == .mixingGlass ? 250 : Float(total)
            let full = sidecar ? Float(max(1, sideVolume)) : capacity
            out.millilitres = out.level
            out.level = min(1.14, out.level / full)
            return out
        }

        for (i, beat) in board.beats.enumerated() {
            let start = board.start(of: i)
            let sidecar = board.target(for: beat) == .sidecar
            var target = board.target(for: beat) == .serving
            var frame = composition
            frame.pigment = pigment
            frame.sweetener = sweetener
            frame.fineStrainer = beat.technique == .doubleStrain
            frame.mint = mintIndex.map { Float(states[i].additions[$0]) } ?? 0
            frame.salt = Float(states[i].rimmed)
            frame.garnish = placed
            if let index = beat.action.ingredient {
                let ingredient = board.ingredients[index]
                frame.flow = colors[index]
                frame.label = AtelierLabels.index(ingredient.identity)
            }
            switch beat.action {
            case .prepare:
                if board.beats.count > 1 {
                    target = [.chill, .rim].contains(board.beats[1].action)
                }
            case .prep(.coffeeFilter), .rest:
                guard ids.contains("espresso") else { break }
                frame.cue = beat.action == .rest ? .restCoffee : .extractCoffee
                target = true
            case .chill:
                frame.cue = .chill
                target = true
            case .rim:
                frame.cue = .rim
                target = true
            case .pour(let index, let part, let measured):
                let item = board.ingredients[index]
                let direct = !measured || item.identity == "espresso" || item.millilitres * part > 120
                frame.cue = direct ? .bottle : .measure
                // The original three-ingredient G&T describes the spoon in
                // its directions, predating the structured technique field.
                let guidedTonic = item.identity == "tonic_water" && ids == ["gin", "tonic_water", "lime"]
                frame.alongSpoon = direct && (beat.technique == .alongSpoon || guidedTonic)
                frame.amount = Float(item.millilitres * part)
                if frame.amount == 0 {
                    frame.cue = .still
                    break
                }
                let charge = !direct && frame.amount > 60 ? frame.amount / 2 : frame.amount
                frame.jetDuration = direct ? 1 + charge * 0.012 : 0.75 + charge * 0.014
                if item.identity == "espresso" { frame.jetDuration = 1.61 }
                if item.identity == "soda_water" && look.foamRise > 0 { frame.jetDuration = 2.54 }
            case .float(let index):
                frame.alongSpoon = pigment != .sunrise
                frame.cue = .bottle
                frame.amount = Float(board.ingredients[index].millilitres)
                frame.jetDuration = 2.19
                onset = Float(start + 0.24 * beat.duration)
            case .dose(_, let count):
                frame.cue = .dose
                frame.amount = Float(count)
            case .add(let index):
                switch board.ingredients[index].identity {
                case "mint": frame.cue = .add
                case "sugar":
                    guard let amount = board.ingredients[index].amount, let portion = AtelierSugar(amount),
                          portion.teaspoons == 0 || (serving.acceptsMint && ids.contains("mint"))
                    else { break }
                    frame.cue = .sugarCube
                    frame.sweetener = portion
                    sweetener = portion
                case "lime" where decor & Garnish.limeWedge.atelierBit != 0:
                    frame.cue = .garnish
                    frame.squeeze = true
                    placed = 1
                default: break
                }
            case .muddle:
                sweetener?.pressure = 1
                frame.cue = .muddle
            case .ice:
                frame.cue = .ice
            case .stir:
                frame.cue = .stir
            case .fitStrainer:
                frame.cue = .fitStrainer
            case .seal: frame.cue = .seal
            case .shake:
                frame.cue = .shake
                foamy = look.foam
            case .unseal: frame.cue = .open
            case .strain, .dump:
                frame.cue = .strain
                frame.strainFromGlass = source == .mixingGlass
                frame.jetDuration = 3.18
                target = true
            case .returnToMixing:
                frame.cue = .returnToMixing
                frame.strainFromGlass = true
                frame.jetDuration = 1.78
                target = false
            case .discardIce:
                frame.cue = .discardIce
                target = returning != nil
            case .garnish:
                target = true
                if placed == 0 && decor & ~Garnish.saltRim.atelierBit != 0 {
                    frame.cue = .garnish
                    placed = decor == AtelierUniforms.mintAndLime ? 2 : 1
                }
            case .serve:
                target = true
                if look.straw && look.foamRise > 0 { frame.cue = .straw }
            case .blend, .whisk, .roll:
                frame.cue = .stir
            case .rinse(let index):
                target = true
                frame.cue = .bottle
                frame.amount = Float(board.ingredients[index].millilitres)
            case .heat, .prep, .decant:
                break
            }
            frame.vessel = target ? serving : source
            if sidecar {
                frame = AtelierUniforms(vessel: .shot)
                frame.pigment = .mixture
                frame.cue = .bottle
                if let index = beat.action.ingredient {
                    frame.amount = Float(board.ingredients[index].millilitres)
                    frame.flow = colors[index]
                    frame.label = AtelierLabels.index(board.ingredients[index].identity)
                }
            }
            if frame.cue == .extractCoffee || frame.cue == .restCoffee
                || (beat.action == .prepare && board.beats.count > 1 && board.beats[1].action == .prep(.coffeeFilter))
            {
                frame.vessel = .espresso
                frame.flow = SIMD3(0.32, 0.105, 0.026)
            }
            // A sprig spent in the shaker stays behind the strainer.
            if target && source != serving {
                frame.mint = 0
                frame.sweetener = nil
            }
            if let returning, i < returning, frame.cue == .strain || frame.cue == .discardIce {
                frame.vessel = .mixingGlass
            }
            if foamy && frame.cue != .shake { frame.foam = 1 }
            let state = frame.cue == .ice ? states[i + 1] : states[i]
            if target && state.servingIce > 0 && serving.acceptsIce {
                frame.ice = spec.ice
            } else if !target && !sidecar && state.mixingIce > 0 {
                frame.ice = .cubes
            }
            let before = liquid(states[i], serving: target, vessel: frame.vessel, sidecar: sidecar)
            let after = liquid(states[i + 1], serving: target, vessel: frame.vessel, sidecar: sidecar)
            if target && look.foam && !board.shaken && frame.cap == 1 {
                frame.foam = before.level.ease(0.64, 0.96)
            }
            if frame.cue == .strain || frame.cue == .returnToMixing {
                frame.amount = Float(states[i + 1].liquids.reduce(0) { $0 + (target ? $1.serving : $1.mixing) })
            }
            if frame.cue == .discardIce {
                // In the first half of a reverse dry shake, the strainer
                // retained the ice. The receiving glass is already clear.
                frame.ice = .none
            }
            var shot = Shot(
                frame: frame, start: start, duration: beat.duration,
                before: before, after: after, onset: onset)
            if let previous = result.last {
                let prior = previous.frame
                if prior.vessel != frame.vessel {
                    let sign: Float = frame.vessel == serving ? 1 : -1
                    result[i - 1].outgoing = sign
                    shot.incoming = -sign
                } else if prior.cue == .measure && frame.cue == .measure {
                    result[i - 1].frame.keepMeasure = true
                    shot.frame.reuseMeasure = true
                }
            }
            result.append(shot)
        }
        guard let last = result.last else { return nil }
        serve = last.start
        shots = result
    }

    /// Binary search over at most 48 events. All values before the current beat
    /// were precomputed, including edits and ingredient substitutions.
    /// `end` closes an excerpt. The glass or shaker standing there then stays on the page: it only makes way when what
    /// takes its place is shown too.
    func frame(at time: Double, until end: Double? = nil) -> AtelierUniforms {
        let time = time.isFinite ? max(0, time) : 0
        var lo = 0
        var hi = shots.count
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if shots[mid].start <= time { lo = mid } else { hi = mid }
        }
        let shot = shots[lo]
        var scene = shot.frame
        var t = Float.unit((time - shot.start) / shot.duration)
        let duration = Float(shot.duration)
        scene.time = Float(min(time, serve + 3))
        scene.bloom = Float(max(-2, min(2.5, (time - serve) * 1.42)))
        scene.layerAge = shot.onset.map { max(0, scene.time - $0) } ?? 0
        if shot.incoming != 0 || shot.outgoing != 0 {
            let turn = min(0.23, 0.29 / duration)
            let arrive = shot.incoming != 0 ? turn : 0
            let stays = end.map { $0 < shot.start + shot.duration } ?? false
            let outgoing = stays ? 0 : shot.outgoing, leave = outgoing != 0 ? turn : 0
            scene.dock = 3.46 * (shot.incoming * (1 - t.ease(0, turn)) + outgoing * t.ease(1 - turn, 1))
            t = min(1, max(0, (t - arrive) / (1 - arrive - leave)))
        }
        var flow = t
        let amount = scene.amount
        let split = scene.cue == .measure && amount > 60
        let second = split && t >= 0.5
        if split {
            scene.amount = amount / 2
            t = 2 * t - (second ? 1 : 0)
            if second { scene.reuseMeasure = true } else { scene.keepMeasure = true }
        }
        if scene.cue == .bottle && scene.cap == 2 {
            if t < 0.17 {
                scene.cue = .settle
                flow = 0
                t /= 0.17
            } else {
                t = (t - 0.17) / 0.83
            }
        }
        scene.progress = t
        switch scene.cue {
        case .measure, .bottle, .strain, .returnToMixing:
            let measured = scene.cue == .measure
            let start: Float = measured ? 2.76 : 0.67
            let recovery: Float = measured ? 0.77 : 0.75
            scene.localTime = (start + scene.jetDuration + recovery) * t
            let rig = scene.vessel.rig
            let gap = (rig.rim - rig.bottom) * (1 - shot.before.level * scene.fill) + (measured ? 1.29 : 0.49)
            let delay = (sqrt(0.87 * 0.87 + 64.8 * max(0, gap)) - 0.87) / 32.4
            let onset = start + delay
            flow = scene.localTime.ease(onset, onset + scene.jetDuration + min(0, 0.22 - delay) * 0.42)
            if split { flow = (flow + (second ? 1 : 0)) * 0.5 }
        case .sugarCube: break
        case .dose:
            // Keep the three GPU slots distinct even for twelve drops.
            // Shorten flight for dense bursts while retaining the ledger's impact times.
            let flight = min(0.13, 0.78 / amount)
            var dose = AtelierDose()
            for i in 0..<Int(amount) {
                let release: Float = 0.37 - flight + Float(i) * 0.48 / amount
                dose.release(i, age: (t - release) / flight, share: 1 / amount)
            }
            scene.droplets = dose.beads
            flow = dose.delivered
        case .muddle:
            scene.localTime = t * 4.6
            scene.sweetener?.pressure = AtelierSugar.crush(at: t)
        case .add: scene.mint = t
        case .rim: scene.salt = t.ease(0.36, 0.64)
        case .garnish:
            scene.garnish = scene.decoration == AtelierUniforms.mintAndLime ? 2 * t : t
            if scene.garnish > 1 { scene.cue = .sprig }
        case .straw: scene.progress = min(1, t / 0.78)
        default: scene.localTime = t * duration
        }
        let a = shot.before
        let b = shot.after
        scene.volume = a.level + flow * (b.level - a.level)
        let millilitres = a.millilitres + flow * (b.millilitres - a.millilitres)
        scene.sweetener?.hydrate(liquid: millilitres, bitters: a.dashVolume + flow * (b.dashVolume - a.dashVolume))
        scene.bitter = a.bitter + flow * (b.bitter - a.bitter)
        scene.juice = a.juice + flow * (b.juice - a.juice)
        scene.layer = a.layer + flow * (b.layer - a.layer)
        let bubbles = a.bubbles + flow * (b.bubbles - a.bubbles)
        scene.fizz = Float(CoastPigment.effervescence(bubbles: Double(bubbles), volume: Double(millilitres)))
        scene.color = a.tint + flow * (b.tint - a.tint)
        return scene
    }

    private static func material(_ ids: Set<String>, vessel: AtelierVessel, rise: Double) -> AtelierPigment {
        if rise > 0 { return .fizz }
        if ids.contains("espresso") && ids.contains("coffee_liqueur") { return .espresso }
        if ids.contains("campari") && ids.contains("sweet_vermouth") { return .rosso }
        if ids.contains("cola") { return .cola }
        if ids.contains("aperol") && ids.contains("prosecco") { return .spritz }
        if ids.contains("orange_juice") && ids.contains("grenadine") { return .sunrise }
        if ids.contains("mint") && vessel == .highball { return .mint }
        if ids.contains("bourbon") && ids.contains("lemon_juice") && vessel == .rocks
            && ids.isDisjoint(with: ["grenadine", "creme_de_cassis"])
        { return .bourbon }
        // The pale citrus scattering model is reserved for clear sours.
        // Lime alone must not turn a red, amber or green coupe grey.
        if ids.contains("lime_juice") && (vessel == .margarita
            || (vessel == .coupe && ids == ["white_rum", "lime_juice", "simple_syrup"]))
        { return .citrus }
        return .mixture
    }

    private static func flow(_ ingredient: MixingStoryboard.Ingredient) -> SIMD3<Float> {
        switch ingredient.identity {
        case "gin", "white_rum", "vodka", "tequila", "soda_water", "tonic_water": SIMD3(0.93, 0.95, 0.92)
        case "campari": SIMD3(0.98, 0.019, 0.002)
        case "sweet_vermouth": SIMD3(0.56, 0.138, 0.03)
        case "coffee_liqueur": SIMD3(0.196, 0.038, 0.006)
        case "espresso": SIMD3(0.32, 0.105, 0.026)
        case "grenadine": SIMD3(0.65, 0.004, 0.017)
        case "aperol": SIMD3(1, 0.11, 0.006)
        case "cola": SIMD3(0.18, 0.049, 0.011)
        case "bourbon": SIMD3(0.78, 0.26, 0.03)
        case "orange_juice": SIMD3(1, 0.41, 0.016)
        case "simple_syrup": SIMD3(0.94, 0.73, 0.36)
        default: .init(atelierHex: ingredient.color)
        }
    }
}

extension AtelierUniforms {
    /// Static plate generation requires an exact match. Live playback maps
    /// unusual glassware to the closest rig and seats supported decorations.
    init?(presentation spec: DrinkSpec, live: Bool = false) {
        let look = spec.look
        guard look.fill.isFinite, let tint = look.colors.last else { return nil }
        if !live {
            guard [.rocks, .highball, .collins, .coupe, .wine, .margarita, .martini, .nickAndNora, .flute, .shot]
                    .contains(spec.glass),
                ![.hot, .sphere].contains(spec.ice),
                spec.garnish.count <= 2, spec.garnish.allSatisfy({ $0.atelierBit != 0 }),
                !look.straw || look.foamRise > 0
            else { return nil }
        }
        self.init(vessel: AtelierVessel(spec.glass))
        variation = Float(spec.seed & 65535) / 65536
        fill = .unit(look.fill)
        color = .init(atelierHex: tint)
        if !look.layered, look.colors.count > 1, let base = look.colors.first {
            color += (SIMD3<Float>(atelierHex: base) - color) * 0.47
        }
        cap = look.foamRise > 0 ? 2 : look.foam ? 1 : 0
        straw = look.straw
        decoration = spec.garnish.reduce(0) { $0 | $1.atelierBit }
        // These pairs have independently modelled, non-intersecting seats.
        if !live && spec.garnish.count == 2 {
            let twist = Garnish.orangeTwist.atelierBit
            let rim = Garnish.saltRim.atelierBit
            let mint = Garnish.mint.atelierBit
            let lime = Garnish.limeWheel.atelierBit
            let cherry = Garnish.cherry.atelierBit
            let pineapple = Garnish.pineapple.atelierBit
            guard [
                mint | lime, twist | cherry, Garnish.orangeSlice.atelierBit | cherry,
                pineapple | cherry, pineapple | Garnish.limeWedge.atelierBit, pineapple | mint,
                rim | Garnish.limeWedge.atelierBit, rim | lime, rim | Garnish.berries.atelierBit,
            ].contains(decoration) else { return nil }
        }
        zest = spec.garnish.reduce(0) { $0 | $1.atelierFinish }
        if let sides = look.garnishSides {
            for item in spec.garnish { placement.seat(item, preferred: sides[item.rawValue] ?? 0) }
        }
    }

    /// Some older cards have a near-white default tint even for mashed fruit
    /// or coloured liqueurs. Account for their pigment in the final wash, in
    /// both live and printed editions, without changing the volume ledger.
    mutating func develop(_ ingredients: Set<String>) {
        let chroma = color.max() - color.min()
        if chroma < 0.36 {
            let stain: (String, Float)?
            if ingredients.contains("strawberry") {
                stain = ("#C92F51", 0.62)
            } else if ingredients.contains("blackberries") || ingredients.contains("creme_de_cassis") {
                stain = ("#692545", 0.55)
            } else if ingredients.contains("grenadine") {
                stain = ("#CF2444", 0.44)
            } else if ingredients.contains("campari") {
                stain = ("#E23A1A", 0.42)
            } else if ingredients.contains("creme_de_menthe") {
                stain = ("#51B981", 0.57)
            } else {
                stain = nil
            }
            if let (hex, strength) = stain {
                color += (SIMD3<Float>(atelierHex: hex) - color) * strength
            }
        }
        if !ingredients.isDisjoint(with: ["milk", "coconut_milk", "cream", "irish_cream", "yogurt", "condensed_milk"]) {
            suspension = 0.86
        } else if !ingredients.isDisjoint(with: ["egg", "egg_white", "orgeat", "pineapple_juice", "tomato_juice"]) {
            suspension = 0.42
        }
    }
}
