import Catalog
import CoreText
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
    let page: PaintFrame
    let scroll: PaintScroll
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
    /// Said once, under the first drink that gave a day its colour.
    @AppStorage("hasColouredADay", store: L10n.defaults) private var hasColoured = false
    @State private var isTelling = false

    /// Kept above the glass for the day and the name, and below it for the words and the month. At accessibility sizes the
    /// page lays itself out instead, and says where it left the glass room (`PaintScroll.room`).
    static func area(on page: PaintFrame, type: DynamicTypeSize, today: TodayPage?, recipe: Recipe?) -> CGRect {
        let large = type.isAccessibilitySize, grown = max(1, scale(type))
        let head = (large ? 156 : 98 * (1 + (grown - 1) * 0.5)) + (today == nil ? 0 : dayLine * grown)
        let foot = (large ? 146 : 79) + (today.map { tale(type, says(recipe, $0), width: page.size.width - 2 * margin) + MonthStrip.height } ?? 0)
        let floor = page.bend.map { $0.lowerBound - 14 } ?? (page.size.height - foot - 6)
        return CGRect(x: 0, y: head, width: page.size.width, height: max(120, floor - head))
    }

    private static let dayLine: CGFloat = 22
    /// Running text beside what it is at the size the page was drawn for.
    private static func scale(_ type: DynamicTypeSize) -> CGFloat {
        switch type {
        case .xSmall: 14.0 / 17
        case .small: 15.0 / 17
        case .medium: 16.0 / 17
        case .large: 1
        case .xLarge: 19.0 / 17
        case .xxLarge: 21.0 / 17
        default: 23.0 / 17
        }
    }
    private static let taleSize: CGFloat = 15.5
    /// What may stand under this drink in any case: a longer story is told as far as this leaves room.
    static func says(_ recipe: Recipe?, _ today: TodayPage) -> [String] {
        guard let recipe else { return [] }
        return [recipe.tagline] + (recipe.id == today.pick?.id ? [today.reason].compactMap { $0 } : [])
    }

    /// Two lines of the face this language is read in, and more only for a drink that needs them.
    static func tale(_ type: DynamicTypeSize, _ words: [String], width: CGFloat) -> CGFloat {
        let size = taleSize * scale(type), font = CTFontCreateWithName(InkFont.bodyFace as CFString, size, nil)
        let line = CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font)
        // A little narrower than the page: the two do not break every line alike.
        let most = words.map { InkFont.extent(of: $0, face: InkFont.bodyFace, size: size, width: width - 6).height }.max() ?? 0
        let lines = max(2, (most / line - 0.15).rounded(.up))
        return (line * lines + 3 * (lines - 1)).rounded(.up) + 8
    }

    /// Kept clear on either side of the page, at most: the facing page of an open book has the wider margin.
    private static let margin: CGFloat = 24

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
            Group {
                if large {
                    InkScroll { column(recipe).frame(minHeight: page.size.height, alignment: .top).coordinateSpace(.named(Self.sheet)) }
                        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { scroll.y = $1 }
                } else {
                    column(recipe).onAppear { scroll.room = nil; scroll.y = 0 }
                }
            }
            .overlayPreferenceValue(TodayDrop.self) { flight(to: $0) }
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.5), trigger: landed) { _, now in now }
            .onChange(of: stage.isPractised) { _, practised in if practised { hasPoured = true } }
            .onChange(of: stage.fills) { _, _ in filled(recipe) }
        }
    }

    private static let sheet = "front"
    /// The page is laid out around its words, and scrolls where they need more than the screen.
    private var large: Bool { typeSize.isAccessibilitySize }

    private func column(_ recipe: Recipe) -> some View {
        let hidden = leaving || stage.isTurning, clear = max(0, 1 - pushed * 2.2)
        return VStack(alignment: .leading, spacing: 0) {
            if let today {
                dayLine(today, recipe).modifier(Fade(shown: stage.isBusy ? 0.12 : 1, over: 0.3)).opacity(leaving ? 0 : clear)
            }
            // The pour falls through the name, which steps back for it.
            // The old name leaves with its glass and the new one comes up on its own; the two never cross.
            title(recipe).id(recipe.id).transition(.identity)
                .modifier(Fade(shown: hidden ? 0 : stage.isBusy ? 0.12 : 1)).opacity(clear)
            if large {
                room
                words(recipe).id(recipe.id).transition(.identity).modifier(Fade(shown: hidden ? 0 : 1)).opacity(clear)
                Spacer().frame(height: 4)
                actions(recipe).opacity(leaving ? 0 : clear)
                if let today { tale(today, recipe).padding(.top, 10).id(recipe.id).transition(.identity).modifier(Fade(shown: hidden ? 0 : 1)).opacity(clear) }
            } else {
                Spacer(minLength: 0)
                if let today { tale(today, recipe).id(recipe.id).transition(.identity).modifier(Fade(shown: hidden ? 0 : 1)).opacity(clear) }
                words(recipe).id(recipe.id).transition(.identity).modifier(Fade(shown: hidden ? 0 : 1)).opacity(clear)
                Spacer().frame(height: 4)
                actions(recipe).opacity(leaving ? 0 : clear)
            }
            if let today {
                MonthStrip(page: today, viewing: viewing, awaits: bead != nil, landed: landed, choose: look, back: { goBack(today) }).opacity(leaving ? 0 : clear)
            }
        }
        .padding(.top, facing ? 18 : 6).padding(.bottom, 7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(theme.ink)
        .background { touch(recipe) }
    }

    @State private var roomTop: CGFloat = 0
    /// The place of the glass on a page that lays itself out. Half folded it ends above the fold and the words begin below.
    private var room: some View {
        let least = min(320, max(200, page.size.height * 0.38))
        return Color.clear
            .frame(height: page.bend.map { max(120, $0.lowerBound - 14 - roomTop) })
            .frame(minHeight: page.bend == nil ? least : nil, maxHeight: page.bend == nil ? .infinity : nil)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.sheet)) } action: { room in
                roomTop = room.minY
                scroll.room = CGRect(x: 0, y: room.minY + 6, width: page.size.width, height: max(1, room.height - 18))
            }
            .padding(.bottom, page.bend.map { $0.upperBound - $0.lowerBound + 28 } ?? 0)
            .allowsHitTesting(false)
    }

    /// The sheet itself, for a finger or for VoiceOver.
    @ViewBuilder private func touch(_ recipe: Recipe) -> some View {
        let control = Color.clear
            .paintTouches(stage, turn: deck.count > 1 ? { step(by: Int($0)) } : nil, lift: large ? nil : lift.map { lift in { lift($0, recipe) } })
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

    private func step(by count: Int) {
        guard deck.count > 1 else { return }
        DrinkDeck.shared.viewing = nil
        let from = stage.heading.flatMap { drink in deck.firstIndex { $0.id == drink.id } } ?? (count > 0 ? -1 : 0), next = (from + count + deck.count) % deck.count
        guard let drink = PaintDrink.of(deck[next], catalog: catalog) else { return }
        // Swiped away and back, today's glass is as it was left: nobody has poured it yet.
        let waits = today?.isOpen == true && drink.id == today?.pick?.id
        stage.turn(to: drink, direction: Double(count), entrance: waits ? .waiting : .wet)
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
            if upright { UprightName(recipe.name).padding(.top, 14).allowsHitTesting(false) }
        }
    }

    // MARK: The day

    private var viewing: Day? { DrinkDeck.shared.viewing }

    /// Which day this glass belongs to, and the way back to today's. That it is today's the tab below already says.
    private func dayLine(_ today: TodayPage, _ recipe: Recipe) -> some View {
        WordFlow(spacing: 12) {
            if let viewing, let mark = today.marks[viewing] {
                Text(verbatim: today.date(viewing) + L10n.clauseSeparator + (mark.isDrunk && !mark.isServed ? L10n.tr("喝过") : L10n.tr("倒过")))
            } else if recipe.id == today.pick?.id {
                Text(verbatim: today.date(today.day))
            }
            if viewing != nil || recipe.id != today.pick?.id {
                Button { goBack(today) } label: {
                    Text(L10n.tr("回到今天")).foregroundStyle(theme.accent).contentShape(.rect.inset(by: -12))
                }
                .buttonStyle(.plain).accessibilityIdentifier("home.today")
            }
        }
        .font(InkFont.body(15)).foregroundStyle(theme.inkSoft).lineLimit(large ? nil : 1).minimumScaleFactor(large ? 1 : 0.6)
        .frame(height: large ? nil : Self.dayLine * max(1, Self.scale(typeSize)), alignment: .leading)
    }

    /// Why it is today's while the glass is empty, and something about the drink once it is full. Always one size: a story too
    /// long for its lines is told in fewer sentences.
    @ViewBuilder private func tale(_ today: TodayPage, _ recipe: Recipe) -> some View {
        let full = stage.poured >= 0.999, empty = stage.poured <= 0.001
        let story = TodayPage.tellings(recipe), why = recipe.id == today.pick?.id && viewing == nil ? today.reason ?? recipe.tagline : recipe.tagline
        // Settled while the last garnish still falls and the line is hidden, so it never comes up through another.
        let tells = isTelling || full && stage.isBusy && today.isOpen && !hasColoured
        let texts = tells ? [L10n.tr("今天的颜色，留在{0}里了", L10n.date(today.day.date, template: "LLLL"))] : full ? story : [why]
        Group {
            if large {
                // Both are measured, so what stands below does not move when one takes the place of the other.
                ZStack(alignment: .topLeading) {
                    line(story[0]).hidden()
                    line(why).hidden()
                    line(texts[0])
                }
            } else {
                ViewThatFits(in: .vertical) { ForEach(texts, id: \.self) { line($0) } }
                    .frame(maxWidth: .infinity).frame(height: Self.tale(typeSize, Self.says(recipe, today), width: page.size.width - 2 * Self.margin) - 8).padding(.bottom, 8)
            }
        }
        // Only this one line gives way in sight. Another drink's words change with the drink, never through each other.
        .id(tells).transition(.opacity)
        .modifier(Fade(shown: stage.isBusy || !(full || empty) ? 0 : 1, over: 0.35))
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.tale")
    }

    private func line(_ text: String) -> some View {
        BalancedText(text, alignment: large ? .leading : .center) {
            $0.font(InkFont.body(Self.taleSize)).multilineTextAlignment(large ? .leading : .center)
        }
        .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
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
        // The day is written down now, whatever becomes of the drop; only the row waits for it to land.
        if isFirst, !reduceMotion, let color = recipe.look.colors.first, let surface = stage.surface { bead = Bead(color: color, from: surface) }
        today.actions.pour(recipe)
        guard isFirst else { return }
        if !hasColoured {
            hasColoured = true
            isTelling = true
            Task { try? await Task.sleep(for: .seconds(4)); withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { isTelling = false } }
        }
    }

    /// The drop, out of the glass and into its place in the row.
    @ViewBuilder private func flight(to place: Anchor<CGPoint>?) -> some View {
        if let bead, let place {
            GeometryReader { page in
                let corner = page.frame(in: .global).origin
                BeadFlight(bead: bead, from: CGPoint(x: bead.from.x - corner.x, y: bead.from.y - corner.y), to: page[place], land: land)
            }
            // Measured from the left in every language, as the glass is.
            .environment(\.layoutDirection, .leftToRight)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func land() {
        guard bead != nil else { return }
        bead = nil
        landed = true
        Task { try? await Task.sleep(for: .milliseconds(260)); landed = false }
    }

    private func words(_ recipe: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if large { middle(recipe) }
            if let drink = PaintDrink.of(recipe, catalog: catalog) { PaintBar(stage: stage, drink: drink).allowsHitTesting(false) }
        }
    }

    /// What to do with the glass, or what is going into it. Both take the same place, so nothing on the page moves and no
    /// word lies on the glass.
    @ViewBuilder private func middle(_ recipe: Recipe) -> some View {
        let mark = today.flatMap { $0.marks[$0.day] }
        if let today, stage.poured >= 0.999, !stage.isBusy, viewing == nil, mark?.recipe?.id == recipe.id || today.drunk.contains(recipe.id) {
            let had = today.drunk.contains(recipe.id)
            HStack(spacing: 0) {
                Button { if had { today.actions.open(recipe) } else { today.actions.drink(recipe) } } label: {
                    Text(had ? L10n.tr("喝过了") : L10n.tr("真喝了一杯？")).font(InkFont.item(17)).foregroundStyle(theme.accent)
                        .frame(minHeight: 44).contentShape(.rect)
                }
                .sensoryFeedback(.success, trigger: had) { _, now in now }
                .accessibilityIdentifier(had ? "home.had" : "home.sip")
                // A curious tap can be taken back, until something is written about the drink.
                if had, today.isFresh(recipe) {
                    Button { today.actions.takeBack(recipe) } label: {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 14)).foregroundStyle(theme.inkSoft)
                            .frame(width: 44, height: 44).contentShape(.rect)
                    }
                    .accessibilityLabel(CoastOrder.tr("撤销")).accessibilityIdentifier("home.takeBack")
                }
            }
            .buttonStyle(.plain)
        } else {
            ZStack(alignment: large ? .leading : .center) {
                PourHint(stage: stage, hasPoured: hasPoured)
                PourLabel(stage: stage)
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func actions(_ recipe: Recipe) -> some View {
        Group {
            if large {
                // Side by side while they fit, whole words either way.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { empty; Spacer(minLength: 12); written(recipe) }.fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 0) { empty; written(recipe) }
                }
            } else {
                HStack(spacing: 8) {
                    empty
                    Spacer(minLength: 0)
                    middle(recipe)
                    Spacer(minLength: 0)
                    written(recipe)
                }
                .minimumScaleFactor(0.6)
            }
        }
        .lineLimit(1)
        .font(InkFont.item(17)).buttonStyle(.plain)
    }

    @ViewBuilder private var empty: some View {
        if let counter {
            Button(action: counter) {
                Text(L10n.tr("自己调")).frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(.rect)
            }
            .accessibilityIdentifier("home.counter")
        }
    }

    private func written(_ recipe: Recipe) -> some View {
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
}

/// Words come and go where they stand. Animating the page itself would carry them there: opened on a full glass, the line
/// under it used to travel down across the glass.
private struct Fade: ViewModifier {
    let shown: Double
    var over = 0.24
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : .easeOut(duration: over)) { $0.opacity(shown) }
    }
}

