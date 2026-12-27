import Catalog
import Engine
import Ink
import SwiftUI

/// "下一瓶买什么" — every realistic purchase, ranked by how many new drinks it unlocks.
///
/// Each row: name and "+N" (N more drinks) with its cart, then bottle → the drinks it unlocks. Rows already on the
/// shopping list sink to the bottom with "✓ 已在清单". With nothing to suggest, a ghost shelf and one "add" action.
public struct NextBottleScreen: View {
    public struct Model: Sendable {
        /// From `NextBottleAdvisor`, best first.
        public var suggestions: [BottleSuggestion]
        public var catalog: Catalog
        /// Ingredients already on the shopping list (their cart turns into "✓ 已在清单").
        public var onList: Set<IngredientID>

        public init(suggestions: [BottleSuggestion], catalog: Catalog, onList: Set<IngredientID>) {
            self.suggestions = suggestions
            self.catalog = catalog
            self.onList = onList
        }
    }

    public struct Actions {
        /// Put it on the list; `reason` is the note shown under it, e.g. "为了尼格罗尼".
        public var addToShoppingList: (Ingredient, _ reason: String?) -> Void
        /// Open the bottle's detail (`IngredientDetailScreen`), which lists every drink it goes into.
        public var openIngredient: (Ingredient) -> Void
        public var openRecipe: (Recipe) -> Void
        /// Add things to the cabinet; offered when there is nothing to suggest yet.
        public var add: () -> Void

        public init(addToShoppingList: @escaping (Ingredient, _ reason: String?) -> Void, openIngredient: @escaping (Ingredient) -> Void,
                    openRecipe: @escaping (Recipe) -> Void, add: @escaping () -> Void) {
            self.addToShoppingList = addToShoppingList
            self.openIngredient = openIngredient
            self.openRecipe = openRecipe
            self.add = add
        }
    }

    let model: Model
    let actions: Actions
    @Environment(\.inkTheme) private var theme

    public init(model: Model, actions: Actions) {
        self.model = model
        self.actions = actions
    }

    /// Best first, except that what is already on the list goes last: the top of the page is what is left to buy.
    private var rows: [(suggestion: BottleSuggestion, ingredient: Ingredient)] {
        let all = model.suggestions.compactMap { suggestion in model.catalog[suggestion.ingredient].map { (suggestion: suggestion, ingredient: $0) } }
        return all.filter { !model.onList.contains($0.ingredient.id) } + all.filter { model.onList.contains($0.ingredient.id) }
    }

    public var body: some View {
        let rows = self.rows
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(L10n.tr("下一瓶买什么"), english: "Next bottle", subtitle: L10n.tr("按你酒柜里现有的算：买哪一样，能多调几杯。"))

                if rows.isEmpty {
                    EmptyShelf(title: L10n.tr("暂时没有哪一瓶能立刻多调一杯"), message: L10n.tr("把果汁、糖浆和汽水也都摆上来，建议会准很多。"),
                               actionTitle: L10n.tr("去添几样常用的"), action: actions.add)
                        .padding(.top, 40)
                } else {
                    HandRule(seed: 81, color: theme.ink.opacity(0.7)).padding(.top, 20)
                    ForEach(Array(rows.enumerated()), id: \.element.suggestion.id) { index, row in
                        if index > 0 { HandRule(seed: 82 &+ UInt64(index), color: theme.inkFaint) }
                        SuggestionRow(suggestion: row.suggestion, ingredient: row.ingredient,
                                      isOnList: model.onList.contains(row.ingredient.id),
                                      add: { actions.addToShoppingList(row.ingredient, ShoppingReason.unlocking(row.suggestion.unlocks)) },
                                      openIngredient: { actions.openIngredient(row.ingredient) },
                                      openRecipe: actions.openRecipe)
                    }
                }
                Color.clear.frame(height: 40)
            }
            .padding(.horizontal, 24)
        }
        .background(PaperBackground())
    }
}

struct SuggestionRow: View {
    let suggestion: BottleSuggestion
    let ingredient: Ingredient
    let isOnList: Bool
    let add: () -> Void
    let openIngredient: () -> Void
    let openRecipe: (Recipe) -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: isOnList ? 14 : 6) {
                Button(action: openIngredient) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(ingredient.name)
                            .font(InkFont.item())
                            .foregroundStyle(theme.ink)
                            .layoutPriority(2)
                        // At accessibility sizes the English name would only show as "…".
                        if !typeSize.isAccessibilitySize {
                            OriginalName(ingredient.name, original: ingredient.nameEn)
                                .font(InkFont.english(15))
                                .foregroundStyle(theme.inkSoft)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                                .layoutPriority(1)
                        }
                        LeaderDots()
                            .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                            .frame(minWidth: 12)
                        Text("+\(suggestion.unlocks.count)")
                            .font(InkFont.hand(22))
                            .foregroundStyle(theme.accent)
                            .monospacedDigit()
                            .layoutPriority(2)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("有了{0}，能多调 {1} 杯", ingredient.name, suggestion.unlocks.count))
                .accessibilityHint(L10n.tr("查看材料"))
                ShoppingListButton(name: ingredient.name, isOnList: isOnList, add: add)
                    // The ring's edge sits 4 points inside its frame; line it up with the rule's end.
                    .padding(.trailing, isOnList ? 0 : -4)
            }

            UnlockStrip(ingredient: ingredient, drinks: suggestion.unlocks, openIngredient: openIngredient, openRecipe: openRecipe)
                .padding(.top, 4)

            if !suggestion.nearer.isEmpty {
                Text(L10n.tr("买了它，{0}也只差一样了", suggestion.nearer.prefix(3).map(\.name).joined(separator: L10n.listSeparator)))
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 16)
    }
}

