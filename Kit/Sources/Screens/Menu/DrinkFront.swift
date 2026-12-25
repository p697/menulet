import Catalog
import Engine
import Ink
import SwiftUI

/// The first page: one drink, painted. Hold to pour it, swipe for another, and its name opens the recipe. Used by the
/// home page and by the facing page of an open iPhone Duo.
struct DrinkFront: View {
    /// Everything a swipe goes through. All of them have a print.
    let deck: [Recipe]
    let catalog: Catalog
    let stage: PaintStage
    /// The glass is on its way to its recipe page; the words have already left.
    var leaving = false
    var facing = false
    /// How far the sheet has been pushed up toward its recipe, 0–1.
    var pushed = 0.0
    var lift: ((PaintLift, Recipe) -> Void)?
    let open: (Recipe) -> Void
    var colours: (() -> Void)?
    /// What the bottles at home will make.
    var tonight: (() -> Void)?
    /// Shown until the first drink has been poured by hand.
    @AppStorage("hasPouredADrink", store: L10n.defaults) private var hasPoured = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Room kept for the name above the glass and for the words below it.
    static func head(large: Bool) -> CGFloat { large ? 184 : 122 }
    static func foot(large: Bool) -> CGFloat { large ? 250 : 178 }

    static func area(on page: PaintFrame, large: Bool) -> CGRect {
        let floor = page.bend.map { $0.lowerBound - 14 } ?? (page.size.height - foot(large: large) - 26)
        return CGRect(x: 0, y: head(large: large), width: page.size.width, height: max(120, floor - head(large: large)))
    }

    /// The column of an upright name.
    static func aside(large: Bool) -> CGFloat { setsNamesUpright && !large ? 46 : 0 }
    private static var setsNamesUpright: Bool { L10n.isChinese || L10n.language == "ja" }

    private var position: Int? { stage.drink.flatMap { drink in deck.firstIndex { $0.id == drink.id } } }
    /// The drink in the glass, which may have come from another page; before there is one, the first of the deck.
    private var recipe: Recipe? {
        if let position { return deck[position] }
        return stage.drink.flatMap { catalog.recipe($0.id) } ?? deck.first
    }

    var body: some View {
        if let recipe {
            let hidden = leaving || stage.isTurning, clear = max(0, 1 - pushed * 2.2)
            VStack(alignment: .leading, spacing: 0) {
                // The pour falls through the name, which steps back for it.
                // The old name leaves with its glass and the new one comes up on its own; the two never cross.
                title(recipe).id(recipe.id).transition(.identity)
                    .opacity(hidden ? 0 : (stage.pouring == nil ? 1 : 0.12) * clear)
                    .animation(.easeInOut(duration: reduceMotion ? 0 : 0.3), value: stage.pouring == nil)
                Spacer(minLength: 0)
                words(recipe).id(recipe.id).transition(.identity).opacity(hidden ? 0 : clear)
                if !facing || !typeSize.isAccessibilitySize { Spacer().frame(height: 14) }
                actions(recipe).opacity(leaving ? 0 : clear)
            }
            .animation(.easeOut(duration: reduceMotion ? 0 : 0.24), value: hidden)
            .padding(.top, facing ? 18 : 6).padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(theme.ink)
            .background { touch(recipe) }
            .onChange(of: stage.isPractised) { _, practised in if practised { hasPoured = true } }
        }
    }

    /// The sheet itself, for a finger or for VoiceOver.
    private func touch(_ recipe: Recipe) -> some View {
        Color.clear
            .paintTouches(stage, turn: deck.count > 1 ? { step(by: Int($0), speed: $1) } : nil, lift: lift.map { lift in { lift($0, recipe) } })
            .accessibilityElement()
            .accessibilityLabel(recipe.name)
            .accessibilityHint(L10n.tr("按住倒酒，左右滑换一杯"))
            .accessibilityAdjustableAction { step(by: $0 == .increment ? 1 : -1) }
            .accessibilityAction { stage.finish() }
            .accessibilityIdentifier(facing ? "facing.glass" : "home.glass")
    }

    private func step(by count: Int, speed: Double = 0) {
        guard deck.count > 1 else { return }
        let from = stage.heading.flatMap { drink in deck.firstIndex { $0.id == drink.id } } ?? (count > 0 ? -1 : 0), next = (from + count + deck.count) % deck.count
        guard let drink = PaintDrink.of(deck[next], catalog: catalog) else { return }
        stage.turn(to: drink, direction: Double(count), speed: speed)
        stage.warm([deck[(next + count + deck.count) % deck.count].id])
    }

