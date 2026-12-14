import Catalog
import Foundation

/// A guest cares about the drink, not about following a predetermined button sequence.
/// Only order-dependent techniques (layering, stirring before a float) examine order.
public struct CoastService: Equatable, Sendable {
    public enum Correction: Equatable, Sendable {
        case glass, extra, reduce(IngredientID), layer, ice, preparation

        public var message: String {
            switch self {
            case .glass: CoastOrder.tr("请用另一只杯子。")
            case .extra: CoastOrder.tr("杯里多了一味。想保留这杯创作吗？")
            case .reduce: CoastOrder.tr("用量有点多，点数字可以调。")
            case .layer: CoastOrder.tr("替我留住这两层颜色。")
            case .ice: CoastOrder.tr("先把冰放进去。")
            case .preparation: CoastOrder.tr("这一杯还有点不同。")
            }
        }
    }

    public let completed: Int
    public let next: CoastOrder.Step?
    public let nextIsFloat: Bool
    public let correction: Correction?
    /// A single reversible edit to unblock the next technique, applied only on request.
    public let setAside: CoastCup.Move?
    public var ready: Bool { next == nil && correction == nil }

    public static func tolerance(_ target: Double) -> Double { min(0.4 * target, max(2, 0.18 * target)) }

    public init(order: CoastOrder, cup: CoastCup) {
        let goals = (order.start.map { [$0] } ?? []) + order.steps
        let last = goals.last { $0.ml != nil }?.key
        let layer = last.flatMap { ["grenadine", "cream"].contains($0) ? IngredientID($0) : nil }
        self.init(cup: cup, goals: goals, glass: order.glass, ice: order.ice, layer: layer, prepared: order.start)
    }

    public init(practice: CoastPractice, cup: CoastCup) {
        self.init(cup: cup, goals: practice.steps, glass: practice.target.glass,
                  ice: practice.target.ice, layer: practice.target.layer, prepared: nil, target: practice.target)
    }

    private init(cup: CoastCup, goals: [CoastOrder.Step], glass: Glassware, ice: Ice,
                 layer: IngredientID?, prepared: CoastOrder.Step?, target: CoastCup? = nil) {
        let liquids = goals.filter { $0.ml != nil }
        var met = 0
        var needed: CoastOrder.Step?
        var fix: Correction?
        var remove: CoastCup.Move?
        if glass != cup.glass { fix = .glass }
        else if let extra = cup.measures.last(where: { row in !liquids.contains { $0.key == row.id.rawValue } }) {
            fix = .extra
            remove = .measure(extra.id, 0)
        } else if cup.sugar != nil && cup.sugar?.amount != target?.sugar?.amount {
            fix = .extra
            remove = .sugar(nil)
        }
        var pendingKeys = Set<IngredientID>()
        var needsMixing = false
        var needsShaking = false
        for step in goals {
            let done: Bool
            if let amount = step.ml {
                let id = IngredientID(step.key)
                let actual = cup.amount(id)
                let diff = actual - amount
                if diff > Self.tolerance(amount) && fix == nil { fix = .reduce(id) }
                done = abs(diff) <= Self.tolerance(amount)
                pendingKeys.insert(id)
            } else if step.key == "mintLeaves" {
                done = cup.mint != nil
            } else if step.key == "sugarCube" || step.key == "sugarSpoon" {
                done = cup.sugar?.key == step.key && cup.sugar?.amount == target?.sugar?.amount
            } else if step.key == "muddle" {
                done = (cup.mint?.pressed == true || cup.sugar?.pressed == true)
                    && (target?.mint == nil || cup.mint?.pressed == true)
                    && (target?.sugar == nil || cup.sugar?.pressed == true)
            } else if step.key == "ice" {
                done = cup.ice == ice
            } else if step.key == "stir" || step.key == "shake" {
                let mixed = Set(cup.measures.prefix(cup.mixedCount).map(\.id))
                done = step.key == cup.technique?.rawValue && pendingKeys.isSubset(of: mixed)
                needsMixing = !done
                needsShaking = !done && step.key == "shake"
            } else {
                done = cup.garnishes.contains { $0.rawValue == step.key }
            }
            if done {
                if step != prepared { met += 1 }
            } else if needed == nil {
                needed = step
            }
        }
        if prepared != nil && cup.ice != ice && fix == nil { fix = .ice }
        if fix == nil {
            if let layer, cup.amount(layer) > 0,
               cup.layer != layer || needsMixing || (needed?.ml != nil && needed?.key != layer.rawValue) {
                // The base must be finished before the float. Do not tell
                // someone to destroy the layer they can already see.
                fix = .layer
                remove = .measure(layer, 0)
            } else if needsShaking, let fizzy = cup.measures.last(where: { CoastCup.fizzy($0.id, in: .shared) }) {
                fix = .preparation
                remove = .measure(fizzy.id, 0)
            } else if let needed, ["muddle", "mintLeaves", "sugarCube", "sugarSpoon"].contains(needed.key) {
                if cup.hasIce { remove = .ice(.none) }
                else if let garnish = cup.obstruction { remove = .remove(garnish) }
                else if cup.volume > 60, let last = cup.measures.last { remove = .measure(last.id, 0) }
                if remove != nil { fix = .preparation }
            }
        }
        // A completed exercise and its stamp use the same rule. An extra garnish
        // or technique is still a valid personal variation, not an exact exercise.
        if let target, fix == nil {
            if target.ice == .none && cup.hasIce { fix = .ice }
            else if let extra = cup.garnishes.last(where: { !target.garnishes.contains($0) }) {
                fix = .extra
                remove = .remove(extra)
            } else if cup.mint != nil && target.mint == nil {
                fix = .extra
                remove = .leaves(0)
            } else if needed == nil && (cup.technique != target.technique || cup.mint != target.mint
                                      || cup.sugar != target.sugar || cup.layer != target.layer) {
                fix = .preparation
            }
        }
        let available = goals.count - (prepared == nil ? 0 : 1)
        completed = fix == nil ? met : min(met, max(0, available - 1))
        next = needed
        nextIsFloat = fix == nil && layer != nil && layer?.rawValue == needed?.key
        correction = fix
        setAside = remove
    }
}

