import Catalog
import Engine
import Foundation
import Ink

/// One drink's measures adjusted for this time only ("这次换一下", "核对用量"): how many glasses, each line's amount
/// and unit, the bottle it comes from, something else in its place, an optional line left out. The recipe and the
/// cabinet never change; the user can also keep it as their own version.
public struct MeasureDraft: Hashable, Sendable {
    public var items: [EditableMeasure]
    /// Optional lines left out this time.
    public var skipped: Set<EditableMeasure.ID> = []
    public var servings: Int
    /// Also keep it as the user's own version, preferred from then on.
    public var savesVersion = false
    public let original: RecipeSnapshot

    public init(_ snapshot: RecipeSnapshot) {
        original = snapshot
        servings = snapshot.servings
        items = snapshot.recipe.items.map { EditableMeasure($0, brand: snapshot.brands[$0.ingredient.rawValue] ?? "") }
    }

    /// Something else goes in on this line; the old one's brand and note go with it.
    public mutating func replace(_ id: EditableMeasure.ID, with ingredient: IngredientID) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].ingredient != ingredient else { return }
        items[index].ingredient = ingredient
        items[index].brand = ""
        items[index].note = nil
    }

    private var kept: [EditableMeasure] { items.filter { !skipped.contains($0.id) } }

    /// Something goes in, and every amount is a number.
    public var isValid: Bool { !kept.isEmpty && kept.allSatisfy { $0.item != nil } }

    private func validMeasures(_ lines: [EditableMeasure]) -> [RecipeItem]? {
        let result = lines.compactMap(\.item)
        return !result.isEmpty && result.count == lines.count ? result : nil
    }

    /// Estimate the edited pour, not the source recipe. The sheet already has
    /// the snapshot's ingredient index, so typing never rebuilds a catalog.
    func strength(in catalog: Catalog) -> Strength? {
        guard let items = validMeasures(kept) else { return nil }
        var adjusted = original.recipe
        adjusted.items = items
        return StrengthEstimator(catalog: catalog).estimate(adjusted)
    }

    /// What will be made, or nil until the draft is valid. `catalog` knows the snapshot's own ingredients.
    public func snapshot(catalog: Catalog) -> RecipeSnapshot? {
        let kept = kept
        guard let measures = validMeasures(kept) else { return nil }
        var made = original.with(items: measures, catalog: catalog)
        made.recipe.retintSwappedLiquids(from: original.recipe.items, to: measures, catalog: catalog)
        made.servings = max(1, servings)
        made.brands = Dictionary(kept.compactMap { measure in
            let brand = measure.brand.trimmingCharacters(in: .whitespacesAndNewlines)
            return brand.isEmpty ? nil : (measure.ingredient.rawValue, brand)
        }, uniquingKeysWith: { first, _ in first })
        return made
    }

    /// The user's own version of what will be made, when they asked to keep it.
    public func version(catalog: Catalog) -> Recipe? {
        guard savesVersion, let made = snapshot(catalog: catalog) else { return nil }
        return made.recipe.personalVersion(basedOn: original.recipe.versionName)
    }
}

extension Recipe {
    /// Only an actual change of liquid calls for a new tint. A quantity edit,
    /// a fruit left off the rim or a new brand keeps the original illustration.
    mutating func retintSwappedLiquids(from old: [RecipeItem], to new: [RecipeItem], catalog: Catalog) {
        func liquids(_ rows: [RecipeItem]) -> [IngredientID] {
            rows.compactMap { $0.amount.millilitres == nil ? nil : $0.ingredient }
        }
        guard liquids(old) != liquids(new), let tint = DrinkLook.suggested(for: new, method: method, catalog: catalog),
              tint.layered == look.layered else { return }
        look = DrinkLook(colors: tint.colors, layered: tint.layered, opacity: tint.opacity,
                         foam: look.foam, bubbles: tint.bubbles, fill: look.fill,
                         foamRise: look.foamRise, straw: look.straw, garnishSides: look.garnishSides, muddled: look.muddled)
    }

    /// This drink as the user made it, kept as their own version of `version`: under a new id, in the words they read
    /// it in, so it never changes language behind their back.
    public func personalVersion(basedOn version: String) -> Recipe {
        var recipe = self
        // Read through the localized properties while the id is still the catalog's, and stored as written.
        recipe.name = name
        recipe.tagline = tagline
        recipe.story = story
        recipe.steps = steps
        recipe.tips = tips
        if !isPersonal {
            recipe.items = items.map { RecipeItem($0.ingredient, $0.amount, optional: $0.optional, note: $0.displayNote(localized: true)) }
        }
        recipe.sourceRecipeID = sourceRecipeID ?? id
        recipe.id = "personal_" + UUID().uuidString.lowercased()
        recipe.useVersionLabel(.goTo)
        recipe.source = .original
        recipe.sourceNote = L10n.tr("用户保存的个人版本，基于{0}调整。", version)
        return recipe
    }
}
