import Foundation

/// Editorial preparation data, independent of UI language and rendering. Recipe text remains the
/// source of instructions; this score says which ingredient/tool acts during each written step.
public struct PreparationProgram: Codable, Sendable, Hashable {
    public enum Vessel: String, Codable, Sendable {
        case serving, shaker, mixingGlass, blender, saucepan, bowl, pitcher
    }
    public enum Destination: String, Codable, Sendable { case mixing, serving, sidecar }
    public enum Kind: String, Codable, Sendable {
        case pour, dose, add, float, rinse, rim, ice, seal, shake, open, fitStrainer, strain, dump,
            stir, muddle
        case blend, heat, whisk, roll, rest, chill, returnToMixing, discardIce, garnish, prep, decant
    }
    public enum Technique: String, Codable, Sendable {
        case coffeeFilter, coolAndStrain, cutFruit, discardMeltwater, returnPulp, rinseTool
        case simmerSpices, strainSolids, swirlGlass, warmMilk, whipCream, whipEggWhite
        case coffeeDrip, cool, refrigerate, simmer, soak, steep, chillGlass, warmGlass
        case doubleStrain, alongSpoon, swizzle, caramelize, taste, peel, straw, clapHerb
    }
    public struct Operation: Codable, Sendable, Hashable {
        public let kind: Kind
        public let vessel: Vessel?
        public let ingredient: Int?
        public let target: Destination?
        public let portion: Double?
        public let step: Int
        public let measured: Bool?
        /// A preparation sub-action (cut, steep, whip, cool), not free-form rendering instructions.
        public let technique: Technique?
    }
    public let vessel: Vessel
    public let garnishes: [Garnish]?
    public let servingStep: Int?
    public let signature: String
    public let operations: [Operation]

    /// Detect stale authored choreography when recipe steps or ingredient identities change.
    /// Amounts are deliberately excluded: a saved ratio can reuse the same physical method.
    public static func signature(for recipe: Recipe) -> String {
        let fields =
            [recipe.method.rawValue, recipe.glass.rawValue, recipe.ice.rawValue]
            + recipe.items.map { "\($0.ingredient.rawValue):\($0.amount.unit.rawValue)" }
            + recipe.canonicalSteps + recipe.garnish.map(\.rawValue)
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in fields.joined(separator: "\n").utf8 {
            hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }

    public static let bundled: [String: PreparationProgram] = {
        guard let url = Bundle.module.url(forResource: "mixing-programs", withExtension: "json") else {
            preconditionFailure("Missing bundled preparation programs")
        }
        do {
            return try JSONDecoder().decode(
                [String: PreparationProgram].self, from: Data(contentsOf: url))
        } catch { preconditionFailure("Invalid bundled preparation programs: \(error)") }
    }()
}
