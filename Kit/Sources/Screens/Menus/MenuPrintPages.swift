import Catalog
import Ink
import SwiftUI

/// 手写双栏: a hand-lettered list, two columns, each drink a small glass beside its name, its original name ruled
/// under it, then its strength, its flavours and what goes in. The densest template, and the easiest to read.
struct HandwrittenColumns: View {
    let entries: [MenuEntry]
    @Environment(\.inkTheme) private var theme
    @Environment(\.menuTypography) private var typography

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(stride(from: 0, to: entries.count, by: 2)), id: \.self) { start in
                if start > 0 { Color.clear.frame(height: 18 * typography.spacing) }
                HStack(alignment: .top, spacing: 14) {
                    cell(entries[start])
                    if start + 1 < entries.count { cell(entries[start + 1]) } else { Color.clear.frame(maxWidth: .infinity) }
                }
            }
        }
        .padding(.horizontal, 22)
    }

    private func cell(_ entry: MenuEntry) -> some View {
        HStack(alignment: .top, spacing: 6) {
            FolioDrink(recipe: entry.recipe, wash: false).frame(width: 50, height: 70)
            VStack(alignment: .leading, spacing: 3) {
                // A short pen stroke leads the name: an em dash in this face reads as 一.
                Text(verbatim: "-" + entry.name)
                    .font(InkFont.isLatin ? .custom(InkFont.hand, fixedSize: 25 * typography.scale) : InkFont.menuTitle(19 * typography.scale))
                if let english = entry.english {
                    Text(english).font(InkFont.english(12.5 * typography.scale)).foregroundStyle(theme.inkSoft)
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

    private var columns: Int { [2, 4].contains(entries.count) ? 2 : min(3, max(entries.count, 1)) }

    var body: some View {
        let rows = stride(from: 0, to: entries.count, by: columns).map { Array(entries[$0..<min($0 + columns, entries.count)]) }
        let glass: CGFloat = entries.count == 1 ? 160 : rows.count >= 3 ? 86 : rows.count == 2 ? 104 : 116
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                if index > 0 { Color.clear.frame(height: 18 * typography.spacing) }
                HStack(alignment: .top, spacing: 6) {
                    ForEach(rows[index]) { cell($0, glass: glass).frame(maxWidth: .infinity) }
                }
            }
        }
        .padding(.horizontal, 40)
    }

    private func cell(_ entry: MenuEntry, glass: CGFloat) -> some View {
        let gold = theme.isNight ? DrinkMenu.Paper.chalkboard.gold : DrinkMenu.Paper.ivory.gold
        return VStack(spacing: 3) {
            FolioDrink(recipe: entry.recipe, wash: false)
                .frame(width: glass, height: glass * 1.4)
                .background(alignment: .bottom) {
                    Ellipse().fill(theme.ink.opacity(theme.isNight ? 0.32 : 0.08))
                        .frame(width: glass * 0.8, height: glass * 0.08)
                }
                .background { GoldFlecks(seed: entry.seed, gold: gold, tint: entry.wash).padding(-16) }
            Group {
                if InkFont.isLatin {
                    Text(entry.name.uppercased()).font(.custom(InkFont.serif, fixedSize: 14 * typography.scale)).tracking(0.8)
                } else {
                    Text(entry.name).font(InkFont.menuTitle(16 * typography.scale))
                }
            }
            .padding(.top, 4)
            if let english = entry.english { Text(english).font(InkFont.english(12 * typography.scale)).foregroundStyle(theme.inkSoft) }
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
/// herbs they call for between them, and the bottle most of them pour from at the end of the first row; a sprig of
/// blossom leans in from the corner. Each glass has a small label under it. Made to open a menu.
struct CellarStillLife: View {
    let entries: [MenuEntry]
    /// What the page's drinks are made with, most used first.
    let props: [ProduceIllustration.Kind]
    let bottle: Ingredient?
    @Environment(\.inkTheme) private var theme
    @Environment(\.menuTypography) private var typography

    private enum Piece {
        case glass(MenuEntry), prop(ProduceIllustration.Kind), bottle(Ingredient)
    }

    /// Glass widths along each row, so no two neighbours match.
    private static let widths: [[CGFloat]] = [[136, 110, 124], [118, 140, 106]]
    private static let room: CGFloat = DrinkMenuPoster.width - 44

    var body: some View {
        let rows = stride(from: 0, to: entries.count, by: 3).map { Array(entries[$0..<min(entries.count, $0 + 3)]) }
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                Color.clear.frame(height: index > 0 ? 24 * typography.spacing : 0)
                shelf(pieces(rows[index], row: index), grow: entries.count == 1 ? 1.4 : entries.count == 2 ? 1.2 : 1, row: index)
            }
        }
        .padding(.horizontal, 22)
        .overlay(alignment: .topTrailing) {
            ProduceIllustration(.flower, seed: 3).frame(width: 118, height: 118)
                .rotationEffect(.degrees(-24)).offset(x: 34, y: -62)
                .allowsHitTesting(false)
        }
    }

    /// The row's glasses with a prop after the first and before the last, and on the first row the bottle.
    private func pieces(_ entries: [MenuEntry], row: Int) -> [Piece] {
        var pieces = entries.map(Piece.glass)
        let props = props.dropFirst(row * 2).prefix(entries.count >= 3 ? 2 : 1).map(Piece.prop)
        if let first = props.first { pieces.insert(first, at: min(1, pieces.count)) }
        if props.count > 1 { pieces.insert(props[1], at: pieces.count - 1) }
        if row == 0, let bottle { pieces.append(.bottle(bottle)) }
        return pieces
    }

    private func shelf(_ pieces: [Piece], grow: CGFloat, row: Int) -> some View {
        var glass = 0
        let widths = pieces.map { piece -> CGFloat in
            switch piece {
            case .glass: defer { glass += 1 }; return Self.widths[row % 2][glass % 3] * grow
            case .prop: return 66
            case .bottle: return 78
            }
        }
        // Pieces overlap a little where their frames are empty; a crowded row shrinks to fit.
        let overlap: CGFloat = 10, natural = widths.reduce(0, +) - overlap * CGFloat(pieces.count - 1)
        let fit = min(1, Self.room / natural)
        return HStack(alignment: .table, spacing: -overlap * fit) {
            ForEach(pieces.indices, id: \.self) { index in piece(pieces[index], width: widths[index] * fit) }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func piece(_ piece: Piece, width: CGFloat) -> some View {
        switch piece {
        case .glass(let entry):
            VStack(spacing: 4) {
                FolioDrink(recipe: entry.recipe, wash: false)
                    .frame(width: width, height: width * 1.4)
                    .background(alignment: .bottom) { shadow(width * 0.72) }
                label(entry).frame(width: width)
            }
            .alignmentGuide(.table) { _ in width * 1.4 }
        case .prop(let kind):
            // The produce rests on its drawing's ground, a little above the frame's foot.
            ProduceIllustration(kind, seed: 7).frame(width: width, height: width)
                .alignmentGuide(.table) { $0.height * 0.88 }
        case .bottle(let ingredient):
            BottleIllustration(ingredient).frame(width: width, height: width * 5 / 3)
                .background(alignment: .bottom) { shadow(width * 0.7) }
        }
    }

    private func label(_ entry: MenuEntry) -> some View {
        VStack(spacing: 2) {
            Text(entry.name).font(InkFont.isLatin ? .custom(InkFont.hand, fixedSize: 22 * typography.scale) : InkFont.menuTitle(16 * typography.scale))
            if let english = entry.english { Text(english).font(InkFont.english(12 * typography.scale)).foregroundStyle(theme.inkSoft) }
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

    private func shadow(_ width: CGFloat) -> some View {
        Ellipse().fill(theme.ink.opacity(theme.isNight ? 0.3 : 0.07)).frame(width: width, height: 6).offset(y: 2)
    }
}

private extension VerticalAlignment {
    /// The table the still life stands on: the foot of each glass and bottle.
    enum Table: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d[.bottom] } }
    static let table = VerticalAlignment(Table.self)
}
