import Catalog

/// Three constraints, evaluated on the last committed glass. Every valid combination
/// in the cabinet is eligible, including ingredients that aren't on the suggested tray.
public struct CoastLetterMatch: Equatable, Sendable {
    public static let minimum: Double = 45
    public let met: Set<CoastLetter.Wish>
    public let ready: Bool
    public let enough: Bool

    public init(_ letter: CoastLetter, cup: CoastCup, catalog: Catalog) {
        met = Set(letter.needs.filter { Self.matches($0, cup: cup, catalog: catalog) })
        enough = cup.volume >= Self.minimum
        ready = enough && met.count == letter.needs.count
    }

    /// Prefer a ready glass. Otherwise a visitor can ask to change one
    /// thing on their own copy. Earlier choices leave the liquid alone.
    public enum Visit: Equatable, Sendable {
        case taste(CoastLetter)
        case variation(CoastLetter)
    }

    private static let preference = ["mint", "coffeeBeans", "limeWheel", "stir", "grenadine", "soda_water"]

    /// Evaluated once at service. At most six visitors and one legal move
    /// per candidate, independent of the number of drinks in the journal.
    public static func visit(for cup: CoastCup, catalog: Catalog, answered: Set<String>,
                             busy: (CoastLetter) -> Bool) -> Visit? {
        guard cup.volume >= minimum else { return nil }
        var choice: CoastLetter?
        var best = preference.count
        for letter in CoastLetter.all where !answered.contains(letter.id) {
            let match = Self(letter, cup: cup, catalog: catalog)
            if match.ready { return .taste(letter) }
            guard match.met.count == 2, !busy(letter),
                  let index = preference.firstIndex(of: letter.twist.key), index < best,
                  canFinish(letter, from: cup, catalog: catalog) else { continue }
            choice = letter
            best = index
        }
        return choice.map(Visit.variation)
    }

    private static func canFinish(_ letter: CoastLetter, from original: CoastCup, catalog: Catalog) -> Bool {
        var copy = original
        let key = letter.twist.key
        let move: CoastCup.Move
        if key == "stir" {
            move = .mix(.stir)
        } else if let fruit = Garnish(rawValue: key) {
            guard letter.tray.contains(key) else { return false }
            move = .garnish(fruit)
        } else {
            let id = IngredientID(key)
            guard letter.tray.contains(key), original.amount(id) == 0,
                  let item = catalog[id], catalog.alcoholFraction(of: id) == 0 else { return false }
            let ml = CoastCup.portion(for: item)
            guard ml <= copy.remaining else { return false }
            move = .pour(id, ml)
        }
        guard (try? copy.apply(move, in: catalog)) != nil,
              copy.ice == original.ice, original.garnishes.allSatisfy(copy.garnishes.contains) else { return false }
        return Self(letter, cup: copy, catalog: catalog).ready
    }

    private static func matches(_ wish: CoastLetter.Wish, cup: CoastCup, catalog: Catalog) -> Bool {
        func has(_ kinds: Set<IngredientID>) -> Bool { cup.measures.contains { kinds.contains($0.id) } }
        let coffee: Set<IngredientID> = ["espresso", "coffee", "coffee_liqueur"]
        let dairy: Set<IngredientID> = ["cream", "milk", "coconut_cream", "coconut_milk"]
        let beforeMixing = cup.measures.prefix(cup.mixedCount)
        switch wish {
        case .tea: return cup.measures.contains { catalog[$0.id]?.kind == .tea }
        case .bubbles: return cup.hasBubbles(in: catalog)
        case .zero:
            return !cup.measures.isEmpty && cup.measures.allSatisfy { catalog.alcoholFraction(of: $0.id) == 0 }
        case .fruit: return cup.measures.contains { catalog[$0.id]?.kind == .juice }
        case .layers: return cup.layer != nil
        case .ice: return cup.hasIce
        case .coffee: return has(coffee)
        case .shake: return cup.technique == .shake && beforeMixing.contains { coffee.contains($0.id) }
        case .beans: return cup.garnishes.contains(.coffeeBeans)
        case .mint: return cup.mint != nil || cup.garnishes.contains(.mint)
        case .citrus:
            return has(["lemon_juice", "lime_juice", "orange_juice", "grapefruit_juice"]) ||
                cup.garnishes.contains { [.orangeSlice, .orangeWheel, .orangeTwist, .limeWheel, .limeWedge, .limeTwist,
                                          .lemonWheel, .lemonWedge, .lemonTwist, .grapefruitSlice, .grapefruitTwist].contains($0) }
        case .cream: return has(dairy)
        case .stir:
            return cup.technique == .stir && beforeMixing.contains { coffee.contains($0.id) }
                && beforeMixing.contains { dairy.contains($0.id) }
        case .purple:
            guard cup.amount("pea_tea") >= 30, cup.amount("lemon_juice") + cup.amount("lime_juice") >= 5 else { return false }
            let rgb = Int(CoastPigment(cup, catalog: catalog).upper.dropFirst(), radix: 16) ?? 0
            let g = (rgb >> 8) & 255
            return (rgb >> 16) > g && (rgb & 255) > g
        }
    }
}