/// One-handed measuring. The flow is continuous and slows near the target for a generous
/// release window. No timer or frame counter participates, even on a busy or 30 Hz device.
public enum CoastFlow {
    public static let approach = 0.24
    public static let withdrawal = 0.29

    public static func heldVolume(elapsed: Double, aim: Double, room: Double) -> Double {
        guard elapsed.isFinite, aim.isFinite, room.isFinite, aim > 0, room > 0 else { return 0 }
        let t = max(0, elapsed - approach)
        let rate = min(65, max(3, aim / 0.94))
        let near = aim * 0.85
        let t1 = near / rate
        let t2 = t1 + 0.58
        let result: Double
        if t < t1 { result = t * rate }
        else if t < t2 { result = near + aim * 0.30 * ((t - t1) / (t2 - t1)) }
        else { result = aim * 1.15 + (t - t2) * max(rate, 18) }
        return min(result, room)
    }

    /// Inverse of the three flow segments. Stop at capacity, including when
    /// room runs out inside the slower band or with only a few drops left.
    public static func time(to volume: Double, aim: Double) -> Double {
        guard volume.isFinite, aim.isFinite, volume > 0, aim > 0 else { return 0 }
        let rate = min(65, max(3, aim / 0.94))
        let near = aim * 0.85, far = aim * 1.15
        if volume <= near { return approach + volume / rate }
        let t1 = approach + near / rate
        if volume <= far { return t1 + 0.58 * (volume - near) / (far - near) }
        return t1 + 0.58 + (volume - far) / max(rate, 18)
    }

    public static func release(_ amount: Double, aim: Double, room: Double) -> Double {
        guard room > 0, amount > 0 else { return 0 }
        if abs(amount - aim) <= max(0.42, 0.12 * aim) { return min(aim, room) }
        return min(room, max(1, amount.rounded()))
    }
}

/// Local progression is bounded by the twelve published orders. Award skill for technique,
/// never for consuming a drink or for adding more alcohol.
public struct CoastCollection: Codable, Equatable, Sendable {
    public struct Stamp: OptionSet, Codable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let served = Self(rawValue: 1)
        public static let measured = Self(rawValue: 2)
        public static let fromMemory = Self(rawValue: 4)
    }

    private var stamps: [String: Stamp] = [:]
    public init() {}
    public func stamp(for order: CoastOrder) -> Stamp { stamps[order.id, default: []] }
    public var servedCount: Int { CoastOrder.all.filter { stamp(for: $0).contains(.served) }.count }
    public var firstUnserved: CoastOrder? { CoastOrder.all.first { !stamp(for: $0).contains(.served) } }

    @discardableResult
    public mutating func serve(_ order: CoastOrder, cup: CoastCup, measured: Bool, fromMemory: Bool) -> Stamp {
        guard CoastService(order: order, cup: cup).ready else { return [] }
        let old = stamp(for: order)
        var stamp = old.union(.served)
        if measured { stamp.insert(.measured) }
        if fromMemory { stamp.insert(.fromMemory) }
        stamps[order.id] = stamp
        return stamp.subtracting(old)
    }

    public func after(_ order: CoastOrder) -> CoastOrder? {
        let all = CoastOrder.all
        guard let i = all.firstIndex(where: { $0.id == order.id }) else { return firstUnserved }
        return all.dropFirst(i + 1).first { !stamp(for: $0).contains(.served) }
            ?? firstUnserved ?? all[(i + 1) % all.count]
    }
}
