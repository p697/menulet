import Catalog
import Engine
import Ink
import SwiftUI

// Pieces of an ingredient line, shared by the recipe page and the 跟着调 prep list so both say the same thing the same way.

/// Recipe notes are prose. Scaling a line must never rewrite a bottle name,
/// a ratio, or a suggested substitute embedded in the original text.
struct ServingNote: View {
    let recipe: Recipe
    let servings: Int
    @Environment(\.inkTheme) private var theme

    var body: some View {
        if servings > 1 && !recipe.isPersonal && recipe.items.contains(where: { $0.note != nil }) {
            Text(CoastOrder.tr("表中是总量，备注按一杯计算。"))
                .font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 5)
                .accessibilityIdentifier("ingredients.servingNote")
        }
    }
}

/// Have, stand-in, missing or skippable, as a tick or a ring.
struct LineStatusMark: View {
    let status: LineStatus
    @Environment(\.inkTheme) private var theme

    var body: some View {
        switch status {
        case .have: HandCheck(color: theme.ink)
        case .substitute: HandCheck(color: theme.inkSoft)
        case .uncertain, .missing: HandRing(color: theme.accent)
        case .optionalMissing: HandRing(color: theme.inkFaint)
        }
    }
}


extension LineMatch {
    /// The note under an ingredient line: the stand-in and its trade-off, then the recipe's own note.
    func detailNote(catalog: Catalog, localizeRecipeNote: Bool = true) -> String? {
        var parts: [String] = []
        if case .substitute(let id, let note) = status {
            parts.append(L10n.tr("用{0}代替", catalog[id]?.name ?? id.rawValue) + (note.map { ": \(L10n.content($0))" } ?? ""))
        }
        if case .uncertain(let id) = status {
            parts.append(L10n.tr("酒柜只记了{0}，请确认具体品类", catalog[id]?.name ?? id.rawValue))
        }
        if let note = item.displayNote(localized: localizeRecipeNote) { parts.append(note) }
        return parts.isEmpty ? nil : parts.joined(separator: L10n.isChinese ? "。" : " · ")
    }
}
