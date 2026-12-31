import Catalog
import Ink
import SwiftUI

/// 酒记: a line for every drink that was written down, the last one first.
public struct NotesScreen: View {
    private let catalog: Catalog
    private let entries: [LogEntry]
    private let log: () -> Void
    private let read: (UUID) -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The page's own, so that an empty glass can stand in the middle of it.
    @State private var height: CGFloat = 0

    public init(catalog: Catalog, entries: [LogEntry], log: @escaping () -> Void, read: @escaping (UUID) -> Void) {
        (self.catalog, self.entries, self.log, self.read) = (catalog, entries, log, read)
    }

    public var body: some View {
        PaperSpread { page } facing: { facing }
    }

    /// The last drink written down, printed on the facing page.
    @ViewBuilder private var facing: some View {
        if let recent = entries.first, let recipe = recent.recordedRecipe(in: catalog) {
            FacingPlate(eyebrow: L10n.date(recent.date, template: "MMMd"), recipe: recipe, catalog: catalog, watches: false) { read(recent.id) }
        } else {
            // Nothing written yet: a few prints, as on the cover of a folio.
            HStack(spacing: -89) {
                ForEach(Array(["clover_club", "mojito", "negroni"].compactMap { catalog.recipe($0) }.enumerated()), id: \.element.id) { index, recipe in
                    FolioDrink(recipe: recipe).frame(width: 154, height: 202).padding(12)
                        .background(theme.paper).overlay(Rectangle().stroke(theme.inkFaint.opacity(0.4), lineWidth: 0.8))
                        .shadow(color: .black.opacity(0.12), radius: 9, y: 7)
                        .rotationEffect(.degrees(Double(index - 1) * 12))
                }
            }
            .accessibilityHidden(true)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PaperBackground())
        }
    }

    private var page: some View {
        InkScroll {
            MenuColumn {
                StudioHeader("Journal", title: L10n.tr("酒记")) {
                    if !entries.isEmpty, !typeSize.isAccessibilitySize { write }
                }
                .padding(.vertical, 12)
                // At the largest sizes the two words have no room beside each other.
                if !entries.isEmpty, typeSize.isAccessibilitySize { write }
                FolioRule()
                if entries.isEmpty {
                    EmptyGlass(glass: .rocks) { Button(L10n.tr("记一杯"), action: log).buttonStyle(.inkSecondary) }
                        .padding(.top, 24).padding(.bottom, 56)
                        .frame(minHeight: max(0, height - Self.masthead))
                }
                ForEach(entries) { entry in
                    Button { read(entry.id) } label: { JournalRow(entry: entry, recipe: entry.recordedRecipe(in: catalog)) }
                        .accessibilityIdentifier("journal.entry")
                    Divider()
                }
            }
            .padding(.horizontal, 18).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .buttonStyle(.plain).foregroundStyle(theme.ink).background(PaperBackground())
    }

    private var write: some View {
        Button(action: log) {
            Text(L10n.tr("记一杯")).font(InkFont.item(17)).foregroundStyle(theme.accent)
                .frame(minWidth: 44, minHeight: 44).contentShape(.rect)
        }
    }

    /// About what the title takes above the rows. A little more only leaves the glass higher.
    private static let masthead: CGFloat = 140
}
