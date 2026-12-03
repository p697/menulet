import Catalog
import Foundation

/// A finite, seekable demonstration. Seconds describe the film, never the user's real preparation timer.
public struct MixingStoryboard: Sendable, Hashable {
    public struct Ingredient: Sendable, Hashable {
        public let name: String
        public let measure: String
        public let vessel: VesselShape
        public let color: String
        public let isSolid: Bool
        public let identity: String
        public let pieceCount: Int?
        public let millilitres: Double
        public let amount: Amount?

        public init(
            name: String, measure: String, vessel: VesselShape, color: String, millilitres: Double,
            isSolid: Bool = false, identity: String = "", pieceCount: Int? = nil, amount: Amount? = nil
        ) {
            self.isSolid = isSolid
            self.identity = identity
            self.pieceCount = pieceCount
            self.name = name
            self.measure = measure
            self.vessel = vessel
            self.color = color
            self.millilitres = millilitres
            self.amount = amount
        }
    }

    public enum Action: Sendable, Hashable {
        case prepare
        case pour(Int, portion: Double, measured: Bool)
        case add(Int)
        case dose(Int, count: Int)
        case fitStrainer
        case float(Int)
        case rinse(Int)
        case rim
        case blend
        case heat
        case whisk
        case roll
        case rest
        case chill
        case returnToMixing
        case discardIce
        case dump
        case decant(PreparationProgram.Vessel)
        case prep(PreparationProgram.Technique)
        case ice
        case seal
        case shake
        case unseal
        case muddle
        case stir
        case strain
        case garnish
        case serve

        public var ingredient: Int? {
            switch self {
            case .pour(let index, _, _), .add(let index), .dose(let index, _), .float(let index), .rinse(let index):
                index
            default: nil
            }
        }
    }

    public struct Beat: Sendable, Hashable {
        public let action: Action
        public let duration: Double
        /// The corresponding, zero-based recipe step; preparation and presentation have none.
        public let step: Int?
        public let caption: String
        public let detail: String
        public let target: PreparationProgram.Destination?
        public let technique: PreparationProgram.Technique?
        public let quantity: Double
        public let consumedIngredient: Int?

        public init(
            _ action: Action, duration: Double, step: Int?, caption: String, detail: String = "",
            target: PreparationProgram.Destination? = nil, technique: PreparationProgram.Technique? = nil,
            quantity: Double = 1, consumedIngredient: Int? = nil
        ) {
            self.action = action
            self.duration = duration
            self.step = step
            self.caption = caption
            self.detail = detail
            self.target = target
            self.technique = technique
            self.quantity = quantity
            self.consumedIngredient = consumedIngredient
        }
    }

    public struct Stage: Sendable, Hashable, Identifiable {
        public let id: Int
        public let title: String
        public let start: Double
        /// Exclusive except for the final stage, whose end is the film's duration.
        public let end: Double

        public init(id: Int, title: String, start: Double, end: Double) {
            self.id = id
            self.title = title
            self.start = start
            self.end = end
        }
    }

    /// The same ingredient's millilitres in each vessel. Solids have zero in all four locations.
    public struct Liquid: Sendable, Hashable {
        public let source: Double
        public let measure: Double
        public let mixing: Double
        public let serving: Double
        public let sidecar: Double
        public let discarded: Double

        public init(
            source: Double, measure: Double, mixing: Double, serving: Double, sidecar: Double = 0, discarded: Double = 0
        ) {
            self.source = source
            self.measure = measure
            self.mixing = mixing
            self.serving = serving
            self.sidecar = sidecar
            self.discarded = discarded
        }
    }

    /// Demonstration timing, including the lift and controlled finish (not the recipe's full shake time).
    public static let shakeDuration = 5.4
    /// The renderer uses these exact windows for both the visible stream and the vessel's pose.
    public static let measuredFill: ClosedRange<Double> = 0.22...0.43
    public static let measuredEmpty: ClosedRange<Double> = 0.56...0.78
    public static let directPour: ClosedRange<Double> = 0.30...0.78
    public static let unsealLift: ClosedRange<Double> = 0.10...0.45
    public static let rinseFill: ClosedRange<Double> = 0.18...0.32
    public static let rinseDrain: ClosedRange<Double> = 0.75...0.85
    public static let strainPour: ClosedRange<Double> = 0.38...0.80

    public struct Frame: Sendable, Hashable {
        public let beat: Int
        public let progress: Double
        public let amounts: [Double]
        public let liquids: [Liquid]
        public let ice: Double
        public let sealed: Double
        public let strained: Double
        public let garnished: Double
        public let presented: Double
        public let additions: [Double]
        public let mixingIce: Double
        public let servingIce: Double
        public let rimmed: Double
    }

