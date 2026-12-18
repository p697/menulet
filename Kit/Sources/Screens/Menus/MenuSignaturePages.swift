import Catalog
import Engine
import Ink
import SwiftUI

/// A centred poster: pairs of glasses with an odd centrepiece. Five is always 2–1–2.
struct SignatureSpread: View {
    let entries: [MenuEntry]
    @Environment(\.menuTypography) private var typography

    var body: some View {
        let rows = MenuComposition.signatureRows(count: entries.count)
        VStack(spacing: 18 * typography.spacing) {
            ForEach(rows.indices, id: \.self) { row in
                let start = rows.prefix(row).reduce(0, +)
                let rowEntries = entries[start..<start + rows[row]]
                let glass: CGFloat = entries.count == 1 ? 190 : (rows.count > 2 ? 108 : 118)
                // A shared inset keeps the two glass bases and labels aligned, even with tall garnish.
                let headroom = rowEntries.map { DrinkIllustration.topHeadroom(for: $0.recipe) }.min() ?? 0
                HStack(alignment: .top, spacing: 18) {
                    ForEach(rowEntries) { entry in
                        SignatureCell(entry: entry, glass: glass,
                                      width: entries.count == 1 ? 340 : 190, hero: entries.count == 1,
                                      headroom: headroom * glass / 100)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 20)
    }
}

struct SignatureCell: View {
    let entry: MenuEntry
    var glass: CGFloat = 118
    var width: CGFloat = 192
    var hero = false
    var headroom: CGFloat = 0
    @Environment(\.inkTheme) private var theme
    @Environment(\.menuTypography) private var typography

    var body: some View {
        VStack(spacing: 0) {
            MenuGlass(entry: entry, width: glass).padding(.top, -headroom)
            Text(entry.name).font(InkFont.menuTitle((hero ? 24 : 17) * typography.scale)).padding(.top, 4)
            Group {
                if let note = entry.note {
                    BalancedText(note, alignment: .center) { $0.font(InkFont.menuBody(13 * typography.scale)).foregroundStyle(theme.inkSoft) }
                } else {
                    Text(amounts: entry.composition(separator: " · "), size: 13 * typography.scale, artwork: true)
                        .font(InkFont.menuBody(13 * typography.scale)).foregroundStyle(theme.inkSoft)
                }
            }
            .lineSpacing(2).padding(.top, 5)
            if typography.measures && entry.note != nil {
                Text(amounts: entry.composition(separator: " · "), size: 12 * typography.scale, artwork: true)
                    .font(InkFont.menuBody(12 * typography.scale)).foregroundStyle(theme.inkSoft).padding(.top, 4)
            }
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                if let english = entry.english { Text(english).font(.custom(InkFont.serifItalic, fixedSize: (hero ? 21 : 17) * typography.scale)) }
                if typography.strength { Text(entry.strength).font(InkFont.menuBody(12 * typography.scale)) }
            }
            .foregroundStyle(theme.accent)
            .padding(.top, 4)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: width)
        .contentShape(.rect)
        .onTapGesture { typography.select?(entry.id) }
    }
}

/// 招牌·列表: the same washes and voice, one drink to a row, glass and words trading sides down the page, with the
/// strength and what goes in.
struct SignatureRows: View {
    let entries: [MenuEntry]
    let layout: MenuDesign.Layout
    let page: Int
    @Environment(\.inkTheme) private var theme
    @Environment(\.menuTypography) private var typography

    var body: some View {
        VStack(spacing: 0) {
            ForEach(entries.indices, id: \.self) { index in
                if index > 0 {
                    Rectangle().fill(theme.ink.opacity(0.18))
                        .frame(height: 0.45)
                        .frame(height: 20 * typography.spacing)
                        .accessibilityHidden(true)
                }
                let entry = entries[index]
                row(entry, glassRight: entry.illustrationOnRight
                    ?? (layout == .right || (layout == .alternating && (index + page) % 2 == 0)))
            }
        }
        .padding(.horizontal, 28)
    }

    private func row(_ entry: MenuEntry, glassRight: Bool) -> some View {
        HStack(alignment: .center, spacing: 14) {
            if !glassRight { MenuGlass(entry: entry, width: 100) }
            VStack(alignment: .leading, spacing: 0) {
                // The original name runs on after the translated one, as a signature does.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.name).font(InkFont.menuTitle(22 * typography.scale))
                    if let english = entry.english {
                        Text(english).font(.custom(InkFont.serifItalic, fixedSize: 19 * typography.scale)).foregroundStyle(theme.inkSoft)
                    }
                }
                HStack(spacing: 8) {
                    if typography.strength { Text(entry.strength) }
                    if entry.personal { Text(L10n.tr("特调")) }
                }
                .font(InkFont.menuBody(12.5 * typography.scale)).foregroundStyle(theme.accent).padding(.top, 3)
                Text(amounts: entry.composition(separator: " · "), size: 13 * typography.scale, artwork: true)
                    .font(InkFont.menuBody(13 * typography.scale)).foregroundStyle(theme.inkSoft).padding(.top, 4)
                if let note = entry.note {
                    BalancedText(note) { $0.font(InkFont.menuBody(13 * typography.scale)) }.lineSpacing(2).padding(.top, 5)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .onTapGesture { typography.select?(entry.id) }
            .frame(maxWidth: .infinity, alignment: .leading)
            if glassRight { MenuGlass(entry: entry, width: 100) }
        }
    }
}
