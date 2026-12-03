import Catalog
import Engine
import Ink

/// One recipe-bound score, consumed by the full film and the step player. All bundled recipes
/// use the same ingredient ledger, vessel model, action clips and rendering pipeline.
public struct MixingPlan: Sendable, Hashable {
    public let name: String
    public let storyboard: MixingStoryboard

    init(name: String, storyboard: MixingStoryboard) {
        self.name = name
        self.storyboard = storyboard
    }

    public init?(recipe: Recipe, lines: [LineMatch], catalog: Catalog) {
        guard let plan = Self.catalogPlan(recipe: recipe, lines: lines, catalog: catalog) else { return nil }
        self = plan
    }

    static func recognizesSteps(of recipe: Recipe, reference: Recipe) -> Bool {
        if recipe.canonicalSteps == reference.canonicalSteps { return true }
        guard recipe.isPersonal else { return false }
        // Saving a personal ratio freezes the visible language. A language switch must not remove
        // its film; edited instructions must not inherit a score for a different preparation.
        for language in L10n.languages {
            for unit in [VolumeUnit.millilitres, .ounces] {
                let steps = L10n.$override.withValue(language.id) {
                    VolumeUnit.$override.withValue(unit) { reference.steps }
                }
                if recipe.canonicalSteps == steps { return true }
            }
        }
        return false
    }
}
