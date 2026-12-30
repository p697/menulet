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
        public var catalog: Catalog

        public init(entry: CabinetEntry?, coveredBy: Ingredient? = nil, ingredient: Ingredient, usedIn: [DrinkSummary], catalog: Catalog) {
            self.entry = entry
            self.coveredBy = coveredBy
            self.ingredient = ingredient
            self.usedIn = usedIn
            self.catalog = catalog
        }
    }

    public struct Actions {
        /// Take it off the shelf. Already confirmed by the user.
        public var remove: () -> Void
        /// Put it on the shelf.
        public var add: () -> Void
        public var openRecipe: (Recipe) -> Void

        public init(remove: @escaping () -> Void, add: @escaping () -> Void, openRecipe: @escaping (Recipe) -> Void) {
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

    /// Not at home in any form: the foot of the page offers to put it on the shelf.
    private var isMissing: Bool { model.entry == nil && model.coveredBy == nil }

    public var body: some View {
        let groups = DrinkGroup.make(model.usedIn) { model.catalog.related($0.id, ingredient.id) }
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                hero
                titleBlock.padding(.top, 10)
                FactStrip(facts).padding(.top, 22)
                if model.entry == nil, let cover = model.coveredBy {
                    covered(by: cover).padding(.top, 14)
                }
                usedIn(groups).padding(.top, isMissing ? 30 : 22)
                if model.entry != nil { removeButton.padding(.top, 30) }
                Color.clear.frame(height: isMissing ? 16 : 40)
            }
            .padding(.horizontal, 24)
        }
        .background(PaperBackground())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isMissing { addBar }
        }
    }

    // MARK: Sections

    private var hero: some View {
        ZStack(alignment: .bottom) {
            PortraitLight(hex: ingredient.color)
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

    /// Ownership only; a covering bottle has its own line below.
    @ViewBuilder private var status: some View {
        if model.entry != nil {
            HStack(spacing: 6) {
                HandCheck(color: theme.inkSoft).frame(width: 14, height: 14)
                Text(L10n.tr("在酒架上"))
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
        return [.init(L10n.tr("酒精度"), ingredient.strengthText(in: model.catalog)), .init(L10n.tr("归类"), family), last]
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
        let base = drink.menuDescription()
        return drink.missing.isEmpty ? base : base + " · " + L10n.tr("还差{0}", drink.missing.map(\.name).joined(separator: L10n.listSeparator))
    }

    private var removeButton: some View {
        Button { confirmingRemoval = true } label: {
            Label(L10n.tr("从酒架拿走"), systemImage: "minus.circle")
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

    /// Not at home in any form: one tap puts it on the shelf.
    private var addBar: some View {
        Button(action: actions.add) {
            Text(model.ingredient.kind.isBottle ? L10n.tr("放进酒架") : L10n.tr("其实有")).frame(maxWidth: .infinity)
        }
        .buttonStyle(.ink)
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
        .accessibilityIdentifier("ingredient.shelve")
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
