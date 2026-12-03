import Catalog
import Engine
import Ink
import SwiftUI

/// One bottle up close, shown as a sheet: what it is, and what it goes into.
///
/// Three states, by what is at home:
/// - **Owned** (`entry`): a "快用完了" switch (with "加到购物清单" once on), and "从酒柜拿走" at the bottom behind a confirmation.
/// - **Covered** (`coveredBy`): "你有伦敦干金酒，可以直接用。" and a quiet "也想备一份"; nothing urges buying it.
/// - **Missing**: a bar pinned to the bottom with "加入购物清单" and "我已经有了".
///
/// Drinks that use it are grouped as makeable now / makeable with just this / still missing something else,
/// each group folded after five.
///
/// Present it in a `NavigationStack` with `sheetCloseButton`: the way out is the system's "×" in the toolbar.
public struct IngredientDetailScreen: View {
    public struct Model: Sendable {
        /// The user's bottle of exactly this ingredient (same id). Nil when they do not have this very one,
        /// even if `coveredBy` says something at home already does its job.
        public var entry: CabinetEntry?
        /// An owned ingredient that fully covers this one: a broader or narrower form of the same thing
        /// (London dry gin at home covers "金酒"). Use `Matcher.covering(_:in:)`; nil when `entry` is set or nothing covers it.
        public var coveredBy: Ingredient?
        public var ingredient: Ingredient
        /// Every drink that calls for it (at any level of specificity), summarised for the current cabinet.
        public var usedIn: [DrinkSummary]
        /// Already on the shopping list.
        public var isOnList: Bool
        public var catalog: Catalog

        public init(entry: CabinetEntry?, coveredBy: Ingredient? = nil, ingredient: Ingredient, usedIn: [DrinkSummary],
                    isOnList: Bool, catalog: Catalog) {
            self.entry = entry
            self.coveredBy = coveredBy
            self.ingredient = ingredient
            self.usedIn = usedIn
            self.isOnList = isOnList
            self.catalog = catalog
        }
    }

    public struct Actions {
        /// Flip the owned bottle's "running low" mark.
        public var toggleRunningLow: () -> Void
        /// Put it on the list; `reason` is the note shown under it, e.g. "为了尼格罗尼" or "快用完了".
        public var addToShoppingList: (Ingredient, _ reason: String?) -> Void
        /// Take it out of the cabinet. Already confirmed by the user.
        public var remove: () -> Void
        /// "我已经有了": put it in the cabinet.
        public var add: () -> Void
        public var openRecipe: (Recipe) -> Void

        public init(toggleRunningLow: @escaping () -> Void, addToShoppingList: @escaping (Ingredient, _ reason: String?) -> Void,
                    remove: @escaping () -> Void, add: @escaping () -> Void, openRecipe: @escaping (Recipe) -> Void) {
            self.toggleRunningLow = toggleRunningLow
            self.addToShoppingList = addToShoppingList
            self.remove = remove
            self.add = add
            self.openRecipe = openRecipe
        }
    }

    let model: Model
    let actions: Actions
    @State private var confirmingRemoval = false
    @State private var unfolded: Set<DrinkGroup.Kind> = []
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Drinks shown per group before "全部 N 杯".
    private static let folded = 5

    public init(model: Model, actions: Actions) {
        self.model = model
        self.actions = actions
    }

    private var ingredient: Ingredient { model.ingredient }

    /// Not at home in any form: the page's job is to help buy it.
    private var isMissing: Bool { model.entry == nil && model.coveredBy == nil }

