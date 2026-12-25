import Catalog
import Engine
import Ink
import SwiftUI

/// "今晚能调" — what the cabinet makes tonight, pushed from its cover on 配方: a mood and a base spirit to narrow it down
/// (together, when both are picked), every drink ready now, then those ready with a swap, then the ones a single bottle
/// away, each with a "+" for the shopping list. The title counts only drinks that need no swap. With nothing ready the
/// page leads to the cabinet, and over an empty one it says only that.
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
        /// Nothing is at home yet, so what a single bottle would make says nothing about this reader.
        public var cabinetIsEmpty: Bool

        public init(ready: [DrinkSummary], almost: [DrinkSummary], onShoppingList: Set<IngredientID> = [], catalog: Catalog,
                    cabinetIsEmpty: Bool = false) {
            self.ready = ready
            self.almost = almost
            self.onShoppingList = onShoppingList
            self.catalog = catalog
            self.cabinetIsEmpty = cabinetIsEmpty
        }
    }

    public struct Actions {
        public var open: (Recipe) -> Void
        public var addToShoppingList: (Ingredient) -> Void
        /// Open 翻翻冰箱 (`KitchenScreen`), offered while nothing is ready; nil when the kitchen would add nothing.
        public var openKitchen: (() -> Void)?
        /// Go to the cabinet to add bottles, offered while nothing is ready.
        public var openCabinet: (() -> Void)?

        public init(open: @escaping (Recipe) -> Void, addToShoppingList: @escaping (Ingredient) -> Void,
                    openKitchen: (() -> Void)? = nil, openCabinet: (() -> Void)? = nil) {
            self.open = open
            self.addToShoppingList = addToShoppingList
            self.openKitchen = openKitchen
            self.openCabinet = openCabinet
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
            if model.ready.isEmpty && (model.almost.isEmpty || model.cabinetIsEmpty) {
                // Nothing at home yet, or the cabinet emptied (on another device, say) while this page was open.
                EmptyPage {
                    StudioHeader("Ready tonight", title: L10n.tr("今晚能调"), identifier: "tonight.title")
                } content: {
                    if let openKitchen = actions.openKitchen {
                        VStack(spacing: 0) {
                            FridgeIllustration().frame(height: 92)
                            BalancedText(L10n.tr("家里的酒还调不出一杯。先看看厨房里有什么，也许就够了。"), alignment: .center) {
                                $0.font(InkFont.body(16)).foregroundStyle(theme.inkSoft).lineSpacing(3)
                            }
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 300)
                            .padding(.top, 22)
                            Button(L10n.tr("翻翻冰箱"), action: openKitchen)
                                .buttonStyle(.ink)
                                .padding(.top, 22)
                            cabinetButton.padding(.top, 10)
                        }
                    } else {
                        // With nothing at home the button says it all, and opens the shelves to pick from.
                        EmptyGlass(glass: .coupe, note: model.cabinetIsEmpty ? nil : L10n.tr("家里的酒还调不出一杯。去酒柜添几样，这里就会列出来。")) {
                            cabinetButton
                        }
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
            InkLazyStack {
                VStack(alignment: .leading, spacing: 4) {
                    switch headline {
                    case .ready:
                        StudioHeader("Ready tonight", sentence: L10n.count("今晚能调 {0} 杯", exact.count), identifier: "tonight.title")
                    case .swaps:
                        StudioHeader("With a swap", sentence: L10n.count("换一样材料能调 {0} 杯", substitutes.count), identifier: "tonight.title")
                        Text(verbatim: L10n.tr("风味会有变化，开始前核对替代材料。"))
                    case .almost:
                        StudioHeader("One bottle away", sentence: L10n.count("只差一样的 {0} 杯", almost.count), identifier: "tonight.title")
                        Text(verbatim: L10n.tr("再买一样就能调。点右边的小推车，放进购物清单。"))
                    }
                }
                .font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                if headline == .almost {
                    if let openKitchen = actions.openKitchen { FridgeNote(open: openKitchen).padding(.top, 18) }
                    cabinetButton.padding(.top, 18)
                }
                choices(spirits, active: spirit)
                    .padding(.top, 14).padding(.bottom, 6)
                    .padding(.horizontal, -22)
                // The masthead has just counted these.
                ForEach(exact) { drink in
                    Button { actions.open(drink.recipe) } label: { MenuRow(drink) }.buttonStyle(.plain)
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
    }

    @ViewBuilder private var cabinetButton: some View {
        if let openCabinet = actions.openCabinet {
            Button(model.cabinetIsEmpty ? L10n.tr("摆上第一瓶") : L10n.tr("去酒柜添几瓶"), action: openCabinet)
                .buttonStyle(.inkSecondary)
                .accessibilityIdentifier("tonight.cabinet")
        }
    }

    /// Moods, then base spirits, on one line that scrolls: one of each can be circled. The words start on the text edge.
    private func choices(_ spirits: [DrinkFamily], active: DrinkFamily?) -> some View {
        InkScroll(.horizontal) {
            HStack(spacing: 0) {
                HStack(spacing: 2) {
                    ForEach(Mood.allCases) { option in
                        CircleChoice(option.name, selected: mood == option) { mood = mood == option ? nil : option }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(L10n.tr("按口味"))
                // One spirit leaves nothing to choose between.
                if spirits.count > 1 {
                    theme.inkFaint.frame(width: 1, height: 18).padding(.horizontal, 12).accessibilityHidden(true)
                    HStack(spacing: 2) {
                        ForEach(spirits, id: \.self) { option in
                            CircleChoice(option.name, selected: active == option) { spirit = active == option ? nil : option }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(L10n.tr("按基酒筛选"))
                }
            }
            .padding(.horizontal, 8)
        }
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
                // A long name asks for a few points more than the row has, which would push the page past its margin.
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            if let missing = drink.missing.first {
                ShoppingListButton(ingredient: missing, isOnList: onList, add: add)
            }
        }
    }
}
