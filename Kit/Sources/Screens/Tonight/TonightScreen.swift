import Catalog
import Engine
import Ink
import SwiftUI

/// "今晚能调" — what the cabinet makes tonight, pushed from its cover on 配方: a mood and a base spirit to narrow it down
/// (together, when both are picked), every drink ready now, then those ready with a swap, then the ones a single bottle
/// away, each with a "+" for the shopping list. The title counts only drinks that need no swap.
/// The app offers to turn the currently shown drinks into an editable saved menu.
public struct TonightScreen: View {
    public struct Model: Sendable {
        /// Drinks makeable now, best first.
        public var ready: [DrinkSummary]
        /// Drinks missing exactly one thing.
        public var almost: [DrinkSummary]
        /// Ingredients already on the shopping list; their "+" shows a tick instead.
        public var onShoppingList: Set<IngredientID>
        /// Places each drink under its base spirit.
        public var catalog: Catalog

        public init(ready: [DrinkSummary], almost: [DrinkSummary], onShoppingList: Set<IngredientID> = [], catalog: Catalog) {
            self.ready = ready
            self.almost = almost
            self.onShoppingList = onShoppingList
            self.catalog = catalog
        }
    }

    public struct Actions {
        public var open: (Recipe) -> Void
        public var addToShoppingList: (Ingredient) -> Void
        /// Open 翻翻冰箱 (`KitchenScreen`), offered while nothing is ready; nil when the kitchen would add nothing.
        public var openKitchen: (() -> Void)?

        public init(open: @escaping (Recipe) -> Void, addToShoppingList: @escaping (Ingredient) -> Void, openKitchen: (() -> Void)? = nil) {
            self.open = open
            self.addToShoppingList = addToShoppingList
            self.openKitchen = openKitchen
        }
    }

    let model: Model
    let actions: Actions
    @Binding var mood: Mood?
    /// A base spirit from `DrinkFamily.spirits`.
    @Binding var spirit: DrinkFamily?
    @Environment(\.inkTheme) private var theme

    public init(model: Model, mood: Binding<Mood?>, spirit: Binding<DrinkFamily?>, actions: Actions) {
        self.model = model
        _mood = mood
        _spirit = spirit
        self.actions = actions
    }

    /// The drinks shown, with the mood and the base spirit applied. The app offers these as candidates for a saved menu.
    nonisolated public static func shown(_ drinks: [DrinkSummary], mood: Mood?, spirit: DrinkFamily? = nil, in catalog: Catalog) -> [DrinkSummary] {
        drinks.filter { drink in
            mood.map { $0.matches(drink.recipe, strength: drink.strength) } ?? true
                && spirit.map { DrinkFamily.of(drink.recipe, in: catalog).spirit == $0 } ?? true
        }
    }

    /// The base spirits among tonight's drinks, so no choice leads nowhere.
    private var spirits: [DrinkFamily] {
        let present = Set((model.ready + model.almost).map { DrinkFamily.of($0.recipe, in: model.catalog).spirit })
        return DrinkFamily.spirits.filter(present.contains)
    }

