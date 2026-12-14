import Catalog
import Engine
import Foundation

/// The prep sheet shows the bottle total. A step and its demonstration show just this pour.
/// A splash out of a top-up is a guide, never an instruction to fill the glass twice.
struct StepAmount {
    let amount: Amount
    let approximate: Bool

    init(_ total: Amount, portion: Double?) {
        let fraction = portion ?? 1
        approximate = total.unit == .topUp && fraction < 0.5
        if total.unit == .topUp, fraction < 1 {
            let splash = total.value * min(fraction, 1 - fraction)
            let rounded = splash.rounded()
            let small = rounded > 0 && rounded < total.value ? rounded : splash
            amount = approximate ? Amount(small, .ml) : Amount(total.value - small, .topUp)
        } else {
            amount = Amount(total.value * fraction, total.unit)
        }
    }

    func text(servings: Int = 1, spoken: Bool = false) -> String {
        let value = Serving.text(for: amount, servings: servings, spoken: spoken)
        return approximate ? L10n.tr("约 {0}", value) : value
    }
}

/// Resolve the signed, language-independent score against the lines being made today.
/// Replacing a bottle changes what is poured, never *when*. An optional line can be
/// removed without shifting every later pour one slot to the left.
struct FollowPreparation {
    struct Page {
        var text: String
        var measures: [Measure] = []
        /// Only liquids in the serving glass, excluding a rinse, crust, or sidecar.
        var liquids: [RecipeItem] = []
        var served: Double { liquids.reduce(0) { $0 + ($1.amount.millilitres ?? 0) } }
        var iced = false
    }

    let source: [String]
    let pages: [Page]
    let inGlass: Bool
    let servedRecipe: Recipe
    let swaps: [FollowSwap]
    let transfer: Int?

    init?(_ model: FollowAlongScreen.Model, measures: [Measure]) {
        let recipe = model.recipe
        let id = recipe.sourceRecipeID ?? recipe.id
        // A log snapshot's catalog can shadow the original under the very same id.
        guard let program = PreparationProgram.bundled[id], let original = Catalog.shared.recipe(id),
              program.signature == PreparationProgram.signature(for: original),
              original.method == recipe.method, original.glass == recipe.glass, original.ice == recipe.ice,
              MixingPlan.recognizesSteps(of: recipe, reference: original),
              measures.count == recipe.items.count,
              let slots = Self.slots(original.items, matching: recipe.items),
              program.operations.allSatisfy({ original.canonicalSteps.indices.contains($0.step) })
        else { return nil }

        source = original.canonicalSteps
        inGlass = program.vessel == .serving
        let groups = Dictionary(grouping: program.operations, by: \.step)
        // A first straining into a holding cup (Ramos) isn't the serving pour.
        let holding = program.operations.last(where: { $0.kind == .returnToMixing })?.step
        transfer = program.operations.first {
            ($0.kind == .strain || $0.kind == .dump) && $0.step >= (holding ?? 0)
        }?.step

        // Only a deliberately omitted, separately listed garnish disappears.
        // Lime juice and a lime wedge are independent ingredients.
        var presented = recipe
        if slots.count != original.items.count {
            let skipped = Set(original.items.indices.compactMap { slots[$0] == nil ? original.items[$0].ingredient : nil })
                .subtracting(recipe.items.map(\.ingredient))
            presented.garnish.removeAll { garnish in
                guard let item = PartyPrep.garnishItem(for: garnish) else { return false }
                return skipped.contains(item.ingredient)
            }
        }
        servedRecipe = presented
        let wording = FollowWording(original: original, slots: slots, measures: measures, catalog: model.catalog)
        swaps = wording.swaps
        let written = wording.isChanged ? original.steps : recipe.steps
        var pages: [Page] = []
        var mixing: [RecipeItem] = [], serving: [RecipeItem] = []
        var iced = false, mixingIce = false
        for (index, text) in written.enumerated() {
            let operations = groups[index] ?? []
            var page = Page(text: wording.step(text, operations: operations, recipe: presented,
                                               changedFinish: presented.garnish != recipe.garnish))
            for op in operations {
                let target = op.target ?? (inGlass ? .serving : .mixing)
                if let slot = op.ingredient, let line = slots[slot] {
                    var measure = measures[line]
                    let dose = StepAmount(measure.amount, portion: op.portion)
                    measure.amount = dose.amount
                    measure.approximate = dose.approximate
                    measure.individual = target != .mixing
                    if L10n.language == "zh-Hans", measure.ingredient == original.items[slot].ingredient {
                        measure = measure.called(model.catalog[measure.ingredient]?.aliases.first(where: text.contains))
                    }
                    page.measures.append(measure)
                    if [.pour, .dose, .float].contains(op.kind), let liquid = measure.liquid {
                        if target == .mixing { mixing.append(liquid) }
                        if target == .serving { serving.append(liquid) }
                    }
                }
                switch op.kind {
                case .ice:
                    if target == .mixing { mixingIce = true } else { iced = true }
                case .strain, .dump:
                    serving += mixing
                    mixing = []
                    if op.kind == .dump && mixingIce { iced = true }
                    mixingIce = false
                case .returnToMixing:
                    mixing += serving
                    serving = []
                default: break
                }
            }
            page.iced = iced
            if index >= (holding ?? 0) { page.liquids = serving }
            pages.append(page)
        }
        self.pages = pages
    }

