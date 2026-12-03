import Catalog
import Engine
import Ink
import SwiftUI

/// "我的酒柜" — what is at home, drawn as bottles on hand-drawn shelves; the one bottle worth buying next;
/// and the shopping list that brings new bottles in.
///
/// Top to bottom: title and a one-line count (adding is the app's navigation-bar button); the next bottle to buy (before that,
/// while the cabinet makes few drinks, 翻翻冰箱; or, when nothing can be made and no single bottle would help, a nudge to add
/// everyday things); the shopping list, folded after three rows; then the shelves.
/// An empty cabinet shows a ghost shelf with one "add" button instead, in the middle of the page when nothing else is on it.
///
/// Selection mode (`selection` not nil, entered from the navigation bar or by holding a bottle): a tap circles a bottle instead of opening it,
/// everything above the shelves steps back, and a bar pinned to the bottom marks the picked ones running low or takes them away.
public struct CabinetScreen: View {
    public struct Model: Sendable {
        public var entries: [CabinetEntry]
        public var shopping: [ShoppingEntry]
        /// From `NextBottleAdvisor`, best first. The best one not on the list yet is suggested under the title.
        public var suggestions: [BottleSuggestion]
        /// Drinks the cabinet makes as it is, with no swap.
        public var readyCount: Int
        /// Drinks it makes only by swapping something in (bourbon for rye).
        public var swapCount: Int
        public var catalog: Catalog
        /// Explain how ticking the shopping list works. Turn off once the user has ticked something.
        public var showsShoppingHint: Bool
        /// Offer 翻翻冰箱 before the next bottle: the cabinet makes few drinks and the kitchen would add some.
        public var showsKitchen: Bool

        public init(entries: [CabinetEntry], shopping: [ShoppingEntry], suggestions: [BottleSuggestion], readyCount: Int,
                    swapCount: Int = 0, catalog: Catalog, showsShoppingHint: Bool = true, showsKitchen: Bool = false) {
            self.entries = entries
            self.shopping = shopping
            self.suggestions = suggestions
            self.readyCount = readyCount
            self.swapCount = swapCount
            self.catalog = catalog
            self.showsShoppingHint = showsShoppingHint
            self.showsKitchen = showsKitchen
        }
    }

    public struct Actions {
        /// Open the add-ingredients flow.
        public var add: () -> Void
        /// Open a bottle's detail (`IngredientDetailScreen`).
        public var open: (CabinetEntry) -> Void
        /// Open "下一瓶买什么" (`NextBottleScreen`).
        public var openSuggestions: () -> Void
        /// Put something on the list; `reason` is the note shown under it, e.g. "为了尼格罗尼" or "快用完了".
        public var addToShoppingList: (Ingredient, _ reason: String?) -> Void
        /// Ticked off and handed over: take these off the list and into the cabinet, in one go. Called with everything
        /// crossed off, a few seconds after the last tick, on "放进酒柜", or when the page goes away. Until then a tick can
        /// be taken back.
        public var markBought: (Set<IngredientID>) -> Void
        /// Take it off the list without buying it.
        public var removeFromList: (ShoppingEntry) -> Void
        /// Selection mode: mark the picked bottles running low, or not.
        public var setRunningLow: (Set<IngredientID>, _ isRunningLow: Bool) -> Void
        /// Selection mode: take the picked bottles out of the cabinet. Already confirmed by the user.
        public var remove: (Set<IngredientID>) -> Void
        /// How many drinks makeable now would not be without these; said before taking them away.
        public var drinksLost: (Set<IngredientID>) -> Int
        /// Open 翻翻冰箱 (`KitchenScreen`).
        public var openKitchen: () -> Void
        /// Put the 翻翻冰箱 note away for the cabinet as it is.
        public var dismissKitchen: () -> Void

