import Catalog
import Engine
import Ink
import SwiftUI

/// The four shelves of the home bar, in the order a bartender would lay them out.
enum ShelfTier: Int, CaseIterable, Sendable {
    case spirits, liqueursAndWine, mixers, fridgeAndPantry

    var name: String {
        switch self {
        case .spirits: L10n.tr("基酒")
        case .liqueursAndWine: L10n.tr("利口酒、葡萄酒与苦精")
        case .mixers: L10n.tr("汽水、果汁与糖浆")
        case .fridgeAndPantry: L10n.tr("冰箱与橱柜")
        }
    }

    var english: String {
        switch self {
        case .spirits: "Spirits"
        case .liqueursAndWine: "Liqueurs, wine & bitters"
        case .mixers: "Mixers"
        case .fridgeAndPantry: "Fridge & pantry"
        }
    }
}

/// How the cabinet names and files each kind. The shelf name and the detail page's "归类" both come from here,
/// so a bottle is never called one thing and shelved as another.
extension IngredientKind {
    var shelf: ShelfTier {
        switch self {
        case .spirit: .spirits
        case .liqueur, .wine, .bitters: .liqueursAndWine
        case .soda, .juice, .tea, .syrup: .mixers
        case .dairy, .fruit, .herb, .pantry: .fridgeAndPantry
        }
    }

    /// Short family name for a fact column, e.g. "利口酒". Vermouth, sparkling and still wine are all wines.
    var shortName: String {
        switch self {
        case .spirit: L10n.tr("基酒")
        case .liqueur: L10n.tr("利口酒")
        case .wine: L10n.tr("葡萄酒类")
        case .bitters: L10n.tr("苦精")
        case .soda: L10n.tr("汽水")
        case .juice: L10n.tr("果汁")
        case .tea: L10n.tr("茶饮")
        case .syrup: L10n.tr("糖浆")
        case .dairy: L10n.tr("奶与蛋")
        case .fruit: L10n.tr("水果")
        case .herb: L10n.tr("香草")
        case .pantry: L10n.tr("厨房常备")
        }
    }

    /// Like things stand together within a shelf: sodas next to sodas, juices next to juices.
    var shelfRank: Int { Self.shelfOrder.firstIndex(of: self) ?? Self.shelfOrder.count }

    private static let shelfOrder: [IngredientKind] = [.spirit, .liqueur, .wine, .bitters, .soda, .juice, .tea, .syrup,
                                                       .dairy, .fruit, .herb, .pantry]
}

/// One line of the shelf wall: a shelf's small label, or a row of bottles standing on a plank.
enum ShelfLine: Identifiable {
    case label(ShelfTier, count: Int)
    case row(ShelfTier, index: Int, entries: [CabinetEntry])

    var id: String {
        switch self {
        case .label(let tier, _): "label-\(tier.rawValue)"
        case .row(let tier, let index, _): "row-\(tier.rawValue)-\(index)"
        }
    }

    /// Entries grouped onto the four shelves, like things side by side, `columns` bottles to a plank.
    static func layout(_ entries: [CabinetEntry], columns: Int) -> [ShelfLine] {
        let byTier = Dictionary(grouping: entries.enumerated()) { $0.element.ingredient.kind.shelf }
        return ShelfTier.allCases.flatMap { tier -> [ShelfLine] in
            guard let items = byTier[tier] else { return [] }
            let sorted = items
                .sorted { ($0.element.ingredient.kind.shelfRank, $0.offset) < ($1.element.ingredient.kind.shelfRank, $1.offset) }
                .map(\.element)
            let rows = stride(from: 0, to: sorted.count, by: columns).enumerated().map { index, start in
                ShelfLine.row(tier, index: index, entries: Array(sorted[start..<min(start + columns, sorted.count)]))
            }
            return [.label(tier, count: sorted.count)] + rows
        }
    }
}

/// A shelf's name, written small above its first plank. The echo drops under a name that fills the line. They are two
/// texts: set as one run, the system spaces the "、" in the name half a character too wide.
struct ShelfLabel: View {
    let tier: ShelfTier
    let count: Int
    @Environment(\.inkTheme) private var theme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { words }
            VStack(alignment: .leading, spacing: 2) { words }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("{0}，{1} 样", tier.name, count))
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var words: some View {
        Text(verbatim: tier.name)
            .font(InkFont.item(15))
            .foregroundStyle(theme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
        if L10n.showsEnglishEcho(tier.english, title: tier.name) {
            Text(verbatim: tier.english).font(InkFont.english(14)).foregroundStyle(theme.inkSoft.opacity(0.75))
        }
    }
}