    private func title(_ recipe: Recipe) -> some View {
        let echo = !recipe.nameEn.isEmpty && L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name)
        let upright = echo && Self.setsNamesUpright && recipe.name.count <= 9 && !typeSize.isAccessibilitySize
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                PaintTitle(echo ? recipe.nameEn : recipe.name, serif: echo || InkFont.isLatin)
                if echo, !upright { Text(verbatim: recipe.name).font(InkFont.body(19)) }
            }
            .allowsHitTesting(false)
            Spacer(minLength: 0)
            if upright {
                VStack(spacing: 3) {
                    ForEach(Array(recipe.name.enumerated()), id: \.offset) { Text(verbatim: String($0.element)) }
                }
                .font(InkFont.body(18)).padding(.top, 14)
                .accessibilityElement(children: .ignore).accessibilityLabel(recipe.name)
                .allowsHitTesting(false)
            }
        }
    }

    private func words(_ recipe: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack(alignment: .bottomLeading) {
                // Until a drink has been poured by hand, how to do it stands where its line will.
                Text(verbatim: teaches ? L10n.tr("按住倒酒，左右滑换一杯") : recipe.tagline).font(InkFont.body(15.5)).lineSpacing(3)
                    .foregroundStyle(theme.isNight ? theme.ink.opacity(0.86) : theme.ink.opacity(0.78))
                    .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                    .accessibilityIdentifier(teaches ? "home.hint" : "home.line")
                    .opacity(stage.pouring == nil ? 1 : 0)
                PourLabel(stage: stage)
            }
            .animation(.easeOut(duration: 0.2), value: stage.pouring == nil)
            if let drink = PaintDrink.of(recipe, catalog: catalog) { PaintBar(stage: stage, drink: drink) }
        }
        .frame(maxWidth: 460, alignment: .leading)
        .allowsHitTesting(false)
    }

    private var teaches: Bool { !hasPoured && !typeSize.isAccessibilitySize }

    private func actions(_ recipe: Recipe) -> some View {
        // Long words, or large ones, put what can be made tonight on a line of its own.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                ways(recipe)
                Spacer(minLength: 0)
                tonightButton
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) { ways(recipe) }
                tonightButton.padding(.leading, -12)
            }
        }
    }

    @ViewBuilder private var tonightButton: some View {
        if let tonight {
            Button(action: tonight) { Text(L10n.tr("今晚能调")).lineLimit(1) }
                .buttonStyle(.inkQuiet).accessibilityIdentifier("home.tonight")
        }
    }

    @ViewBuilder private func ways(_ recipe: Recipe) -> some View {
            Button { open(recipe) } label: {
                Text(L10n.tr("配方")).lineLimit(1).frame(minWidth: 74)
            }
            .buttonStyle(.ink)
            .accessibilityLabel(L10n.tr("配方") + L10n.listSeparator + recipe.name)
            .accessibilityIdentifier(facing ? "facing.recipe" : "home.recipe")
            if let colours {
                Button(action: colours) {
                    HStack(spacing: 8) {
                        // The way to the card is a drop of this drink.
                        Circle().fill((stage.drink?.signature ?? RGB(hex: "#E2C79A")).color).frame(width: 13, height: 13)
                            .overlay { Circle().stroke(theme.inkSoft.opacity(0.5), lineWidth: 0.6) }
                        Text(L10n.tr("色谱")).lineLimit(1)
                    }
                }
                .buttonStyle(.inkQuiet).accessibilityIdentifier("home.colours")
            }
    }
}

/// A drink's name, set large: on one line while it fits, else on two that sit close together, as on a poster.
private struct PaintTitle: View {
    let name: String
    let serif: Bool

    init(_ name: String, serif: Bool) {
        self.name = name
        self.serif = serif
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(name, 54)
            line(name, 46)
            if let (first, second) = halves {
                VStack(alignment: .leading, spacing: serif ? -14 : 0) { line(first, 50); line(second, 50) }
                VStack(alignment: .leading, spacing: serif ? -10 : 0) { line(first, 38); line(second, 38) }
            }
            line(name, 38).lineLimit(2).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isHeader)
    }

    /// Broken at the space nearest the middle.
    private var halves: (String, String)? {
        let words = name.split(separator: " ")
        guard words.count > 1 else { return nil }
        let breaks = (1..<words.count).map { (words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")) }
        return breaks.min { max($0.0.count, $0.1.count) < max($1.0.count, $1.1.count) }
    }

    private func line(_ text: String, _ size: CGFloat) -> some View {
        Text(verbatim: text)
            .font(serif ? .custom(InkFont.serif, size: size, relativeTo: .largeTitle) : InkFont.display(size * 0.7))
            .tracking(serif ? -0.8 : 0).lineLimit(1).fixedSize()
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
                    .font(InkFont.body(17)).foregroundStyle(theme.inkSoft).monospacedDigit()
            }
            .lineLimit(1)
        }
    }
}