        public init(add: @escaping () -> Void, open: @escaping (CabinetEntry) -> Void, openSuggestions: @escaping () -> Void,
                    addToShoppingList: @escaping (Ingredient, _ reason: String?) -> Void, markBought: @escaping (Set<IngredientID>) -> Void,
                    removeFromList: @escaping (ShoppingEntry) -> Void,
                    setRunningLow: @escaping (Set<IngredientID>, _ isRunningLow: Bool) -> Void,
                    remove: @escaping (Set<IngredientID>) -> Void, drinksLost: @escaping (Set<IngredientID>) -> Int,
                    openKitchen: @escaping () -> Void = {}, dismissKitchen: @escaping () -> Void = {}) {
            self.add = add
            self.open = open
            self.openSuggestions = openSuggestions
            self.addToShoppingList = addToShoppingList
            self.markBought = markBought
            self.removeFromList = removeFromList
            self.setRunningLow = setRunningLow
            self.remove = remove
            self.drinksLost = drinksLost
            self.openKitchen = openKitchen
            self.dismissKitchen = dismissKitchen
        }
    }

    /// Taking several away, confirmed first with what it costs.
    private struct Removal {
        let ids: Set<IngredientID>
        let title: String
        let lost: Int
    }

    let model: Model
    let actions: Actions
    /// The bottles picked in selection mode; nil outside it.
    @Binding var selection: Set<IngredientID>?
    @State private var removal: Removal?
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(model: Model, actions: Actions, selection: Binding<Set<IngredientID>?> = .constant(nil)) {
        self.model = model
        self.actions = actions
        _selection = selection
    }

    /// Bottles per plank: fewer as names get bigger, so they never collide.
    @State private var shelfWidth: CGFloat = 390
    private var columns: Int {
        let phone = typeSize.isAccessibilitySize ? 2 : typeSize >= .xxLarge ? 3 : 4
        return max(phone, min(10, Int(max(0, shelfWidth - 44) / (typeSize.isAccessibilitySize ? 180 : typeSize >= .xxLarge ? 145 : 110))))
    }

    /// The best purchase not on the list yet: once it is added, the next one takes its place.
    private var next: (suggestion: BottleSuggestion, ingredient: Ingredient)? {
        let onList = Set(model.shopping.map(\.id))
        return model.suggestions.lazy
            .filter { !onList.contains($0.ingredient) }
            .compactMap { suggestion in model.catalog[suggestion.ingredient].map { (suggestion, $0) } }
            .first
    }

    private var runningLow: [Ingredient] {
        let onList = Set(model.shopping.map(\.id))
        return model.entries.filter { $0.isRunningLow && !onList.contains($0.id) }.map(\.ingredient)
    }

    /// The picked bottles still in the cabinet (one may have left meanwhile, synced from another device); nil outside selection mode.
    private var picked: [CabinetEntry]? {
        selection.map { ids in model.entries.filter { ids.contains($0.id) } }
    }

