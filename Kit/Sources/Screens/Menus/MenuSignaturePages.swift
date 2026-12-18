import Catalog
import Engine
import Ink
import SwiftUI

struct SignatureSpread: View {
    let entries: [MenuEntry]
    @Environment(\.menuTypography) private var typography

    var body: some View {
        let captions = entries.map { $0.caption(scale: typography.scale, measures: typography.measures, fallback: true) }
        let rows = MenuComposition.rows(captions, columns: 2)
        let pairSize: CGFloat = rows.count >= 3 ? 120 : rows.count == 2 ? 158 : 190
        VStack(spacing: 10 * typography.spacing) {
            ForEach(rows.indices, id: \.self) { index in
                let row = entries[rows[index]]
                HStack(alignment: .top, spacing: 18) {
                    ForEach(row) { entry in
                        let hero = row.count == 1
                        if hero && entries.count > 1 && captions[row.startIndex].fitsSideNotes {
                            HStack(spacing: 2) {
                                SignatureLabel(entry: entry, size: 18, section: .name).frame(width: 96)
                                MenuGlass(entry: entry, width: 108)
                                SignatureLabel(entry: entry, size: 18, section: .detail).frame(width: 96)
                            }
                        } else {
                            VStack(spacing: 0) {
                                MenuGlass(entry: entry, width: hero ? (entries.count == 1 ? 270 : 182) : pairSize)
                                SignatureLabel(entry: entry, size: hero ? 26 : 19)
                            }
                            .frame(width: hero ? 320 : 190)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct SignatureLabel: View {
    let entry: MenuEntry
    let size: CGFloat
    enum Section { case name, detail, full, list }
    var section: Section = .full
    var list: Bool { section == .list }
    @Environment(\.inkTheme) private var theme
    @Environment(\.menuTypography) private var typography

    var body: some View {
        let scale = typography.scale
        VStack(spacing: 3) {
            if section != .detail {
                Text(verbatim: entry.name).font(InkFont.menuTitle(size * scale))
                if let english = entry.english {
                    Text(verbatim: english).font(.custom(InkFont.serifItalic, fixedSize: (section == .name ? 16 : 18) * scale))
                        .foregroundStyle(theme.accent)
                }
                if typography.strength || (list && entry.personal) {
                    Text(verbatim: [typography.strength ? entry.strength : "", list && entry.personal ? L10n.tr("特调") : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(InkFont.menuBody(12 * scale)).foregroundStyle(theme.accent)
                }
            }
            if section != .name {
                if let note = entry.note {
                    BalancedText(note, alignment: .center) {
                        $0.font(InkFont.menuBody(13 * scale)).foregroundStyle(theme.inkSoft)
                    }.lineSpacing(2).padding(.top, 2)
                }
                if list || entry.note == nil || typography.measures {
                    Text(amounts: entry.composition(separator: " · "), size: 12.5 * scale, artwork: true)
                        .font(InkFont.menuBody(12.5 * scale)).foregroundStyle(theme.inkSoft)
                }
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(.rect)
        .onTapGesture { typography.select?(entry.id) }
    }
}

/// Place each glass on an engraved dial. Alternate around the axis of the sheet.
struct SignatureRows: View {
    let entries: [MenuEntry]
    let layout: MenuDesign.Layout
    let page: Int
    @Environment(\.menuTypography) private var typography

    var body: some View {
        VStack(spacing: 12 * typography.spacing) {
            ForEach(entries.indices, id: \.self) { index in
                let entry = entries[index]
                let right = entry.illustrationOnRight
                    ?? (layout == .right || (layout == .alternating && (index + page).isMultiple(of: 2)))
                let art = MenuGlass(entry: entry, width: 146)
                    .background { CoastArt("menu-orbit").opacity(0.82) }
                HStack(spacing: 8) {
                    if !right { art }
                    SignatureLabel(entry: entry, size: 21, section: .list).frame(width: 190)
                    if right { art }
                }
                .frame(maxWidth: .infinity, alignment: right ? .leading : .trailing)
            }
        }
        .padding(.horizontal, 24)
    }
}