/// Bottles standing on one hand-drawn plank, names written underneath.
struct ShelfRow: View {
    let entries: [CabinetEntry]
    let columns: Int
    let seed: UInt64
    /// The picked bottles in selection mode; nil outside it.
    let selection: Set<IngredientID>?
    /// A line under each name, kept even where a bottle has none so the planks keep one pitch; nil for no such line.
    var hints: [IngredientID: String]?
    let tap: (CabinetEntry) -> Void
    let longPress: (CabinetEntry) -> Void

    static let bottleHeight: CGFloat = 96

    var body: some View {
        // A shelf of cans is lower than a shelf of bottles: trim the air above the tallest one.
        let trim = Self.bottleHeight * (entries.map { $0.product?.artwork == nil ? BottleIllustration.headroom(for: $0.ingredient.vessel) : 0 }.min() ?? 0)
        HStack(alignment: .top, spacing: 10) {
            ForEach(entries, id: \.shelfID) { entry in
                ShelfBottle(entry: entry, trim: trim, isSelected: selection.map { $0.contains(entry.id) },
                            hint: hints.map { $0[entry.id] ?? "" }, tap: { tap(entry) }, longPress: { longPress(entry) })
                    .equatable()
                    .frame(maxWidth: .infinity)
            }
            ForEach(entries.count..<max(columns, entries.count), id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            }
        }
        .background(alignment: .top) {
            ShelfPlank(seed: seed)
                .padding(.top, Self.bottleHeight - trim - ShelfPlank.surface - 1)
        }
    }
}

/// A bottle standing on the shelf with its name below. Running low is a small vermilion dot on the shelf edge,
/// not a line of text, so every name keeps the same two lines and every plank the same pitch.
/// Picked in selection mode, it is circled in red, like on the add-ingredients shelf. A hint, when given, is written small
/// under the name.
///
/// Equatable on what it shows, so picking one bottle redraws only that one, not the whole wall.
/// Actions are left out of the comparison: they only open this entry or write through the selection binding.
struct ShelfBottle: View, Equatable {
    let entry: CabinetEntry
    /// Empty space to cut from above the drawing, shared by the whole shelf row.
    let trim: CGFloat
    /// Nil outside selection mode; whether it is picked in it.
    let isSelected: Bool?
    /// Nil for no hint line; empty for an empty one.
    let hint: String?
    let tap: () -> Void
    let longPress: () -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.inkZoom) private var zoom
    @State private var sourceID = "shelf-bottle-" + UUID().uuidString

    nonisolated static func == (a: ShelfBottle, b: ShelfBottle) -> Bool {
        a.entry == b.entry && a.trim == b.trim && a.isSelected == b.isSelected && a.hint == b.hint
    }

    var body: some View {
        Button { zoom.from(sourceID) { tap() } } label: {
            VStack(spacing: 0) {
                ProductBottleIllustration(entry.ingredient, product: entry.product)
                    .inkZoomSource(sourceID)
                    .frame(height: ShelfRow.bottleHeight)
                    .padding(.top, -trim)
                    .background {
                        if let isSelected {
                            HandCircle(progress: isSelected ? 1 : 0, color: theme.accent, seed: InkRandom.hash(entry.id.rawValue))
                                .padding(.horizontal, -8)
                                .padding(.vertical, -5)
                                .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: isSelected)
                        }
                    }
                    // Running low: a vermilion sticker on the shelf edge, right under the bottle.
                    .overlay(alignment: .bottom) {
                        if entry.isRunningLow {
                            Circle().fill(theme.accent).frame(width: 6, height: 6).offset(y: 6.5)
                        }
                    }
                ZStack(alignment: .top) {
                    // Two lines are always reserved, so every plank on the wall has the same pitch.
                    Text(verbatim: L10n.tr("酒\n酒")).font(InkFont.body(13)).fixedSize(horizontal: false, vertical: true).hidden()
                    Text(entry.displayName)
                        .font(InkFont.body(13))
                        .foregroundStyle(theme.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, ShelfPlank.height + 5)
                if let hint {
                    ZStack {
                        Text(verbatim: "+0").hidden()
                        Text(hint)
                            .foregroundStyle(theme.inkSoft)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(InkFont.caption(12.5))
                    .monospacedDigit()
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Recognize only one action per touch; lifting after a hold must not also tap the bottle.
        .highPriorityGesture(
            LongPressGesture(minimumDuration: 0.5)
                .exclusively(before: TapGesture())
                .onEnded { gesture in
                    switch gesture {
                    case .first: longPress()
                    case .second: tap()
                    }
                }
        )
        .accessibilityIdentifier("cabinet-bottle-" + entry.shelfID)
        .accessibilityLabel(entry.displayName + (entry.isRunningLow ? L10n.tr("，快用完了") : ""))
        .accessibilityValue(hint ?? "")
        .accessibilityHint(isSelected == nil ? L10n.tr("查看详情") : "")
        .accessibilityAddTraits(isSelected == true ? .isSelected : [])
    }
}