    public var body: some View {
        let next = self.next
        let runningLow = self.runningLow
        // Bottles at home, yet nothing to make and no single bottle that would change that.
        let isStarting = !model.entries.isEmpty && model.readyCount + model.swapCount == 0 && model.suggestions.isEmpty
        let hasList = !model.shopping.isEmpty || !runningLow.isEmpty
        if model.entries.isEmpty && !hasList {
            EmptyPage {
                header
            } content: {
                emptyShelf
            }
        } else {
            let isSelecting = selection != nil
            InkScroll {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    VStack(alignment: .leading, spacing: 0) {
                        if model.entries.isEmpty {
                            emptyShelf.padding(.top, 30)
                        } else if model.showsKitchen {
                            FridgeNote(open: actions.openKitchen) {
                                RingIconButton(L10n.tr("收起这条"), systemImage: "xmark", action: actions.dismissKitchen)
                            }
                            .padding(.top, 20)
                        } else if isStarting {
                            StarterNote(add: actions.add)
                                .padding(.top, 20)
                        } else if model.readyCount + model.swapCount < MenuScreen.fewReady {
                            nextNote(next)
                        }
                        if hasList {
                            ShoppingList(entries: model.shopping, runningLow: runningLow, showsHint: model.showsShoppingHint,
                                         markBought: actions.markBought, remove: actions.removeFromList,
                                         addRunningLow: { addRunningLow(runningLow) })
                                .padding(.top, 30)
                        }
                    }
                    // Picking bottles: what sits above the shelves steps back, in place, so the shelves do not jump.
                    .disabled(isSelecting)
                    .opacity(isSelecting ? 0.35 : 1)
                    if !model.entries.isEmpty {
                        MenuSectionHeader(L10n.tr("柜子里"), english: "On the shelves")
                            .padding(.top, 34)
                        shelves
                        if model.readyCount + model.swapCount >= MenuScreen.fewReady, !model.suggestions.isEmpty {
                            Button(action: actions.openSuggestions) {
                                Label(L10n.tr("下一瓶买什么"), systemImage: "arrow.forward")
                                    .labelStyle(InkLabelStyle(iconTrailing: true))
                            }
                            .buttonStyle(.inkQuiet)
                            .padding(.top, 24)
                        }
                    }
                    Color.clear.frame(height: 40)
                }
                .padding(.horizontal, 22)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { shelfWidth = $0 }
            .background(PaperBackground())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let picked { selectionBar(picked) }
            }
            .sensoryFeedback(.selection, trigger: selection) { old, new in
                guard let new else { return false }
                return old != nil || !new.isEmpty
            }
        }
    }

    // MARK: Sections

    private var emptyShelf: some View {
        EmptyShelf(title: L10n.tr("酒柜还空着"), message: L10n.tr("把家里的酒、汽水和果汁摆上来，小酒单就知道你今晚能调什么。"),
                   actionTitle: L10n.tr("摆上第一瓶"), action: actions.add)
    }

    /// Adding lives in the navigation bar, like every page's buttons.
    private var header: some View {
        TabPageHeader(L10n.tr("酒柜"), english: "Home Bar") {
            if !model.entries.isEmpty { summary }
        }
    }

    /// "17 样材料 · 今晚能调 7 杯" as one run of text, so it wraps rather than clips at large sizes. Only drinks that need no
    /// swap count; the rest get a quieter line of their own, or the count when they are all there is, as on 今晚能调.
    private var summary: some View {
        let ready = model.readyCount, swaps = model.swapCount
        let drinks = ready > 0 ? L10n.count("今晚能调 {0} 杯", ready)
            : swaps > 0 ? L10n.count("换一样材料能调 {0} 杯", swaps) : L10n.tr("还调不出一杯")
        return VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: L10n.count("{0} 样材料", model.entries.count) + " · " + drinks)
            if ready > 0, swaps > 0 { CountText("另有 {0} 杯换一样材料也能调", count: swaps) }
        }
        .monospacedDigit()
    }

    /// The next purchase. A ZStack, so the outgoing suggestion and the incoming one cross-fade in place.
    private func nextNote(_ next: (suggestion: BottleSuggestion, ingredient: Ingredient)?) -> some View {
        ZStack(alignment: .topLeading) {
            if let next {
                NextBottleNote(suggestion: next.suggestion, ingredient: next.ingredient,
                               fromKitchen: model.catalog.isKitchenStaple(next.ingredient.id),
                               add: { actions.addToShoppingList(next.ingredient, ShoppingReason.unlocking(next.suggestion.unlocks)) },
                               more: actions.openSuggestions)
                    .padding(.top, 20)
                    .id(next.ingredient.id)
                    // Handed to the list: this one slides away and the next best takes its place.
                    .transition(.ink(.asymmetric(insertion: .opacity.combined(with: .offset(x: layoutDirection == .rightToLeft ? -28 : 28)),
                                                 removal: .opacity.combined(with: .offset(x: layoutDirection == .rightToLeft ? 28 : -28))), reduceMotion: reduceMotion))
            }
        }
        .animation(Animation.ink(.easeOut(duration: 0.35), reduceMotion: reduceMotion), value: next?.ingredient.id)
    }

    private var shelves: some View {
        InkLazyStack {
            ForEach(Array(ShelfLine.layout(model.entries.flatMap(\.shelfEntries), columns: columns).enumerated()), id: \.element.id) { offset, line in
                switch line {
                case .label(let tier, let count):
                    ShelfLabel(tier: tier, count: count)
                        .padding(.top, offset == 0 ? 16 : 18)
                        .padding(.bottom, 8)
                case .row(let tier, let index, let entries):
                    ShelfRow(entries: entries, columns: columns, seed: InkRandom.hash(tier.name) &+ UInt64(index),
                             selection: selection, tap: tap, longPress: select)
                        .padding(.top, index == 0 ? 0 : 16)
                }
            }
        }
    }

    /// Opens a bottle; while picking, circles it or rubs the circle out.
    private func tap(_ entry: CabinetEntry) {
        if selection == nil {
            actions.open(entry)
        } else {
            selection?.formSymmetricDifference([entry.id])
        }
    }

    /// Holding a bottle starts selection with it picked, preserving any bottles already picked.
    private func select(_ entry: CabinetEntry) {
        withAnimation(Animation.ink(.easeOut(duration: 0.25), reduceMotion: reduceMotion)) {
            var ids = selection ?? []
            ids.insert(entry.id)
            selection = ids
        }
    }

    /// Selection mode's actions, pinned above the persistent tab bar. Side by side when both fit, stacked when they do not.
    private func selectionBar(_ picked: [CabinetEntry]) -> some View {
        let ids = Set(picked.map(\.id))
        let allLow = !picked.isEmpty && picked.allSatisfy(\.isRunningLow)
        let mark = Button { actions.setRunningLow(ids, !allLow) } label: {
            Text(allLow ? L10n.tr("取消快用完") : L10n.tr("标为快用完")).frame(maxWidth: .infinity)
        }
        .buttonStyle(.inkSecondary)
        .accessibilityIdentifier("cabinet-mark-picked")
        let remove = Button {
            let title = picked.count == 1 ? L10n.tr("拿走{0}？", picked[0].ingredient.name) : L10n.tr("拿走这 {0} 样？", picked.count)
            removal = Removal(ids: ids, title: title, lost: actions.drinksLost(ids))
        } label: {
            Text(L10n.tr("拿走")).frame(maxWidth: .infinity)
        }
        .buttonStyle(.ink)
        .accessibilityIdentifier("cabinet-remove-picked")
        .confirmationDialog(Text(verbatim: removal?.title ?? ""),
                            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }),
                            titleVisibility: .visible, presenting: removal) { removal in
            Button(L10n.tr("拿走"), role: .destructive) { actions.remove(removal.ids) }
            Button(L10n.tr("留着"), role: .cancel) {}
        } message: { removal in
            Text(verbatim: removal.lost > 0 ? L10n.tr("拿走后，能调的酒会少 {0} 杯。", removal.lost)
                : L10n.tr("拿走后，现在能调的酒都还能调。"))
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { mark; remove }
            VStack(spacing: 10) { remove; mark }
        }
        .disabled(picked.isEmpty)
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background { PaperFade(edge: .bottom, length: 18) }
    }

    private func addRunningLow(_ items: [Ingredient]) {
        for ingredient in items { actions.addToShoppingList(ingredient, ShoppingReason.runningLow.stored) }
    }
}

