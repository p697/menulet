import Catalog
import Engine
import Ink
import SwiftUI

/// 手写双栏: a hand-lettered list, two columns, each drink a small glass beside its name, its original name ruled
/// under it, then its strength, its flavours and what goes in. The densest template, and the easiest to read.
struct HandwrittenColumns: View {
    let entries: [MenuEntry]
    @Environment(\.inkTheme) private var theme
    @Environment(\.menuTypography) private var typography

    var body: some View {
        let captions = entries.map { $0.caption(scale: typography.scale, measures: true) }
        let rows = MenuComposition.rows(captions, columns: 2)
        VStack(spacing: 22 * typography.spacing) {
            ForEach(rows.indices, id: \.self) { index in
                let range = rows[index]
                HStack(alignment: .top, spacing: 14) {
                    ForEach(entries[range]) { entry in
                        cell(entry, wide: range.count == 1)
                    }
                }
            }
        }
        .padding(.horizontal, 22)
    }

    private func cell(_ entry: MenuEntry, wide: Bool) -> some View {
        HStack(alignment: .center, spacing: 6) {
            MenuGlass(entry: entry, width: wide ? 132 : 64, wash: false)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: entry.name)
                    .font(InkFont.isLatin ? .custom(InkFont.hand, fixedSize: 25 * typography.scale) : InkFont.menuTitle(19 * typography.scale))
                if let english = entry.english {
                    Text(english).font(InkFont.english(15 * typography.scale)).foregroundStyle(theme.inkSoft)
                }
                HandRule(seed: entry.seed, color: theme.ink.opacity(0.55)).padding(.bottom, 2)
                // Two flavours keep the line to the column's width.
                let flavors = entry.recipe.flavors.prefix(2).map(\.name).joined(separator: L10n.listSeparator)
                let details = ([typography.strength ? entry.strength : "", flavors]).filter { !$0.isEmpty }.joined(separator: " · ")
                if !details.isEmpty { Text(verbatim: details).font(InkFont.menuBody(13.5 * typography.scale)) }
                if let note = entry.note { Text(note).font(InkFont.menuBody(13 * typography.scale)).foregroundStyle(theme.inkSoft) }
                Text(amounts: entry.composition(separator: " / "), size: 13 * typography.scale, artwork: true)
                    .font(InkFont.menuBody(13 * typography.scale)).foregroundStyle(theme.inkSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
            .onTapGesture { typography.select?(entry.id) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// 金框画廊: glasses on soft shadows inside a gilt double frame, three to a row with their names beneath, a few
/// flecks of gold between them. Optional copy grows the rows instead of covering the next glass.
struct GildedGrid: View {
    let entries: [MenuEntry]
    @Environment(\.inkTheme) private var theme
    @Environment(\.menuTypography) private var typography

    var body: some View {
        let captions = entries.map { $0.caption(scale: typography.scale, measures: typography.measures) }
        let rows = MenuComposition.rows(captions, columns: 3)
        VStack(spacing: 18 * typography.spacing) {
            ForEach(rows.indices, id: \.self) { index in
                let row = entries[rows[index]]
                let glass: CGFloat = row.count == 3 ? 116 : row.count == 2 ? 166 : 218
                HStack(alignment: .top, spacing: 8) {
                    ForEach(row) { cell($0, glass: glass).frame(maxWidth: .infinity) }
                }
            }
        }
        .padding(.horizontal, 35)
    }

    private func cell(_ entry: MenuEntry, glass: CGFloat) -> some View {
        let gold = theme.isNight ? DrinkMenu.Paper.chalkboard.gold : DrinkMenu.Paper.ivory.gold
        return VStack(spacing: 3) {
            MenuGlass(entry: entry, width: glass, wash: false)
                .background { GoldFlecks(seed: entry.seed, gold: gold, tint: entry.wash) }
            Text(verbatim: entry.name)
                .font(InkFont.isLatin ? .custom(InkFont.serif, fixedSize: 19 * typography.scale) : InkFont.menuTitle(16 * typography.scale))
            if let english = entry.english { Text(english).font(InkFont.english(15 * typography.scale)).foregroundStyle(theme.inkSoft) }
            if typography.strength { Text(entry.strength).font(InkFont.menuBody(11 * typography.scale)).foregroundStyle(theme.inkSoft) }
            if let note = entry.note { Text(note).font(InkFont.menuBody(12 * typography.scale)).foregroundStyle(theme.inkSoft) }
            if typography.measures {
                Text(amounts: entry.composition(separator: " · "), size: 11 * typography.scale, artwork: true)
                    .font(InkFont.menuBody(11 * typography.scale)).foregroundStyle(theme.inkSoft)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .onTapGesture { typography.select?(entry.id) }
    }
}

/// Gold and a little of the drink's colour flicked beside a glass, as a gilder's brush leaves them.
private struct GoldFlecks: View {
    let seed: UInt64
    let gold: Color
    let tint: String

    var body: some View {
        Canvas { context, size in
            var random = InkRandom(seed: seed &+ 0x601D)
            let side: CGFloat = seed % 2 == 0 ? 1 : -1
            let c = CGPoint(x: size.width / 2 + side * size.width * 0.36, y: size.height * random.value(0.3...0.62))
            for index in 0..<9 {
                let r = random.value(0.5...1.9)
                let p = CGPoint(x: c.x + random.value(-12...12), y: c.y + random.value(-18...18))
                let dot = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                context.fill(dot, with: .color(index < 7 ? gold.opacity(0.75) : Color(hex: tint).opacity(0.45)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The gilded template's frame: two fine lines, the corners cut in with a quarter circle as a picture frame's are.
struct GildedFrame: View {
    let gold: Color

    var body: some View {
        Canvas { context, size in
            let outer = CGRect(origin: .zero, size: size).insetBy(dx: 14, dy: 14)
            context.stroke(Self.notched(outer, cut: 13), with: .color(gold), lineWidth: 1.2)
            context.stroke(Self.notched(outer.insetBy(dx: 5, dy: 5), cut: 9), with: .color(gold.opacity(0.7)), lineWidth: 0.6)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func notched(_ rect: CGRect, cut: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY))
            p.addArc(center: CGPoint(x: rect.maxX, y: rect.minY), radius: cut, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut))
            p.addArc(center: CGPoint(x: rect.maxX, y: rect.maxY), radius: cut, startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
            p.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
            p.addArc(center: CGPoint(x: rect.minX, y: rect.maxY), radius: cut, startAngle: .degrees(0), endAngle: .degrees(270), clockwise: true)
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
            p.addArc(center: CGPoint(x: rect.minX, y: rect.minY), radius: cut, startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
        }
    }
}

/// 酒窖手记: the evening as a still life on a table. The glasses stand on a shared line at easy sizes, the fruit and
/// herbs they call for between them, with the house bottle at the head. A sprig of
/// blossom leans in from the corner. Each glass has a small label under it. Made to open a menu.
struct CellarStillLife: View {
    let entries: [MenuEntry]
    /// A garnish for each glass, from its own ingredients.
    let props: [ProduceIllustration.Kind?]
    @Environment(\.inkTheme) private var theme
    @Environment(\.menuTypography) private var typography

    var body: some View {
        let captions = entries.map { $0.caption(scale: typography.scale, measures: typography.measures) }
        let rows = MenuComposition.rows(captions, columns: 3)
        VStack(spacing: 24 * typography.spacing) {
            ForEach(rows.indices, id: \.self) { index in
                let row = entries[rows[index]]
                let width: CGFloat = row.count == 1 ? 224 : row.count == 2 ? 182 : 126
                HStack(alignment: .top, spacing: 8) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { column, entry in
                        VStack(spacing: 4) {
                            MenuGlass(entry: entry, width: width, wash: false)
                                .overlay(alignment: .bottomTrailing) {
                                    if column.isMultiple(of: 2), let prop = props[row.startIndex + column] {
                                        ProduceIllustration(prop).frame(width: width * 0.52, height: width * 0.52)
                                            .allowsHitTesting(false)
                                    }
                                }
                            label(entry)
                        }
                        .padding(.top, column == 1 ? 24 : 0)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(.horizontal, 22)
    }

    private func label(_ entry: MenuEntry) -> some View {
        VStack(spacing: 2) {
            Text(entry.name).font(InkFont.isLatin ? .custom(InkFont.hand, fixedSize: 22 * typography.scale) : InkFont.menuTitle(16 * typography.scale))
            if let english = entry.english { Text(english).font(InkFont.english(15 * typography.scale)).foregroundStyle(theme.inkSoft) }
            if typography.strength { Text(entry.strength).font(InkFont.menuBody(11 * typography.scale)).foregroundStyle(theme.inkSoft) }
            if let note = entry.note { Text(note).font(InkFont.menuBody(12 * typography.scale)).foregroundStyle(theme.inkSoft) }
            if typography.measures {
                Text(amounts: entry.composition(separator: " · "), size: 11 * typography.scale, artwork: true)
                    .font(InkFont.menuBody(11 * typography.scale)).foregroundStyle(theme.inkSoft)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .onTapGesture { typography.select?(entry.id) }
    }
}