/// The colour a day takes, thrown up out of the glass and falling into the row.
private struct Bead: Equatable {
    let color: String
    /// On the screen.
    let from: CGPoint
}

private struct BeadFlight: View {
    let bead: Bead
    let from, to: CGPoint
    let land: () -> Void
    @State private var time = 0.0

    var body: some View {
        Drop(time: time, color: RGB(hex: bead.color).color, from: from, to: to)
            .onAppear { withAnimation(.linear(duration: 0.7)) { time = 1 } completion: { land() } }
            // Turned away from halfway, the day still has its colour.
            .onDisappear(perform: land)
    }

    private struct Drop: View, Animatable {
        var time: Double
        let color: Color
        let from, to: CGPoint
        @Environment(\.inkTheme) private var theme
        nonisolated var animatableData: Double { get { time } set { time = newValue } }

        var body: some View {
            // Thrown `up` so high, it falls the rest of the way in the time that is left.
            let up = 44.0, down = max(1, to.y - from.y), start = 2 * up + 2 * (up * up + up * down).squareRoot()
            // Rimmed with paper and drawn round in ink: it leaves a drink of its own colour, and a pale one crosses pale paper.
            Circle().fill(color).overlay { Circle().strokeBorder(theme.ink.opacity(0.5), lineWidth: 1.2) }
                .frame(width: 22, height: 22).background { Circle().fill(theme.paper).padding(-2.5) }
                .scaleEffect(1 - 0.66 * time)
                .position(x: from.x + (to.x - from.x) * time, y: from.y - start * time + (start + to.y - from.y) * time * time)
        }
    }
}