/// A line under the page title: a small drawing, a sentence, where tapping it goes, and one round action.
/// The drawing, sentence and "→" line are one button; the round action is the only other one.
struct ShelfNote<Drawing: View, Action: View>: View {
    @ViewBuilder let drawing: Drawing
    let title: Text
    /// Says where tapping the note goes; drawn with "→".
    let destination: String
    let open: () -> Void
    let label: String
    let hint: String
    @ViewBuilder let action: Action
    @Environment(\.inkTheme) private var theme

    /// How tall a drawing stands beside the sentence.
    static var drawingHeight: CGFloat { 54 }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: open) {
                HStack(alignment: .center, spacing: 14) {
                    drawing
                    VStack(alignment: .leading, spacing: 2) {
                        title
                            .font(InkFont.item(17))
                            .foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(alignment: .center, spacing: 5) {
                            Text(destination)
                            Image(systemName: "arrow.forward").font(.system(size: 13, weight: .regular))
                        }
                        .font(InkFont.caption(13.5))
                        .foregroundStyle(theme.inkSoft)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .accessibilityAddTraits(.isButton)
            Spacer(minLength: 0)
            action
                .padding(.trailing, -4)
        }
    }
}

/// A bottle at a note's height, the air above and beside it trimmed so it starts on the text edge above.
struct NoteBottle: View {
    let vessel: VesselShape
    let color: String
    let seed: UInt64

