import Catalog
import Engine
import Ink
import SwiftUI

// Pieces of an ingredient line, shared by the recipe page and the 跟着调 prep list so both say the same thing the same way.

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
