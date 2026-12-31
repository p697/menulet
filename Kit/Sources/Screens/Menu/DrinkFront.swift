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
    var today: TodayPage?
    /// The glass is on its way to its recipe page; the words have already left.
    var leaving = false
    var facing = false
    /// How far the sheet has been pushed up toward its recipe, 0–1.
    var pushed = 0.0
    var lift: ((PaintLift, Recipe) -> Void)?
    let open: (Recipe) -> Void
    var counter: (() -> Void)?
    /// Shown until the first drink has been poured by hand.
    @AppStorage("hasPouredADrink", store: L10n.defaults) private var hasPoured = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The colour on its way from the glass to its day.
    @State private var bead: Bead?
    @State private var landed = false
    @State private var size = CGSize.zero
    /// Said once, under the first drink that gave a day its colour.
    @AppStorage("hasColouredADay", store: L10n.defaults) private var hasColoured = false
    @State private var isTelling = false

    private struct Bead: Equatable { let color: String; var arrives = false }

    /// Room kept for the day and the name above the glass, and for the words and the month below it.
    static func head(large: Bool, day: Bool = false) -> CGFloat { (large ? 156 : 98) + (day ? dayLine : 0) }
    static func foot(large: Bool, day: Bool = false) -> CGFloat { (large ? 146 : 79) + (day ? tale(large: large) + MonthStrip.height : 0) }
    private static let dayLine: CGFloat = 22
    private static func tale(large: Bool) -> CGFloat { large ? 64 : 48 }

    static func area(on page: PaintFrame, large: Bool, day: Bool = false) -> CGRect {
        let floor = page.bend.map { $0.lowerBound - 14 } ?? (page.size.height - foot(large: large, day: day) - 6), head = head(large: large, day: day)
        return CGRect(x: 0, y: head, width: page.size.width, height: max(120, floor - head))
    }

    /// The column of an upright name.
    static func aside(large: Bool) -> CGFloat { setsNamesUpright && !large ? 14 : 0 }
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
                if let today {
                    dayLine(today, recipe).opacity(leaving ? 0 : (stage.isBusy ? 0.12 : 1) * clear)
                        .animation(.easeInOut(duration: reduceMotion ? 0 : 0.3), value: stage.isBusy)
                }
                // The pour falls through the name, which steps back for it.
                // The old name leaves with its glass and the new one comes up on its own; the two never cross.
                title(recipe).id(recipe.id).transition(.identity)
                    .opacity(hidden ? 0 : (stage.isBusy ? 0.12 : 1) * clear)
                    .animation(.easeInOut(duration: reduceMotion ? 0 : 0.3), value: stage.isBusy)
                Spacer(minLength: 0)
                if let today { tale(today, recipe).id(recipe.id).transition(.identity).opacity(hidden ? 0 : clear) }
                words(recipe).id(recipe.id).transition(.identity).opacity(hidden ? 0 : clear)
                Spacer().frame(height: 4)
                actions(recipe).opacity(leaving ? 0 : clear)
                if let today {
                    MonthStrip(page: today, viewing: viewing, landed: landed, choose: look, back: { goBack(today) }).opacity(leaving ? 0 : clear)
                }
            }
            .animation(.easeOut(duration: reduceMotion ? 0 : 0.24), value: hidden)
            .padding(.top, facing ? 18 : 6).padding(.bottom, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(theme.ink)
            .background { touch(recipe) }
            .overlay { flight }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onChange(of: stage.isPractised) { _, practised in if practised { hasPoured = true } }
            .onChange(of: stage.fills) { _, _ in filled(recipe) }
        }
    }

    /// The sheet itself, for a finger or for VoiceOver.
    @ViewBuilder private func touch(_ recipe: Recipe) -> some View {
        let control = Color.clear
            .paintTouches(stage, turn: deck.count > 1 ? { step(by: Int($0), speed: $1) } : nil, lift: lift.map { lift in { lift($0, recipe) } })
            .accessibilityElement()
            .accessibilityLabel(recipe.name)
            .accessibilityAction { stage.finish() }
            .accessibilityIdentifier(facing ? "facing.glass" : "home.glass")
        if deck.count > 1 {
            control.accessibilityHint(L10n.tr("双击倒满，上下轻扫换一杯"))
                .accessibilityAdjustableAction { step(by: $0 == .increment ? 1 : -1) }
        } else {
            control.accessibilityHint(L10n.tr("双击倒满"))
        }
    }

    private func step(by count: Int, speed: Double = 0) {
        guard deck.count > 1 else { return }
        DrinkDeck.shared.viewing = nil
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

    // MARK: The day

    private var viewing: Day? { DrinkDeck.shared.viewing }

    /// Which day this glass belongs to, and the way back to today's.
    private func dayLine(_ today: TodayPage, _ recipe: Recipe) -> some View {
        HStack(spacing: 12) {
            if let viewing, let mark = today.marks[viewing] {
                Text(verbatim: today.date(viewing) + L10n.clauseSeparator + (mark.isDrunk && !mark.isServed ? L10n.tr("喝过") : L10n.tr("倒过")))
            } else if recipe.id == today.pick?.id {
                Text(L10n.tr("{0}，今天这杯", today.date(today.day)))
            }
            if viewing != nil || recipe.id != today.pick?.id {
                Button { goBack(today) } label: {
                    Text(L10n.tr("回到今天")).foregroundStyle(theme.accent).contentShape(.rect.inset(by: -12))
                }
                .buttonStyle(.plain).accessibilityIdentifier("home.today")
            }
        }
        .font(InkFont.body(15)).foregroundStyle(theme.inkSoft).lineLimit(1).minimumScaleFactor(0.6)
        .frame(height: Self.dayLine, alignment: .leading)
    }

    /// Why it is today's while the glass is empty, and something about the drink once it is full.
    private func tale(_ today: TodayPage, _ recipe: Recipe) -> some View {
        let full = stage.poured >= 0.999, empty = stage.poured <= 0.001
        let text = isTelling ? L10n.tr("今天的颜色，留在{0}里了", L10n.date(today.day.date, template: "LLLL"))
            : full ? TodayPage.brief(recipe) : recipe.id == today.pick?.id && viewing == nil ? today.reason ?? recipe.tagline : recipe.tagline
        return BalancedText(text, alignment: .center) { $0.font(InkFont.body(15.5)) }
            .lineSpacing(3).lineLimit(2).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity).frame(height: Self.tale(large: typeSize.isAccessibilitySize) - 8).padding(.bottom, 8)
            .opacity(stage.isBusy || !(full || empty) ? 0 : 1)
            .animation(.easeOut(duration: reduceMotion ? 0 : 0.35), value: stage.isBusy)
            .animation(.easeOut(duration: reduceMotion ? 0 : 0.35), value: text)
            .allowsHitTesting(false)
            .accessibilityIdentifier("home.tale")
    }

    private func look(_ mark: DayMark) {
        guard let recipe = mark.recipe, let drink = PaintDrink.of(recipe, catalog: catalog) else {
            // A drink of the reader's own has no print to stand here; its page has it.
            if let recipe = mark.recipe { open(recipe) }
            return
        }
        isTelling = false
        DrinkDeck.shared.viewing = mark.day
        stage.show(drink, entrance: .painted)
    }

    private func goBack(_ today: TodayPage) {
        DrinkDeck.shared.viewing = nil
        guard let drink = today.pick.flatMap({ PaintDrink.of($0, catalog: catalog) }) else { return }
        DrinkDeck.shared.follow([])
        stage.show(drink, entrance: today.isOpen ? .waiting : .painted)
    }

    /// The day takes the drink's colour.
    private func filled(_ recipe: Recipe) {
        guard let today, let drink = stage.drink, drink.id == recipe.id else { return }
        let isFirst = today.isOpen
        DrinkDeck.shared.viewing = nil
        today.actions.pour(recipe)
        guard isFirst else { return }
        if !hasColoured {
            hasColoured = true
            isTelling = true
            Task { try? await Task.sleep(for: .seconds(4)); isTelling = false }
        }
        guard !reduceMotion, let color = recipe.look.colors.first else { return }
        bead = Bead(color: color)
        withAnimation(.timingCurve(0.5, 0.05, 0.55, 1, duration: 0.95)) { bead?.arrives = true } completion: {
            bead = nil
            landed = true
            Task { try? await Task.sleep(for: .milliseconds(260)); landed = false }
        }
    }

    /// The drop, from the middle of the glass to its place in the row.
    @ViewBuilder private var flight: some View {
        if let bead, let today {
            let label: CGFloat = 60, room = max(1, size.width - label), count = CGFloat(today.day.wholeMonth.count)
            let x = label + room * (CGFloat(today.day.day) - 0.5) / count
            Circle().fill(RGB(hex: bead.color).color)
                .frame(width: 24, height: 24)
                .scaleEffect(bead.arrives ? 0.32 : 1)
                .position(x: bead.arrives ? x : size.width / 2, y: bead.arrives ? size.height - 7 - MonthStrip.height / 2 : size.height * 0.5)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func words(_ recipe: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if typeSize.isAccessibilitySize { middle(recipe) }
            if let drink = PaintDrink.of(recipe, catalog: catalog) { PaintBar(stage: stage, drink: drink).allowsHitTesting(false) }
        }
    }

    /// What to do with the glass, or what is going into it. Both take the same place, so nothing on the page moves and no
    /// word lies on the glass.
    @ViewBuilder private func middle(_ recipe: Recipe) -> some View {
        let mark = today.flatMap { $0.marks[$0.day] }
        if let today, stage.poured >= 0.999, !stage.isBusy, viewing == nil, mark?.recipe?.id == recipe.id || today.drunk.contains(recipe.id) {
            let had = today.drunk.contains(recipe.id)
            Button { if had { today.actions.open(recipe) } else { today.actions.drink(recipe) } } label: {
                Text(had ? L10n.tr("喝过了") : L10n.tr("真喝了一杯？")).font(InkFont.item(17)).foregroundStyle(theme.accent)
                    .frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).sensoryFeedback(.success, trigger: had) { _, now in now }
            .accessibilityIdentifier(had ? "home.had" : "home.sip")
        } else {
            ZStack {
                PourHint(stage: stage, hasPoured: hasPoured, isTodays: today != nil && recipe.id == today?.pick?.id && today?.isOpen == true)
                PourLabel(stage: stage)
            }
            .allowsHitTesting(false)
        }
    }

    private func actions(_ recipe: Recipe) -> some View {
        HStack(spacing: 8) {
            if let counter {
                Button(action: counter) {
                    Text(L10n.tr("空杯")).frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
                .accessibilityIdentifier("home.counter")
            }
            Spacer(minLength: 0)
            if !typeSize.isAccessibilitySize {
                middle(recipe)
                Spacer(minLength: 0)
            }
            Button { open(recipe) } label: {
                HStack(spacing: 4) {
                    Text(L10n.tr("配方"))
                    if !facing { Image(systemName: "arrow.up").font(.system(size: 14, weight: .regular)) }
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(.rect)
            }
            .accessibilityLabel(L10n.tr("配方") + L10n.listSeparator + recipe.name)
            .accessibilityIdentifier(facing ? "facing.recipe" : "home.recipe")
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .font(InkFont.item(17)).buttonStyle(.plain)
    }
}

/// Observe the changing fill here so the title, actions and gestures stay in place during a pour.
private struct PourHint: View {
    let stage: PaintStage
    let hasPoured: Bool
    var isTodays = false
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let more = stage.poured > 0.001 && stage.poured < 0.999
        return Text(more ? L10n.tr("按住，接着倒") : isTodays ? L10n.tr("按住，倒今天这杯") : L10n.tr("按住，倒酒"))
            .font(InkFont.body(16)).foregroundStyle(theme.lamplit)
            .opacity(stage.isBusy ? 0 : 1)
            .accessibilityIdentifier(hasPoured ? "home.line" : "home.hint")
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

/// What is going into the glass, counted as it falls: the ice first, then each bottle, and the fruit last.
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
                    .font(InkFont.body(17)).foregroundStyle(theme.lamplit).monospacedDigit()
            }
            .lineLimit(1)
        } else if let drink = stage.drink, stage.isIcing || stage.isGarnishing {
            Text(verbatim: stage.isIcing ? drink.iceKind.name : drink.garnish.map(\.name).joined(separator: L10n.listSeparator))
                .font(InkFont.item(18)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