    var body: some View {
        let height = ShelfNote<EmptyView, EmptyView>.drawingHeight
        BottleIllustration(vessel: vessel, color: color, seed: seed)
            .frame(height: height)
            .padding(.top, -height * BottleIllustration.headroom(for: vessel))
            .padding(.horizontal, -height * 0.6 * BottleIllustration.sideroom(for: vessel))
    }
}

/// The one purchase that opens up the most drinks: "添上甜味美思，就能调尼格罗尼". Something from the kitchen list (limes,
/// lemon juice) is no bottle: it is picked up at the grocery store, "去超市带点青柠，就能调莫吉托".
struct NextBottleNote: View {
    let suggestion: BottleSuggestion
    let ingredient: Ingredient
    /// One of the kitchen's everyday things (`Catalog.isKitchenStaple`).
    let fromKitchen: Bool
    let add: () -> Void
    let more: () -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let count = suggestion.unlocks.count
        let first = suggestion.unlocks.first?.name ?? ""
        let names = suggestion.unlocks.map(\.name).joined(separator: L10n.listSeparator)
        let title = switch (fromKitchen, count > 1) {
        case (false, true): Text(L10n.tr("添上{0}，就能调{1}等 {2} 款酒", ingredient.name, first, count)).tightPunctuation()
        case (false, false): Text(verbatim: L10n.tr("添上{0}，就能调{1}", ingredient.name, first))
        case (true, true): Text(L10n.tr("去超市带点{0}，就能调{1}等 {2} 款酒", ingredient.name, first, count)).tightPunctuation()
        case (true, false): Text(verbatim: L10n.tr("去超市带点{0}，就能调{1}", ingredient.name, first))
        }
        let label = fromKitchen ? L10n.tr("去超市带点{0}，就能调{1}", ingredient.name, names)
            : L10n.tr("下一瓶：{0}，就能调{1}", ingredient.purchasePhrase, names)
        ShelfNote(drawing: { NoteBottle(vessel: ingredient.vessel, color: ingredient.color, seed: InkRandom.hash(ingredient.id.rawValue)) },
                  title: title, destination: L10n.tr("看看还能买什么"), open: more,
                  label: label, hint: L10n.tr("看看还有哪些值得买")) {
            ShoppingListButton(name: ingredient.name, isOnList: false, add: add)
        }
    }
}

/// Bottles at home but nothing makeable, and no single purchase would change that: mixers are what is missing.
/// One element for VoiceOver; the round "+" repeats the line's own action for the eye.
struct StarterNote: View {
    let add: () -> Void

    var body: some View {
        ShelfNote(drawing: { NoteBottle(vessel: .smallBottle, color: "#F2C14E", seed: 5) },
                  title: Text(L10n.tr("先把家里常备的也摆上来")), destination: L10n.tr("汽水、果汁、糖浆都算"), open: add,
                  label: L10n.tr("先把家里常备的也摆上来，汽水、果汁、糖浆都算"), hint: L10n.tr("添加材料")) {
            RingIconButton(L10n.tr("添加材料"), systemImage: "plus", action: add)
                .accessibilityHidden(true)
        }
    }
}