    public var body: some View {
        let groups = DrinkGroup.make(model.usedIn) { model.catalog.related($0.id, ingredient.id) }
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                hero
                titleBlock.padding(.top, 10)
                FactStrip(facts).padding(.top, 22)
                if let entry = model.entry {
                    runningLowControls(entry).padding(.top, 14)
                } else if let cover = model.coveredBy {
                    covered(by: cover).padding(.top, 14)
                }
                usedIn(groups).padding(.top, isMissing ? 30 : 22)
                if model.entry != nil {
                    removeButton.padding(.top, 30)
                } else if model.coveredBy != nil {
                    alsoStock.padding(.top, 30)
                }
                Color.clear.frame(height: isMissing ? 16 : 40)
            }
            .padding(.horizontal, 24)
        }
        .background(PaperBackground())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isMissing { addBar(groups) }
        }
    }

    // MARK: Sections

    private var hero: some View {
        ZStack(alignment: .bottom) {
            ColorWash(hex: ingredient.color, seed: InkRandom.hash(ingredient.id.rawValue))
                .frame(width: 190, height: 190)
                .offset(x: 14, y: -18)
            ProductBottleIllustration(ingredient, product: model.entry?.product)
                .frame(height: 200)
                .padding(.top, model.entry?.product?.artwork == nil ? -200 * BottleIllustration.headroom(for: ingredient.vessel) : 0)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.entry?.displayName ?? ingredient.name).font(InkFont.title(30)).foregroundStyle(theme.ink)
                Spacer()
                status
            }
            OriginalName(model.entry?.displayName ?? ingredient.name, original: model.entry?.product?.brandEn ?? ingredient.nameEn)
                .font(InkFont.english(20)).foregroundStyle(theme.inkSoft)
            if let note = ingredient.note {
                Text(amounts: note, size: 16.5)
                    .font(InkFont.body(16.5))
                    .foregroundStyle(theme.ink.opacity(0.88))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
    }

    /// Ownership only; running low has its own switch, and a covering bottle its own line, below.
    @ViewBuilder private var status: some View {
        if model.entry != nil {
            HStack(spacing: 6) {
                HandCheck(color: theme.inkSoft).frame(width: 14, height: 14)
                Text(L10n.tr("在酒柜里"))
            }
            .font(InkFont.item(16))
            .foregroundStyle(theme.inkSoft)
            .accessibilityElement(children: .combine)
        } else if model.coveredBy == nil {
            Text(L10n.tr("还没有")).font(InkFont.item(16)).foregroundStyle(theme.inkSoft)
        }
    }

    /// Strength · family · brand (or where to buy it).
    private var facts: [FactStrip.Fact] {
        let family = ingredient.parent.flatMap { model.catalog[$0]?.name } ?? ingredient.kind.shortName
        let last: FactStrip.Fact = if let brand = model.entry?.brand {
            .init(L10n.tr("你家的"), brand)
        } else if let brand = model.catalog.commonBrand(for: ingredient.id) {
            .init(L10n.tr("常见牌子"), brand)
        } else {
            .init(L10n.tr("哪里买"), ingredient.whereToBuy)
        }
        return [.init(L10n.tr("酒精度"), ingredient.strengthText), .init(L10n.tr("归类"), family), last]
    }

    /// Running low → straight onto the shopping list, so restocking is never forgotten.
    /// The list action drops under the switch at accessibility sizes.
    private func runningLowControls(_ entry: CabinetEntry) -> some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                             : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return layout {
            Button(action: actions.toggleRunningLow) {
                HStack(spacing: 10) {
                    TickCircle(isOn: entry.isRunningLow, tint: theme.accent)
                    Text(L10n.tr("快用完了"))
                        .font(InkFont.item(16))
                        .foregroundStyle(entry.isRunningLow ? theme.accent : theme.ink)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .animation(Animation.ink(.easeOut(duration: 0.35), reduceMotion: reduceMotion), value: entry.isRunningLow)
            .accessibilityAddTraits(.isToggle)
            .accessibilityValue(entry.isRunningLow ? L10n.tr("已勾选") : L10n.tr("未勾选"))
            .accessibilityHint(L10n.tr("标记后可以顺手加进购物清单"))
            if !stacked { Spacer(minLength: 0) }
            if entry.isRunningLow {
                if model.isOnList {
                    OnListMark()
                } else {
                    Button { actions.addToShoppingList(ingredient, ShoppingReason.runningLow.stored) } label: {
                        Label(L10n.tr("加到购物清单"), systemImage: "cart.badge.plus").labelStyle(InkLabelStyle())
                    }
                    .buttonStyle(.inkQuiet)
                    // The quiet button pads its text by 12; line that up with the edge.
                    .padding(stacked ? .leading : .trailing, -12)
                }
            }
        }
    }

    /// Something at home already does this one's job (London dry gin for "金酒").
    private func covered(by cover: Ingredient) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            HandCheck(color: theme.inkSoft)
                .frame(width: 14, height: 14)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
            Text(verbatim: L10n.tr("你有{0}，可以直接用。", cover.name))
                .font(InkFont.item(16))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func usedIn(_ groups: [DrinkGroup]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MenuSectionHeader(L10n.tr("能用它调的酒"), english: "Goes into", count: model.usedIn.isEmpty ? nil : model.usedIn.count)
                .padding(.bottom, 4)
            if model.usedIn.isEmpty {
                Text(L10n.tr("现有的配方里还没用到它。"))
                    .font(InkFont.body(15))
                    .foregroundStyle(theme.inkSoft)
                    .padding(.top, 10)
            }
            ForEach(groups) { group in
                let folds = !unfolded.contains(group.kind) && group.drinks.count > Self.folded + 1
                Text(group.kind.title)
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .padding(.top, 14)
                    .accessibilityAddTraits(.isHeader)
                InkLazyStack {
                    ForEach(folds ? Array(group.drinks.prefix(Self.folded)) : group.drinks) { drink in
                        Button { actions.openRecipe(drink.recipe) } label: { MenuRow(drink, showsStatus: true) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(rowLabel(drink))
                    }
                }
                if folds {
                    unfoldButton(group)
                }
            }
        }
    }

    private func unfoldButton(_ group: DrinkGroup) -> some View {
        Button {
            withAnimation(Animation.ink(.snappy, reduceMotion: reduceMotion)) { _ = unfolded.insert(group.kind) }
        } label: {
            HStack(spacing: 6) {
                Text(L10n.tr("全部 {0} 杯", group.drinks.count))
                Image(systemName: "chevron.down").font(.system(size: 13, weight: .regular))
            }
            .font(InkFont.body(15))
            .foregroundStyle(theme.inkSoft)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.tr("{0}，全部 {1} 杯，展开", group.kind.title, group.drinks.count))
    }

    private func rowLabel(_ drink: DrinkSummary) -> String {
        let base = L10n.tr("{0}，约 {1}% 酒精度，{2}", drink.recipe.name, drink.strength.percent, drink.recipe.tagline)
        return drink.missing.isEmpty ? base : base + " · " + L10n.tr("还差{0}", drink.missing.map(\.name).joined(separator: L10n.listSeparator))
    }

    private var removeButton: some View {
        Button { confirmingRemoval = true } label: {
            Label(L10n.tr("从酒柜拿走"), systemImage: "minus.circle")
                .labelStyle(InkLabelStyle())
                .foregroundStyle(theme.inkSoft)
        }
        .buttonStyle(.inkQuiet)
        .frame(maxWidth: .infinity)
        .confirmationDialog(L10n.tr("拿走{0}？", model.entry?.displayName ?? ingredient.name), isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button(L10n.tr("拿走"), role: .destructive, action: actions.remove)
            Button(L10n.tr("留着"), role: .cancel) {}
        } message: {
            let ready = model.usedIn.filter(\.canMake).count
            Text(verbatim: ready > 0 ? L10n.tr("现在能调的酒里，有 {0} 杯用到它。", ready) : L10n.tr("现在能调的酒里没有用到它。"))
        }
    }

    /// Covered already, so only a quiet way to stock this exact one too.
    @ViewBuilder private var alsoStock: some View {
        Group {
            if model.isOnList {
                OnListMark()
            } else {
                Button { actions.addToShoppingList(ingredient, nil) } label: {
                    Label(L10n.tr("也想备一份"), systemImage: "cart.badge.plus").labelStyle(InkLabelStyle())
                }
                .buttonStyle(.inkQuiet)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Not at home in any form: put it on the list (most likely), or say you have it after all.
    /// Side by side when both fit, stacked full width when they do not.
    private func addBar(_ groups: [DrinkGroup]) -> some View {
        let unlocks = groups.first { $0.kind == .unlocked }?.drinks.map(\.recipe) ?? []
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                addToList(unlocks)
                Button(L10n.tr("我已经有了"), action: actions.add)
                    .buttonStyle(.inkSecondary)
                    .fixedSize()
            }
            VStack(spacing: 10) {
                addToList(unlocks)
                Button(action: actions.add) {
                    Text(L10n.tr("我已经有了")).frame(maxWidth: .infinity)
                }
                .buttonStyle(.inkSecondary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .background {
            // The page's own paper, fading in, so no flat band shows over the grain.
            PaperBackground()
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.4)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .ignoresSafeArea()
        }
    }

    @ViewBuilder private func addToList(_ unlocks: [Recipe]) -> some View {
        if model.isOnList {
            OnListMark().frame(maxWidth: .infinity)
        } else {
            Button { actions.addToShoppingList(ingredient, ShoppingReason.unlocking(unlocks)) } label: {
                Label(L10n.tr("加入购物清单"), systemImage: "cart.badge.plus").labelStyle(InkLabelStyle())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.ink)
        }
    }
}

/// Drinks on the detail page, grouped by what it would take to make them.
private struct DrinkGroup: Identifiable {
    enum Kind { case ready, unlocked, others }
    let kind: Kind
    let drinks: [DrinkSummary]

    var id: Kind { kind }

    /// Makeable now → makeable with just this → still missing something else. On this page the bottle itself
    /// (`isThis`: it, or a broader or narrower form of it) never counts as "still missing".
    static func make(_ drinks: [DrinkSummary], isThis: (Ingredient) -> Bool) -> [DrinkGroup] {
        var ready: [DrinkSummary] = [], unlocked: [DrinkSummary] = [], others: [DrinkSummary] = []
        for drink in drinks {
            if drink.canMake {
                ready.append(drink)
                continue
            }
            let missing = drink.missing.filter { !isThis($0) }
            let shown = DrinkSummary(recipe: drink.recipe, strength: drink.strength, missing: missing, usesSubstitute: drink.usesSubstitute)
            if missing.isEmpty { unlocked.append(shown) } else { others.append(shown) }
        }
        return [DrinkGroup(kind: .ready, drinks: ready), DrinkGroup(kind: .unlocked, drinks: unlocked), DrinkGroup(kind: .others, drinks: others)]
            .filter { !$0.drinks.isEmpty }
    }
}

extension DrinkGroup.Kind {
    var title: String {
        switch self {
        case .ready: L10n.tr("现在就能调")
        case .unlocked: L10n.tr("有了它就能调")
        case .others: L10n.tr("还差别的")
        }
    }
}
