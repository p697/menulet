import Catalog
import Engine
import Ink
import SwiftUI

/// The first page: one drink, painted. Hold to pour it, swipe for another, and its name opens the recipe. Used by the
/// home page and by the facing page of an open iPhone Duo.
struct DrinkFront: View {
    let deck: [PaintDrink]
    let recipes: [Recipe]
    let stage: PaintStage
    /// The glass is on its way to its recipe page; the words have already left.
    var leaving = false
    var facing = false
    let open: (Recipe) -> Void
    var search: (() -> Void)?
    var browse: (() -> Void)?
    /// Shown until the first drink has been poured by hand.
    @AppStorage("hasPouredADrink", store: L10n.defaults) private var hasPoured = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Room kept for the name above the glass and for the words below it.
    static func head(large: Bool) -> CGFloat { large ? 184 : 122 }
    static func foot(large: Bool) -> CGFloat { large ? 250 : 178 }

    static func area(size: CGSize, large: Bool) -> CGRect {
        CGRect(x: 0, y: head(large: large), width: size.width, height: max(120, size.height - head(large: large) - foot(large: large) - 26))
    }

    /// The column of an upright name.
    static func aside(large: Bool) -> CGFloat { setsNamesUpright && !large ? 46 : 0 }
    private static var setsNamesUpright: Bool { L10n.isChinese || L10n.language == "ja" }

    private var position: Int { deck.firstIndex { $0.id == stage.drink?.id } ?? 0 }
    private var recipe: Recipe? { recipes.indices.contains(position) ? recipes[position] : nil }

    var body: some View {
        if let recipe {
            let hidden = leaving || stage.isTurning
            VStack(alignment: .leading, spacing: 0) {
                title(recipe).opacity(hidden ? 0 : 1)
                Spacer(minLength: 0)
                words(recipe).opacity(hidden ? 0 : 1)
                if !facing || !typeSize.isAccessibilitySize { Spacer().frame(height: 14) }
                actions(recipe).opacity(leaving ? 0 : 1)
            }
            .animation(.easeOut(duration: reduceMotion ? 0 : 0.24), value: hidden)
            .padding(.top, facing ? 18 : 6).padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(theme.ink)
            .background { touch(recipe) }
            .onChange(of: stage.finishes) { hasPoured = true }
        }
    }

    /// The sheet itself, for a finger or for VoiceOver.
    private func touch(_ recipe: Recipe) -> some View {
        Color.clear
            .paintTouches(stage, turn: deck.count > 1 ? { step(by: Int($0)) } : nil)
            .accessibilityElement()
            .accessibilityLabel(recipe.name)
            .accessibilityHint(L10n.tr("按住倒酒，左右滑换一杯"))
            .accessibilityAdjustableAction { step(by: $0 == .increment ? 1 : -1) }
            .accessibilityAction { stage.finish() }
            .accessibilityIdentifier(facing ? "facing.glass" : "home.glass")
    }

    private func step(by count: Int) {
        guard deck.count > 1 else { return }
        stage.turn(to: deck[(position + count + deck.count) % deck.count], direction: Double(count))
        let next = (position + 2 * count + deck.count * 2) % deck.count
        stage.warm([deck[next].id])
    }

    private func title(_ recipe: Recipe) -> some View {
        let echo = !recipe.nameEn.isEmpty && L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name)
        let upright = echo && Self.setsNamesUpright && recipe.name.count <= 9 && !typeSize.isAccessibilitySize
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: echo ? recipe.nameEn : recipe.name)
                    .font(echo || InkFont.isLatin ? .custom(InkFont.serif, size: 54, relativeTo: .largeTitle) : InkFont.display(38))
                    .tracking(echo || InkFont.isLatin ? -0.8 : 0).lineSpacing(-8)
                    .lineLimit(2).minimumScaleFactor(0.55)
                    .accessibilityAddTraits(.isHeader)
                if echo, !upright { Text(verbatim: recipe.name).font(InkFont.body(19)) }
            }
            .allowsHitTesting(false)
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                if let search {
                    Button(action: search) {
                        Image("StudioFind").resizable().frame(width: 23, height: 23).frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityLabel(L10n.tr("找酒")).accessibilityIdentifier("menu.search")
                }
                if upright {
                    VStack(spacing: 3) {
                        ForEach(Array(recipe.name.enumerated()), id: \.offset) { Text(verbatim: String($0.element)) }
                    }
                    .font(InkFont.body(18))
                    .accessibilityElement(children: .ignore).accessibilityLabel(recipe.name)
                    .allowsHitTesting(false)
                }
            }
            .padding(.trailing, search == nil ? 0 : -10)
        }
    }

    private func words(_ recipe: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .bottomLeading) {
                Text(verbatim: recipe.tagline).font(InkFont.body(15.5)).lineSpacing(3)
                    .foregroundStyle(theme.isNight ? theme.ink.opacity(0.86) : theme.ink.opacity(0.78))
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                    .opacity(stage.pouring == nil ? 1 : 0)
                PourLabel(stage: stage)
            }
            .animation(.easeOut(duration: 0.2), value: stage.pouring == nil)
            if deck.indices.contains(position) { PaintBar(stage: stage, drink: deck[position]) }
        }
        .frame(maxWidth: 460, alignment: .leading)
        .allowsHitTesting(false)
    }

    private func actions(_ recipe: Recipe) -> some View {
        HStack(spacing: 6) {
            Button { open(recipe) } label: {
                Text(L10n.tr("配方")).lineLimit(1).frame(minWidth: 74)
            }
            .buttonStyle(.ink)
            .accessibilityLabel(L10n.tr("配方") + L10n.listSeparator + recipe.name)
            .accessibilityIdentifier(facing ? "facing.recipe" : "home.recipe")
            if let browse {
                Button(action: browse) {
                    Label(L10n.tr("酒谱"), systemImage: "arrow.down").labelStyle(InkLabelStyle(iconTrailing: true)).lineLimit(1)
                }
                .layoutPriority(1)
                .buttonStyle(.inkQuiet).accessibilityIdentifier("home.shelf")
            }
            Spacer(minLength: 0)
            if !hasPoured, !typeSize.isAccessibilitySize {
                let hint = L10n.tr("按住倒酒，左右滑换一杯")
                ViewThatFits(in: .horizontal) {
                    Text(hint).font(InkFont.caption(13)).fixedSize()
                    BalancedText(hint) { $0.font(InkFont.caption(13)) }.lineLimit(2).minimumScaleFactor(0.8)
                }
                .foregroundStyle(theme.inkSoft)
                .accessibilityIdentifier("home.hint")
            }
        }
    }
}

/// What is going into the glass, counted as it falls.
struct PourLabel: View {
    let stage: PaintStage
    @Environment(\.inkTheme) private var theme

    var body: some View {
        if let index = stage.pouring, let drink = stage.drink, drink.paints.indices.contains(index) {
            let item = drink.paints[index].item, share = drink.share(of: index, poured: stage.poured)
            let whole = item.amount.millilitres == nil || item.amount.unit != .ml
            let value = whole ? item.amount.value : max(1, (item.amount.value * share).rounded())
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: Catalog.shared[item.ingredient]?.name ?? item.ingredient.rawValue).font(InkFont.item(18))
                Text(amounts: Serving.text(for: whole ? item.amount : Amount(value, item.amount.unit)), size: 17)
                    .font(InkFont.body(17)).foregroundStyle(theme.accent).monospacedDigit()
            }
            .lineLimit(1)
        }
    }
}