    /// A measure edit preserves row order and optional flags. Consecutive optional
    /// rows (e.g. egg white and grapes) can be distinguished by identity or unit.
    static func slots(_ original: [RecipeItem], matching items: [RecipeItem]) -> [Int: Int]? {
        guard items.count <= original.count else { return nil }
        var slots: [Int: Int] = [:]
        var next = 0
        for (index, item) in original.enumerated() {
            let canSkip = item.optional && original.count - index > items.count - next
            if canSkip {
                guard items.indices.contains(next), items[next].optional else { continue }
                let current = items[next]
                if current.ingredient != item.ingredient,
                   original.dropFirst(index + 1).prefix(while: \.optional).contains(where: {
                       $0.ingredient == current.ingredient || ($0.amount.unit == current.amount.unit && item.amount.unit != current.amount.unit)
                   }) { continue }
            }
            guard items.indices.contains(next) else { return nil }
            slots[index] = next
            next += 1
        }
        return next == items.count ? slots : nil
    }
}

/// Keep the recipe's title, but name what actually went into this round.
struct FollowSwap: Equatable {
    let original: String?
    let replacement: String

    func summary(rightToLeft: Bool) -> String {
        guard let original else { return replacement }
        // Isolate Latin bottle names within right-to-left sentences.
        if rightToLeft { return "\u{2067}\u{2068}\(original)\u{2069} ← \u{2068}\(replacement)\u{2069}\u{2069}" }
        return "\(original) → \(replacement)"
    }

    var spoken: String {
        guard let original else { return replacement }
        return L10n.tr("{0}，从 {1} 改成 {2}", L10n.tr("材料"), original, replacement)
    }
}

/// Keep the authored sentence when it names a replacement unambiguously. Inflections,
/// omissions and ambiguous names fall back to the localized actions for this step.
/// Identifying a word here never decides which ingredient is poured.
struct FollowWording {
    private struct Edit {
        let slot: Int
        let words: [String]
        let canonical: [String]
        let original: String?
        let replacement: String?
    }

    private let edits: [Edit]
    private let names: [Int: String]
    private let source: [String]
    var isChanged: Bool { !edits.isEmpty }
    var swaps: [FollowSwap] {
        edits.compactMap { edit in
            guard let name = edit.replacement, name != edit.original else { return nil }
            return FollowSwap(original: edit.original, replacement: name)
        }
    }

    init(original: Recipe, slots: [Int: Int], measures: [Measure], catalog: Catalog) {
        source = original.canonicalSteps
        names = slots.mapValues { measures[$0].useName }
        var edits: [Edit] = []
        for (slot, item) in original.items.enumerated() {
            let measure = slots[slot].map { measures[$0] }
            if let measure, item.ingredient == measure.usedIngredient { continue }
            let ids = catalog.lineage(of: item.ingredient)
            let ingredients = ids.compactMap { catalog[$0] ?? Catalog.shared[$0] }
            let canonical = ingredients.flatMap { [$0.canonicalName] + $0.aliases }
            let words = ingredients.flatMap { [$0.name, $0.nameEn] + $0.aliases }
            edits.append(Edit(slot: slot, words: Array(Set(words.filter { !$0.isEmpty })).sorted { $0.count > $1.count },
                              canonical: canonical, original: ingredients.first?.name, replacement: measure?.useName))
        }
        self.edits = edits
    }

