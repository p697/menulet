import Catalog
import Engine
import Ink
import SwiftUI

/// "翻翻冰箱" — before buying anything, the everyday things most kitchens already have, on the shelves of an open fridge.
///
/// Circling one rolls the count of drinks it adds to the cabinet. Under each of the rest is what circling it would add,
/// or which other one it needs ("配白糖 +3"); nothing under one that wouldn't help. The button puts what is circled into
/// the cabinet, never taking anything out. Present it in a `NavigationStack`, which carries the ×.
public struct KitchenScreen: View {
    public struct Model: Sendable {
        /// The cabinet as it is, and the kitchen things it lacks.
        public var advisor: KitchenAdvisor
        public var catalog: Catalog

        public init(advisor: KitchenAdvisor, catalog: Catalog) {
            self.advisor = advisor
            self.catalog = catalog
        }
    }

    public struct Actions {
        /// Put these into the cabinet.
        public var add: (Set<IngredientID>) -> Void
        public var close: () -> Void

        public init(add: @escaping (Set<IngredientID>) -> Void, close: @escaping () -> Void) {
            self.add = add
            self.close = close
        }
    }

    let model: Model
    let actions: Actions
    @State private var circled: Set<IngredientID>
    @State private var memo = Memo<Set<IngredientID>, KitchenAdvisor.Advice>()
    /// Counts the user's own taps, so each says once, by touch, whether it made more drinks.
    @State private var taps = 0
    @State private var added = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter circled: what starts circled; the gallery draws a fridge mid-way.
    public init(model: Model, actions: Actions, circled: Set<IngredientID> = []) {
        self.model = model
        self.actions = actions
        _circled = State(initialValue: circled)
    }

    /// Like the cabinet's shelves: fewer to a shelf as names get bigger.
    private var columns: Int { typeSize.isAccessibilitySize ? 2 : typeSize >= .xxLarge ? 3 : 4 }

    public var body: some View {
        let advice = memo(circled) { model.advisor.advice(circling: $0) }
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(L10n.tr("翻翻冰箱"), english: "Raid the fridge") {
                    Text(verbatim: L10n.tr("先别买。家里本来就有的，圈出来。"))
                }
                CountText("多调 {0} 杯", count: advice.gained, numberFont: InkFont.hand(52),
                          numberColor: advice.gained > 0 ? theme.accent : theme.inkSoft)
                    .font(InkFont.headline(22))
                    .foregroundStyle(theme.ink)
                    .padding(.top, 10)
                fridge(advice.hints)
                    .padding(.top, 14)
                if model.advisor.items.contains("sugar") {
                    Text(verbatim: L10n.tr("白砂糖和热水 1:1 化开，就是糖浆。"))
                        .font(InkFont.caption(13.5))
                        .foregroundStyle(theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                }
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 22)
        }
        .inkBottomBar {
            Button {
                added = true
                actions.add(circled)
            } label: {
                Text(advice.gained > 0 ? L10n.count("放进酒柜（+{0} 杯）", advice.gained) : L10n.tr("放进酒柜"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.ink)
            .disabled(circled.isEmpty)
        }
        .sheetCloseButton(actions.close)
        .background(PaperBackground())
        .sensoryFeedback(trigger: TapFeedback(taps: taps, drinks: advice.gained)) { old, new in
            guard new.taps != old.taps else { return nil }
            return new.drinks > old.drinks ? .increase : .selection
        }
        .sensoryFeedback(.success, trigger: added) { _, added in added }
    }

    /// The kitchen's things standing on the fridge's shelves, inside its frame: the page's one frame.
    private func fridge(_ hints: [IngredientID: KitchenHint]) -> some View {
        let items = model.advisor.items.compactMap { model.catalog[$0] }.map { CabinetEntry(ingredient: $0) }
        let notes = hints.mapValues(note)
        return VStack(spacing: 18) {
            ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
                ShelfRow(entries: Array(items[start..<min(start + columns, items.count)]), columns: columns,
                         seed: 61 &+ UInt64(start), selection: circled, hints: notes, tap: toggle, longPress: toggle)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 18)
        .padding(.bottom, 12)
        .background(HandFrame(seed: 29, color: theme.ink.opacity(0.85)))
    }

    /// "+3", or "配白糖 +3".
    private func note(_ hint: KitchenHint) -> String {
        switch hint {
        case .adds(let count): "+\(count)"
        case .pairs(let partner, let count): L10n.tr("配{0} +{1}", model.catalog[partner]?.name ?? "", count)
        }
    }

    private func toggle(_ entry: CabinetEntry) {
        circled.formSymmetricDifference([entry.id])
        taps += 1
    }
}

/// A tap, and how many drinks the circled things make after it.
private struct TapFeedback: Equatable {
    let taps: Int
    let drinks: Int
}

/// 翻翻冰箱's way in: an open fridge and "先别买，翻翻冰箱". The round action, when there is one, puts the note away.
struct FridgeNote<Action: View>: View {
    let open: () -> Void
    @ViewBuilder let action: Action

    var body: some View {
        ShelfNote(drawing: { FridgeIllustration().frame(height: ShelfNote<EmptyView, EmptyView>.drawingHeight) },
                  title: Text(verbatim: L10n.tr("先别买，翻翻冰箱")), destination: L10n.tr("看看厨房里有什么"), open: open,
                  label: L10n.tr("先别买，翻翻冰箱"), hint: L10n.tr("看看厨房里有什么"), action: { action })
    }
}

extension FridgeNote where Action == EmptyView {
    init(open: @escaping () -> Void) {
        self.init(open: open) { EmptyView() }
    }
}