    public var body: some View {
        let spirits = self.spirits
        Group {
            if model.ready.isEmpty && model.almost.isEmpty {
                // The cabinet emptied (on another device, say) while this page was open.
                EmptyPage {
                    PageHeader(L10n.tr("今晚能调"), english: "Ready tonight")
                } content: {
                    if let openKitchen = actions.openKitchen {
                        VStack(spacing: 0) {
                            FridgeIllustration().frame(height: 92)
                            Text(verbatim: L10n.tr("家里的酒还调不出一杯。先看看厨房里有什么，也许就够了。"))
                                .font(InkFont.body(16))
                                .foregroundStyle(theme.inkSoft)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 22)
                            Button(L10n.tr("翻翻冰箱"), action: openKitchen)
                                .buttonStyle(.ink)
                                .padding(.top, 22)
                        }
                    } else {
                        Text(verbatim: L10n.tr("家里的酒还调不出一杯。去酒柜添几样，这里就会列出来。"))
                            .font(InkFont.body(16))
                            .foregroundStyle(theme.inkSoft)
                            .multilineTextAlignment(.center)
                    }
                }
            } else {
                menu(spirits)
            }
        }
        // A spirit that left tonight's drinks (the cabinet changed, even down to nothing) is let go, so menu creation
        // matches the page. Watched from here, the empty page sees it too.
        .onChange(of: spirits) { if let spirit, !spirits.contains(spirit) { self.spirit = nil } }
    }

    private func menu(_ spirits: [DrinkFamily]) -> some View {
        // A spirit that has just left tonight's drinks narrows nothing, until `onChange` above lets it go.
        let spirit = spirits.contains { $0 == self.spirit } ? self.spirit : nil
        let ready = Self.shown(model.ready, mood: mood, spirit: spirit, in: model.catalog)
        let almost = Self.shown(model.almost, mood: mood, spirit: spirit, in: model.catalog)
        let exact = ready.filter { !$0.usesSubstitute }
        let substitutes = ready.filter(\.usesSubstitute)
        let headline = Headline(model.ready)
        return InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(english: headline.english) {
                    Group {
                        switch headline {
                        case .ready: CountText("今晚能调 {0} 杯", count: exact.count, numberFont: InkFont.hand(52), numberColor: theme.accent)
                        case .swaps: CountText("换一样材料能调 {0} 杯", count: substitutes.count, numberFont: InkFont.hand(52), numberColor: theme.accent)
                        case .almost: CountText("只差一样的 {0} 杯", count: almost.count, numberFont: InkFont.hand(52), numberColor: theme.accent)
                        }
                    }
                    .font(InkFont.display())
                    .fixedSize(horizontal: false, vertical: true)
                } subtitle: {
                    switch headline {
                    case .ready:
                        VStack(alignment: .leading, spacing: 4) {
                            if !substitutes.isEmpty { CountText("另有 {0} 杯换一样材料也能调", count: substitutes.count) }
                            Text(verbatim: L10n.tr("挑个心情，或者从第一杯开始。"))
                        }
                    case .swaps: Text(verbatim: L10n.tr("风味会有变化，开始前核对替代材料。"))
                    case .almost: Text(verbatim: L10n.tr("再买一样就能调。点右边的小推车，放进购物清单。"))
                    }
                }
                if headline == .almost, let openKitchen = actions.openKitchen {
                    FridgeNote(open: openKitchen).padding(.top, 18)
                }
                moodPicker
                    .padding(.top, 18)
                    .padding(.horizontal, -22)
                // One spirit leaves nothing to choose between.
                if spirits.count > 1 {
                    spiritPicker(spirits, active: spirit)
                        .padding(.top, 2)
                        .padding(.horizontal, -22)
                }
                if !exact.isEmpty {
                    MenuSectionHeader(L10n.tr("现在就能调"), english: "Ready now", count: exact.count).padding(.top, 26)
                    ForEach(exact) { drink in
                        Button { actions.open(drink.recipe) } label: { MenuRow(drink) }.buttonStyle(.plain)
                    }
                }
                if !substitutes.isEmpty {
                    // When swaps are all there is, the page title and its line already say so.
                    if headline == .swaps {
                        Color.clear.frame(height: 12)
                    } else {
                        MenuSectionHeader(L10n.tr("替代后可调"), english: "With a swap", count: substitutes.count).padding(.top, 26)
                        Text(verbatim: L10n.tr("风味会有变化，开始前核对替代材料。")).font(InkFont.caption(14)).foregroundStyle(theme.inkSoft)
                    }
                    ForEach(substitutes) { drink in
                        Button { actions.open(drink.recipe) } label: { MenuRow(drink) }.buttonStyle(.plain)
                    }
                }
                if ready.isEmpty, mood != nil || spirit != nil, !model.ready.isEmpty || almost.isEmpty {
                    Text(verbatim: spirit == nil ? L10n.tr("这个口味今晚还调不出来，换个心情试试。") : L10n.tr("这样的酒今晚还调不出来，换个口味或基酒试试。"))
                        .font(InkFont.body()).foregroundStyle(theme.inkSoft).padding(.top, 30)
                }
                if !almost.isEmpty {
                    // Without ready drinks the page title already says it.
                    if headline == .almost {
                        Color.clear.frame(height: 12)
                    } else {
                        MenuSectionHeader(L10n.tr("只差一样"), english: "One bottle away", count: almost.count)
                            .padding(.top, 34)
                    }
                    ForEach(almost) { drink in
                        AlmostRow(drink: drink, onList: drink.missing.first.map { model.onShoppingList.contains($0.id) } ?? false,
                                  open: { actions.open(drink.recipe) }, add: actions.addToShoppingList)
                    }
                }
                Color.clear.frame(height: 40)
            }
            .padding(.horizontal, 22)
        }
        .background(PaperBackground())
    }

    /// What the page leads with, by what the cabinet makes before a mood or spirit narrows it: drinks ready as they are;
    /// failing those, drinks ready with a swap; failing those, drinks one bottle away (as its cover on 酒单 says).
    /// A swap never counts as ready: beside ready drinks it gets a quieter line of its own.
    private enum Headline {
        case ready, swaps, almost

        init(_ ready: [DrinkSummary]) {
            self = ready.contains { !$0.usesSubstitute } ? .ready : ready.isEmpty ? .almost : .swaps
        }

        var english: String {
            switch self {
            case .ready: "Ready tonight"
            case .swaps: "With a swap"
            case .almost: "One bottle away"
            }
        }
    }

    /// Under the moods, the same way.
    private func spiritPicker(_ spirits: [DrinkFamily], active: DrinkFamily?) -> some View {
        CircleChoiceRow(spirits, selected: active, name: \.name) { spirit = $0 }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L10n.tr("按基酒筛选"))
    }

    private var moodPicker: some View {
        CircleChoiceRow(Mood.allCases, selected: mood, name: \.name) { mood = $0 }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L10n.tr("按口味"))
    }
}

struct AlmostRow: View {
    let drink: DrinkSummary
    let onList: Bool
    let open: () -> Void
    let add: (Ingredient) -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: open) { MenuRow(drink, showsStatus: true) }
                .buttonStyle(.plain)
            if let missing = drink.missing.first {
                ShoppingListButton(ingredient: missing, isOnList: onList, add: add)
            }
        }
    }
}