    public let ingredients: [Ingredient]
    public let beats: [Beat]
    public let stages: [Stage]
    public let beatStarts: [Double]
    public let duration: Double
    public let drink: DrinkSpec
    public let vessel: PreparationProgram.Vessel
    public var shaken: Bool { vessel == .shaker }
    public var usesMixingVessel: Bool { vessel != .serving }
    public var hasSidecar: Bool { beats.contains { $0.target == .sidecar } }
    public func target(for beat: Beat) -> PreparationProgram.Destination {
        beat.target ?? (usesMixingVessel ? .mixing : .serving)
    }

    public init(
        ingredients: [Ingredient], beats: [Beat], drink: DrinkSpec, shaken: Bool, stages: [Stage] = [],
        vessel: PreparationProgram.Vessel? = nil
    ) {
        precondition(!beats.isEmpty && beats.allSatisfy { $0.duration.isFinite && $0.duration > 0 })
        precondition(ingredients.allSatisfy { $0.millilitres.isFinite && $0.millilitres >= 0 })
        let duration = beats.reduce(0) { $0 + $1.duration }
        let stages = stages.isEmpty ? [Stage(id: 0, title: beats[0].caption, start: 0, end: duration)] : stages
        precondition(stages.first?.start == 0 && stages.last?.end == duration)
        precondition(
            stages.enumerated().allSatisfy { index, stage in
                stage.id == index && stage.start.isFinite && stage.end.isFinite && stage.start < stage.end
                    && (index == 0 || stages[index - 1].end == stage.start)
            })
        self.duration = duration
        var offset = 0.0
        self.beatStarts = beats.map { beat in
            defer { offset += beat.duration }
            return offset
        }
        self.ingredients = ingredients
        self.beats = beats
        self.stages = stages
        self.drink = drink
        self.vessel = vessel ?? (shaken ? .shaker : .serving)
    }

    public func vessel(at time: Double) -> PreparationProgram.Vessel {
        var current = vessel
        for index in beats.indices where start(of: index) + beats[index].duration <= time {
            if case .decant(let destination) = beats[index].action { current = destination }
        }
        return current
    }

    public func stage(at time: Double) -> Int {
        let time = time.isFinite ? min(max(time, 0), duration) : 0
        return stages.first(where: { time < $0.end })?.id ?? stages[stages.count - 1].id
    }

    public func start(of beat: Int) -> Double {
        beat >= beats.count ? duration : beatStarts[max(0, beat)]
    }

    public func interval(forStep step: Int) -> ClosedRange<Double>? {
        guard let first = beats.firstIndex(where: { $0.step == step }),
            let last = beats.lastIndex(where: { $0.step == step })
        else { return nil }
        // A closed excerpt stops just before the next beat, not on the next recipe step's opening frame.
        return start(of: first)...(start(of: last) + beats[last].duration - 0.000_001)
    }