    func step(_ text: String, operations: [PreparationProgram.Operation], recipe: Recipe, changedFinish: Bool) -> String {
        guard isChanged, let index = operations.first?.step else { return text }
        if changedFinish && operations.contains(where: { $0.kind == .garnish }) {
            return actions(operations, recipe: recipe)
        }
        return step(text, at: index, slots: Set(operations.compactMap(\.ingredient))) {
            actions(operations, recipe: recipe)
        }
    }

    func step(_ text: String, at index: Int, slots: Set<Int>, fallback: () -> String) -> String {
        guard isChanged else { return text }
        let canonical = source[index]
        var changes: [(Range<String.Index>, String)] = []
        for edit in edits {
            let here = slots.contains(edit.slot)
            // Also update "except the soda" and "if using egg white", but don't
            // rename a champagne flute, a garnish, or another ingredient.
            let reference = edit.canonical.contains { $0.count > 1 && canonical.localizedCaseInsensitiveContains($0) }
            guard here || (reference && (canonical.contains("外") || canonical.contains("如果") || canonical.contains("加了"))) else { continue }
            guard let replacement = edit.replacement else { return fallback() }
            guard let word = edit.words.first(where: { text.localizedCaseInsensitiveContains($0) }) else {
                if !reference && (canonical.contains("原料") || canonical.contains("材料")) { continue }
                return fallback()
            }
            var search = text.startIndex..<text.endIndex
            var matched = 0
            while let range = text.range(of: word, options: .caseInsensitive, range: search) {
                search = range.upperBound..<text.endIndex
                // "滤入笛形香槟杯，再加入香槟" contains only one pour.
                if text[range.upperBound...].hasPrefix("杯") { continue }
                // Avoid replacing Gin within ginger, and nouns with attached,
                // language-dependent case endings or particles.
                if word.first?.isASCII == true && range.lowerBound > text.startIndex && text[text.index(before: range.lowerBound)].isLetter { continue }
                if (word.last?.isASCII == true || ["tr", "ko"].contains(L10n.language)),
                   range.upperBound < text.endIndex, text[range.upperBound].isLetter { continue }
                guard !changes.contains(where: { $0.0.overlaps(range) }) else { return fallback() }
                changes.append((range, replacement))
                matched += 1
            }
            // A repeated short word can be part of another ingredient (盐 / 黑盐).
            if matched == 0 || (matched > 1 && word.count == 1) { return fallback() }
        }
        guard !changes.isEmpty else { return text }
        // Apply all swaps to the original sentence, so A ↔ B never becomes A ↔ A.
        var result = "", start = text.startIndex
        for (range, replacement) in changes.sorted(by: { $0.0.lowerBound < $1.0.lowerBound }) {
            result += String(text[start..<range.lowerBound]) + replacement
            start = range.upperBound
        }
        return result + String(text[start...])
    }

    private func actions(_ operations: [PreparationProgram.Operation], recipe: Recipe) -> String {
        var words: [String] = []
        for op in operations {
            if let slot = op.ingredient {
                guard let name = names[slot] else { continue }
                switch op.kind {
                case .pour, .float: words.append(L10n.tr("倒入{0}", name))
                case .add, .dose: words.append(L10n.tr("这次加上{0}", name))
                default: words.append(name)
                }
                continue
            }
            let label: String?
            switch op.kind {
            case .stir: label = Method.stir.name
            case .shake: label = Method.shake.name
            case .blend: label = Method.blend.name
            case .muddle: label = Method.muddle.name
            case .ice: label = op.target == .mixing || recipe.ice == .none ? Ice.cubes.name : recipe.ice.name
            case .strain, .decant: label = L10n.tr("过滤")
            case .dump: label = L10n.tr("倒入{0}", recipe.glass.name)
            case .garnish:
                label = recipe.garnish.contains { $0 != .saltRim && $0 != .sugarRim } ? L10n.tr("放好杯饰") : nil
            case .whisk: label = L10n.tr("打发")
            case .roll: label = L10n.tr("滚调")
            case .heat: label = L10n.tr("加热")
            case .rest: label = L10n.tr("静置")
            case .chill, .prep, .rim: label = L10n.tr("备料")
            case .returnToMixing: label = L10n.tr("转移")
            default: label = nil
            }
            if var label {
                if [.stir, .shake, .muddle, .blend].contains(op.kind),
                   let duration = MixingPlan.actionDuration(in: source[op.step]) {
                    label += " " + L10n.tr("{0} 秒", duration)
                }
                words.append(label)
            }
        }
        return words.isEmpty ? L10n.tr("这次不加") : words.joined(separator: " · ")
    }
}
