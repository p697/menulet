import Catalog
import Ink
import SwiftUI

/// The bottom bar's two buttons, primary first and equally wide; stacked when they cannot share a line.
/// Give each label `.frame(maxWidth: .infinity)`.
struct ButtonPair<Primary: View, Secondary: View>: View {
    @ViewBuilder let primary: Primary
    @ViewBuilder let secondary: Secondary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                primary.buttonStyle(.ink)
                secondary.buttonStyle(.inkSecondary)
            }
            VStack(spacing: 10) {
                primary.buttonStyle(.ink)
                secondary.buttonStyle(.inkSecondary)
            }
        }
    }
}

/// Keeps the last result of a costly derivation, so redraws that leave its input alone skip the work.
/// Held in `@State`; it is a memo, not state the view observes.
@MainActor
final class Memo<Input: Equatable, Output> {
    private var last: (input: Input, output: Output)?

    func callAsFunction(_ input: Input, _ compute: (Input) -> Output) -> Output {
        if let last, last.input == input { return last.output }
        let output = compute(input)
        last = (input, output)
        return output
    }
}

/// Name, English name and alias search over the whole ingredient catalog.
enum PickerSearch {
    struct Results {
        /// Everything that matches, best first.
        var items: [Ingredient] = []
        /// The ingredient that already goes by the query (Chinese, English or alias), if any.
        var exact: Ingredient?
    }

    static func search(_ query: String, in catalog: Catalog) -> Results {
        let needle = normalized(query)
        guard !needle.isEmpty else { return Results() }
        let ranked = catalog.ingredients.values
            .compactMap { ingredient in score(ingredient, needle).map { (ingredient: ingredient, score: $0) } }
            .sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                if a.ingredient.name.count != b.ingredient.name.count { return a.ingredient.name.count < b.ingredient.name.count }
                return a.ingredient.id < b.ingredient.id
            }
        return Results(items: ranked.map(\.ingredient), exact: ranked.first.flatMap { $0.score >= exactAlias ? $0.ingredient : nil })
    }

    /// The ingredient that already goes by `name` (Chinese, English or alias), if any. Stops at the first name match.
    static func exactMatch(_ name: String, in catalog: Catalog) -> Ingredient? {
        let needle = normalized(name)
        guard !needle.isEmpty else { return nil }
        var alias: Ingredient?
        for ingredient in catalog.ingredients.values {
            guard let score = score(ingredient, needle), score >= exactAlias else { continue }
            if score > exactAlias { return ingredient }
            if alias.map({ ingredient.id < $0.id }) ?? true { alias = ingredient }
        }
        return alias
    }

    private static let exactAlias = 90

    private static func normalized(_ text: String) -> String { L10n.searchKey(text) }

    private static func score(_ ingredient: Ingredient, _ needle: String) -> Int? {
        let name = L10n.searchKey(ingredient.name), english = L10n.searchKey(ingredient.nameEn)
        let aliases = ([ingredient.canonicalName] + ingredient.aliases).map { L10n.searchKey($0) }
        if name == needle || english == needle { return 100 }
        if aliases.contains(needle) { return exactAlias }
        if name.hasPrefix(needle) { return 80 }
        if name.contains(needle) { return 60 }
        if english.hasPrefix(needle) { return 50 }
        if english.contains(needle) { return 40 }
        if aliases.contains(where: { $0.contains(needle) }) { return 30 }
        return nil
    }
}