    /// Reconstructed from the beginning, so pausing, seeking and backgrounding can never pour twice.
    public func frame(at time: Double) -> Frame {
        let time = time.isFinite ? min(max(time, 0), duration) : 0
        var elapsed = 0.0
        var index = beats.count - 1
        var progress = 1.0
        var liquids = ingredients.map { Liquid(source: $0.millilitres, measure: 0, mixing: 0, serving: 0) }
        var ice = 0.0
        var sealed = 0.0
        var strained = 0.0
        var garnished = 0.0
        var presented = 0.0
        var mixingIce = 0.0
        var servingIce = 0.0
        var rimmed = 0.0
        var additions = Array(repeating: 0.0, count: ingredients.count)
        for (i, beat) in beats.enumerated() {
            let remaining = time - elapsed
            let p = min(max(remaining / beat.duration, 0), 1)
            let eased = Self.ease(p)
            let destination = target(for: beat)
            func deliver(_ item: Int, portion: Double, measured: Bool, window: ClosedRange<Double>? = nil) {
                guard liquids.indices.contains(item), portion.isFinite else { return }
                let prior = liquids[item]
                let quantity = min(prior.source, ingredients[item].millilitres * min(max(portion, 0), 1))
                let withdrawn =
                    quantity * Self.transfer(p, during: window ?? (measured ? Self.measuredFill : Self.directPour))
                let delivered =
                    quantity * Self.transfer(p, during: window ?? (measured ? Self.measuredEmpty : Self.directPour))
                liquids[item] = Liquid(
                    source: prior.source - withdrawn, measure: prior.measure + withdrawn - delivered,
                    mixing: prior.mixing + (destination == .mixing ? delivered : 0),
                    serving: prior.serving + (destination == .serving ? delivered : 0),
                    sidecar: prior.sidecar + (destination == .sidecar ? delivered : 0),
                    discarded: prior.discarded)
                additions[item] = min(
                    1, additions[item] + portion * Self.transfer(p, during: window ?? Self.directPour))
            }
            if let item = beat.consumedIngredient, liquids.indices.contains(item) {
                let prior = liquids[item]
                let used = prior.source * eased
                liquids[item] = Liquid(
                    source: prior.source - used, measure: prior.measure, mixing: prior.mixing, serving: prior.serving,
                    sidecar: prior.sidecar, discarded: prior.discarded + used)
                additions[item] = eased
            }
            switch beat.action {
            case .pour(let item, let portion, let measured): deliver(item, portion: portion, measured: measured)
            case .dose(let item, let count):
                let portion = 1 / Double(max(1, count))
                for drop in 0..<max(1, count) {
                    let arrival = 0.37 + Double(drop) * 0.48 / Double(max(1, count))
                    deliver(item, portion: portion, measured: false, window: arrival...(arrival + 0.045))
                }
            case .float(let item): deliver(item, portion: 1, measured: false)
            case .rinse(let item):
                if liquids.indices.contains(item) {
                    let prior = liquids[item]
                    let quantity = prior.source
                    let drawn = quantity * Self.transfer(p, during: Self.rinseFill)
                    let drained = quantity * Self.transfer(p, during: Self.rinseDrain)
                    liquids[item] = Liquid(
                        source: prior.source - drawn, measure: prior.measure, mixing: prior.mixing,
                        serving: prior.serving + drawn - drained, sidecar: prior.sidecar,
                        discarded: prior.discarded + drained)
                    additions[item] = Self.transfer(p, during: Self.rinseFill)
                }
            case .add(let item):
                deliver(item, portion: beat.quantity, measured: false, window: 0.25...0.75)
            case .ice:
                ice = eased
                if destination == .mixing {
                    mixingIce = min(1, mixingIce + eased * beat.quantity)
                } else {
                    servingIce = min(1, servingIce + eased * beat.quantity)
                }
            case .discardIce: mixingIce *= 1 - eased
            case .seal: sealed = eased
            case .unseal: sealed *= 1 - Self.transfer(p, during: Self.unsealLift)
            case .strain, .dump:
                strained = Self.transfer(p, during: Self.strainPour)
                sealed = 0
                liquids = liquids.map { prior in
                    let transferred = prior.mixing * strained
                    return Liquid(
                        source: prior.source, measure: prior.measure,
                        mixing: prior.mixing - transferred, serving: prior.serving + transferred,
                        sidecar: prior.sidecar, discarded: prior.discarded)
                }
                if beat.action == .dump {
                    servingIce += mixingIce * strained
                    mixingIce *= 1 - strained
                }
            case .returnToMixing:
                liquids = liquids.map { prior in
                    let transferred = prior.serving * Self.transfer(p, during: Self.strainPour)
                    return Liquid(
                        source: prior.source, measure: prior.measure,
                        mixing: prior.mixing + transferred, serving: prior.serving - transferred,
                        sidecar: prior.sidecar, discarded: prior.discarded)
                }
            case .rim: rimmed = eased
            case .garnish: garnished = eased
            case .serve: presented = eased
            default: break
            }
            if time < elapsed + beat.duration || i == beats.count - 1 {
                index = i
                progress = p
                break
            }
            elapsed += beat.duration
        }
        let amounts = zip(ingredients, liquids).map { ingredient, liquid in
            ingredient.millilitres > 0
                ? (liquid.mixing + liquid.serving + liquid.sidecar + liquid.discarded) / ingredient.millilitres : 0
        }
        return Frame(
            beat: index, progress: progress, amounts: amounts, liquids: liquids, ice: ice,
            sealed: sealed, strained: strained, garnished: garnished, presented: presented, additions: additions,
            mixingIce: mixingIce, servingIce: servingIce, rimmed: rimmed)
    }

    public static func rollingPortion(_ progress: Double) -> Double {
        transfer(progress, during: 0.16...0.39) * (1 - transfer(progress, during: 0.66...0.89))
    }

    private static func transfer(_ progress: Double, during window: ClosedRange<Double>) -> Double {
        ease(unit(progress, from: window.lowerBound, to: window.upperBound))
    }

    public static func unit(_ value: Double, from: Double, to: Double) -> Double {
        min(max((value - from) / max(to - from, 0.0001), 0), 1)
    }

    public static func ease(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