/// Bottle → the drinks it makes possible, everything standing on one floor. Past three drinks the last slot reads
/// "还有 N 杯 →" and opens the bottle, whose page lists them all. At accessibility sizes the drinks become a
/// column of names beside the bottle.
///
/// The bottle repeats the row's title for the eye only; VoiceOver reaches the bottle through the title.
struct UnlockStrip: View {
    let ingredient: Ingredient
    let drinks: [Recipe]
    let openIngredient: () -> Void
    let openRecipe: (Recipe) -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    private nonisolated static let bottleHeight: CGFloat = 74
    private nonisolated static let glass: CGFloat = 53
    /// Glasses that fit beside the bottle.
    private static let maxShown = 3

    var body: some View {
        let shown = Array(drinks.prefix(drinks.count > Self.maxShown ? Self.maxShown - 1 : Self.maxShown))
        let hidden = drinks.count - shown.count
        if typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: 0) {
                bottle(height: 54)
                HandArrow()
                    .frame(width: 22, height: 14)
                    .padding(.horizontal, 8)
                    // Level with the middle of the first name's 44-point row.
                    .padding(.top, 15)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { recipe in
                        Button { openRecipe(recipe) } label: {
                            Text(recipe.name)
                                .font(InkFont.body(15))
                                .foregroundStyle(theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(minHeight: 44, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(L10n.tr("查看配方"))
                    }
                    if hidden > 0 { more(hidden) }
                }
            }
        } else {
            HStack(alignment: .ground, spacing: 0) {
                bottle(height: Self.bottleHeight)
                    // The drawing's floor sits 2% above its frame's bottom.
                    .alignmentGuide(.ground) { d in d[.bottom] - Self.bottleHeight * 0.02 }
                HandArrow()
                    .frame(width: 26, height: 14)
                    .padding(.horizontal, 9)
                    .alignmentGuide(.ground) { d in d[.bottom] + Self.glass * 0.3 }
                ForEach(shown) { recipe in
                    UnlockedDrink(recipe: recipe, size: Self.glass, open: openRecipe)
                }
                if hidden > 0 {
                    more(hidden)
                        .padding(.leading, 4)
                        .alignmentGuide(.ground) { d in d[.bottom] - 4 }
                }
            }
        }
    }

    private func bottle(height: CGFloat) -> some View {
        Button(action: openIngredient) {
            BottleIllustration(ingredient)
                .frame(height: height)
                .padding(.top, -height * BottleIllustration.headroom(for: ingredient.vessel))
                // Trim the drawing's side margins so the bottle starts on the title's left edge.
                .padding(.horizontal, -height * 0.6 * BottleIllustration.sideroom(for: ingredient.vessel))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHidden(true)
    }

    /// "还有 N 杯 →": a different thing from the title's "+N", so it is said in words.
    private func more(_ count: Int) -> some View {
        Button(action: openIngredient) {
            HStack(spacing: 4) {
                Text(L10n.tr("还有 {0} 杯", count))
                Image(systemName: "arrow.forward").font(.system(size: 13, weight: .regular))
            }
            .font(InkFont.caption(13))
            .foregroundStyle(theme.inkSoft)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.tr("还有 {0} 杯：", count) + drinks.suffix(count).map(\.name).joined(separator: L10n.listSeparator))
        .accessibilityHint(L10n.tr("查看材料"))
    }
}

/// A drink a bottle unlocks: small drawing, name underneath. Tapping opens the recipe.
struct UnlockedDrink: View {
    let recipe: Recipe
    let size: CGFloat
    let open: (Recipe) -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Button { open(recipe) } label: {
            VStack(spacing: 5) {
                FolioDrink(recipe: recipe, wash: false)
                    .frame(width: size, height: size)
                    .alignmentGuide(.ground) { d in d.height * DrinkIllustration.ground }
                Text(recipe.name)
                    .font(InkFont.caption(12.5))
                    .foregroundStyle(theme.ink.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 72)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(recipe.name)
        .accessibilityHint(L10n.tr("查看配方"))
    }
}