/// A name set upright, one character under the other. Marks that run along the line turn with it, and small kana keep to
/// the right of their square.
private struct UprightName: View {
    let name: String
    init(_ name: String) { self.name = name }

    private static let turned = Set("ー—―–-～〜…‥（）()「」『』〈〉《》【】[]：:")
    private static let small = Set("ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ")

    var body: some View {
        VStack(spacing: 3) {
            ForEach(Array(name.enumerated()), id: \.offset) { _, mark in
                Text(verbatim: String(mark))
                    .rotationEffect(.degrees(Self.turned.contains(mark) ? 90 : 0))
                    .offset(x: Self.small.contains(mark) ? 2 : 0, y: Self.small.contains(mark) ? -2 : 0)
            }
        }
        .font(InkFont.body(18))
        .accessibilityElement(children: .ignore).accessibilityLabel(name)
    }
}

/// Observe the changing fill here so the title, actions and gestures stay in place during a pour.
private struct PourHint: View {
    let stage: PaintStage
    let hasPoured: Bool
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        let more = stage.poured > 0.001 && stage.poured < 0.999
        return Text(more ? L10n.tr("按住，接着倒") : L10n.tr("按住，倒酒"))
            .font(InkFont.body(16)).foregroundStyle(theme.lamplit)
            // Between two buttons a long language needs a second line at the larger sizes.
            .lineLimit(large ? nil : 2).multilineTextAlignment(large ? .leading : .center)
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
            text(name, 38).lineLimit(2).minimumScaleFactor(0.5)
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

    private func line(_ words: String, _ size: CGFloat) -> some View { text(words, size).lineLimit(1).fixedSize() }

    private func text(_ words: String, _ size: CGFloat) -> Text {
        Text(verbatim: words)
            .font(serif ? .custom(InkFont.serif, size: size, relativeTo: .largeTitle) : InkFont.display(size * 0.7))
            .tracking(serif ? -0.8 : 0)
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
            .lineLimit(1).minimumScaleFactor(0.5)
        } else if let drink = stage.drink, stage.isIcing || stage.isGarnishing {
            Text(verbatim: stage.isIcing ? drink.iceKind.name : drink.garnish.map(\.name).joined(separator: L10n.listSeparator))
                .font(InkFont.item(18)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
