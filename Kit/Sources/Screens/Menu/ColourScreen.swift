import Catalog
import Engine
import Ink
import SwiftUI

/// Every drink as a drop of its own colour, on one sheet. Slide a finger over it to read the names, lift it and that
/// colour runs until it is the page; slide off the card to leave it. The same sheet can be read in several lights: every drop
/// keeps its row and its column, and what a light has nothing to say about dries.
public struct ColourScreen: View {
    public struct Actions {
        public var find: () -> Void = {}
        public var counter: () -> Void = {}
        public var journal: () -> Void = {}
        public var replaceDetail: ((Recipe) -> Void)?
        public var printSelection: ([Recipe], Bool) -> Bool = { _, _ in false }
        public var full: () -> Void = {}
        public var shelf = ShelfActions()
        public var settings: () -> Void = {}
        /// The drink stands on the first page now.
        public var picked: () -> Void = {}
        /// A drink of the reader's own has no print to stand there.
        public var open: (Recipe) -> Void = { _ in }
        public init() {}
    }

    private let model: MenuScreen.Model
    private let actions: Actions
    @State private var order = Order()
    @State private var touch = ColourCard.Touch()
    @State private var lift = 0.0
    private let supply: ColourPantry
    private let matches: [ColourLight: Set<String>]
    private let photo: ShelfPhoto?
    @SceneStorage(ColourLight.key) private var light = ColourLight.all
    /// The shelf stands open under the card.
    @Binding private var shelving: Bool
    /// Drops are being picked for a menu.
    @Binding private var picking: Bool
    @State private var pickedIDs: [String] = []
    private var included: Set<String>? { matches[light] }
    /// Whose paint shows. A drink that can be made, but not in its own colour, is only a ring; it is there to be held like the rest.
    private var lit: Set<String>? {
        guard light == .ready, let included, !supply.faded.isEmpty else { return included }
        return included.subtracting(model.swatches.filter { supply.faded.contains($0.swatchID) }.map(\.id))
    }
    /// The shelf is being searched, and has the page to itself.
    @State private var searching = false
    /// How far a finger has the shelf's edge down from where it rests.
    @State private var slid: CGFloat = 0
    @State private var bloom = 0.0
    /// Counts the drops let go of to be opened, for the fingertip.
    @State private var letGo = 0
    @State private var aim = ColourAim()
    @State private var hand: Hand?
    /// The glass leaps from one lit drop to the next across the unlit ones; everywhere else it is where the finger is.
    @State private var glides = false
    @GestureState private var pressing = false
    @State private var leaving = false
    @State private var standing: String?
    private let stage = PaintStage.shared
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `had` holds the cocktails in the journal.
    public init(model: MenuScreen.Model, had: Set<String>, supply: ColourPantry = .init(), photo: ShelfPhoto? = nil,
                shelving: Binding<Bool> = .constant(false), picking: Binding<Bool> = .constant(false), actions: Actions) {
        self.model = model
        self.supply = supply
        self.photo = photo
        _shelving = shelving
        _picking = picking
        matches = ColourLight.matches(model, had: had, supply: supply)
        self.actions = actions
    }

    public var body: some View {
        Group {
            if !typeSize.isAccessibilitySize { card } else if shelving { shelf } else { list }
        }
        .foregroundStyle(theme.ink)
        .background(PaperBackground())
        .onAppear {
            leaving = false
            bloom = 0
            if light == .creations && model.personal.isEmpty { light = .all }
        }
        .onChange(of: shelving, initial: true) { _, open in
            guard open else { searching = false; return }
            calm()
            light = .ready
        }
        .onDisappear { hand = nil; calm() }
        .onChange(of: included) { _, visible in
            calm()
            pickedIDs.removeAll { visible?.contains($0) == false || model.catalog.recipe($0) == nil }
        }
    }

    // MARK: The card

    private var card: some View {
        PaintPage { page in
            let count = model.swatches.count
            // Standing half open, the card lies flat under the hand and the drink it points at stands above the fold.
            let flat = page.bend.map { $0.upperBound + 12 } ?? Self.head
            // The page alone settles the columns, as if the whole card lay on it. A light, a ledge or the shelf only makes the
            // sheet step back.
            let columns = ColourGrid(count: count, in: Self.area(page.size.width, from: flat, to: page.size.height - Self.foot)).columns
            // With the shelf open it is the shelf that lies flat, and the card goes above the fold.
            let shelfTop = page.bend?.lowerBound ?? Self.head + max(132, page.size.height * 0.38)
            let area = shelving ? Self.area(page.size.width, from: Self.head, to: min(page.size.height - Self.foot, shelfTop + slid) - 6)
                : Self.area(page.size.width, from: flat, to: page.size.height - ledgeHeight + slid)
            let grid = ColourGrid(count: count, in: area, columns: columns)
            let drops = order.drops(model, had: lit, columns: columns)
            let chosen = touch.chosen.flatMap { drops.indices.contains($0) ? selectedRecipe(drops[$0]) : nil }
            VStack(alignment: .leading, spacing: 0) {
                if !filling {
                    heading(chosen, glimpse: page.bend == nil || shelving).padding(.horizontal, 19).frame(height: Self.head, alignment: .topLeading)
                    Spacer(minLength: 0)
                }
                if shelving {
                    // Being searched it takes the whole page over the card, so that neither the keyboard nor the card is in its way.
                    shelf.frame(height: max(1, filling ? page.size.height : page.size.height - (page.bend?.upperBound ?? shelfTop) - slid))
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom))
                } else {
                    ledge.frame(height: ledgeHeight - slid, alignment: .top)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(alignment: .top) {
                if let bend = page.bend, !shelving { upright(chosen).frame(height: max(1, bend.lowerBound - Self.head - 12)).padding(.top, Self.head) }
            }
            .opacity(leaving ? 0 : 1)
            .background {
                Color.clear.contentShape(.rect)
                    .gesture(slide(grid, drops: drops))
                    .accessibilityHidden(true)
            }
            .background {
                GeometryReader { sheet in
                    let corner = sheet.frame(in: .global).origin
                    let shift = CGPoint(x: page.origin.x - corner.x, y: page.origin.y - corner.y)
                    ColourCard(drops, grid: grid.moved(by: shift), touch: touch.moved(by: shift), lift: lift, mine: included == nil ? 0 : 1, bloom: bloom)
                        // A page of another shape has another arrangement: the two cross over instead of jumping.
                        .id(grid.columns).transition(.opacity)
                        .animation(glides && !reduceMotion ? .interactiveSpring(response: 0.16, dampingFraction: 0.86) : nil, value: touch.point)
                        .mask { LinearGradient(colors: [isOpenSpread ? .clear : .black, .black], startPoint: direction == .rightToLeft ? .leading : .trailing,
                                               endPoint: UnitPoint(x: direction == .rightToLeft ? 0.06 : 0.94, y: 0.5)) }
                }
                .environment(\.layoutDirection, .leftToRight)
                .ignoresSafeArea()
            }
            .onChange(of: grid) { _, _ in calm() }
            // The system may take the finger for itself, along the edges above all.
            .onChange(of: pressing) { _, down in
                guard !down else { return }
                Task { if hand != nil, !pressing { hand = nil; calm() } }
            }
            .overlay {
                if picking && touch.chosen == nil {
                    ForEach(pickedIDs, id: \.self) { id in
                        if let i = drops.firstIndex(where: { $0.id == id }), let pos = pickedIDs.firstIndex(of: id) {
                            Text(verbatim: String(pos + 1)).font(InkFont.item(13)).lineLimit(1).minimumScaleFactor(0.55)
                                .frame(width: grid.cell * 0.82, height: grid.cell * 0.82)
                                .background { Circle().fill(theme.paper).stroke(theme.ink, lineWidth: 1.2) }
                                .position(grid.center(of: i)).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                }
            }
            .overlay { bands(in: area) }
            .sensoryFeedback(.selection, trigger: touch.chosen) { _, new in new != nil }
            .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: letGo)
        }
    }

    private static let head: CGFloat = 64
    private static func area(_ width: CGFloat, from top: CGFloat, to bottom: CGFloat) -> CGRect {
        CGRect(x: 14, y: top, width: max(1, width - 28), height: max(1, bottom - top))
    }
    /// What the card leaves free under it when nothing stands there.
    private static let foot: CGFloat = 10
    private var filling: Bool { shelving && searching }

    /// Said once under a card on which nothing is lit yet.
    private var emptyNote: String? {
        guard included?.isEmpty == true else { return nil }
        return switch light {
        case .mine: L10n.tr("喝过一杯，就上一格色")
        case .liked: L10n.tr("收藏过的酒都在这儿，想喝了随时来翻。")
        default: nil
        }
    }

    /// What the card stands on in this light: the shelf, the journal, or the counter.
    private var ledgeHeight: CGFloat {
        guard !picking else { return Self.foot }
        let height: CGFloat = switch light {
        case .ready: 98
        case .mine, .creations: 54
        default: Self.foot
        }
        return height + (emptyNote == nil ? 0 : 44)
    }

    @ViewBuilder private var ledge: some View {
        if picking { Color.clear } else {
            VStack(spacing: 0) {
                if let emptyNote {
                    Text(verbatim: emptyNote).font(InkFont.body(15)).foregroundStyle(theme.inkSoft).minimumScaleFactor(0.7)
                        .padding(.horizontal, 19).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                switch light {
                case .ready: ShelfLedge(ingredients: shelved, supply: supply, slide: slideShelf) { withAnimation(spring) { shelving = true } }
                case .mine: way(L10n.tr("翻翻每一杯的记录"), "journal", actions.journal)
                case .creations: way(L10n.tr("从空杯调一杯"), "counter", actions.counter)
                default: Color.clear
                }
            }
        }
    }

    private func way(_ title: String, _ id: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Text(verbatim: title).font(InkFont.body(17)).foregroundStyle(theme.accent)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain).padding(.horizontal, 19).accessibilityIdentifier("colours." + id)
    }

    /// Every pan there is, and whatever stands at home that no recipe asks for.
    private var shelved: [Ingredient] {
        let known = Set(model.pans.map(\.id))
        return model.pans + supply.owned.subtracting(known).subtracting(Pantry.staples).sorted().compactMap { model.catalog[$0] }
    }

    private var shelf: some View {
        PaintShelf(ingredients: shelved, supply: supply, suggested: supply.next.flatMap { model.catalog[$0.ingredient] }, photo: photo,
                   searching: $searching.animation(spring), slide: slideShelf, actions: actions.shelf) { withAnimation(spring) { shelving = false } }
    }

    /// Whether the finger has set off from where it came down.
    private enum Hand { case still, moving }

    private func selectedRecipe(_ drop: ColourDrop) -> Recipe? {
        guard let r = model.catalog.recipe(drop.id) ?? model.recipe(drop.id) else { return nil }
        return included?.contains(r.id) == false ? nil : preferred(r)
    }

    private func preferred(_ recipe: Recipe) -> Recipe {
        if light == .ready { return supply.ready[recipe.swatchID] ?? recipe }
        if light == .liked { return supply.liked[recipe.swatchID] ?? recipe }
        return recipe
    }

    private func slide(_ grid: ColourGrid, drops: [ColourDrop]) -> some Gesture {
        func drop(at point: CGPoint, slack: CGFloat, over: CGFloat) -> Int? {
            grid.drop(at: point, holding: touch.chosen, slack: slack, over: over, count: drops.count) { included?.contains(drops[$0].id) != false }
        }
        return DragGesture(minimumDistance: 0)
            .updating($pressing) { _, down, _ in down = true }
            .onChanged { value in
                guard !leaving else { return }
                let point: CGPoint, found: Int?
                if hand == nil {
                    point = value.startLocation
                    found = drop(at: point, slack: 14, over: 14)
                    guard found != nil else { return }
                    hand = .still
                    aim = ColourAim()
                } else {
                    guard hand == .moving || hypot(value.translation.width, value.translation.height) > 6 else { return }
                    hand = .moving
                    point = value.location
                    found = drop(at: point, slack: 44, over: 24)
                }
                aim.move(to: found, at: value.time.timeIntervalSinceReferenceDate)
                guard let found else { calm(); return }
                glides = included != nil && touch.chosen != nil && touch.chosen != found
                touch.point = grid.gaze(point, on: found)
                touch.chosen = found
                if lift < 1 { withAnimation(spring) { lift = 1 } }
            }
            .onEnded { value in
                defer { hand = nil }
                guard hand != nil, !leaving else { return }
                guard let index = aim.released(at: value.time.timeIntervalSinceReferenceDate) else { calm(); return }
                touch.chosen = index
                choose(drops)
            }
    }

    private var spring: Animation? { reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.86) }

    private func choose(_ drops: [ColourDrop]) {
        guard let index = touch.chosen, drops.indices.contains(index) else { return }
        guard let recipe = selectedRecipe(drops[index]) else { calm(); return }
        if picking { calm(); mark(drops[index].id); return }
        if let replace = actions.replaceDetail { calm(); replace(recipe); return }
        guard let drink = PaintDrink.of(recipe, catalog: model.catalog) else { calm(); actions.open(recipe); return }
        letGo += 1
        DrinkDeck.shared.follow(drops.compactMap { selectedRecipe($0) }.filter { FolioPlate.original(for: $0) != nil })
        if isOpenSpread {
            // The facing page already holds a glass; this one takes its place.
            if stage.drink == nil { stage.show(drink, entrance: .wet) } else { stage.turn(to: drink, direction: 1) }
            calm()
            return
        }
        guard !reduceMotion else { stage.show(drink, entrance: .painted); actions.picked(); return }
        stage.warm([drink.id])
        withAnimation(.easeOut(duration: 0.16)) { leaving = true }
        withAnimation(.easeIn(duration: 0.42)) { bloom = 1 } completion: {
            DrinkDeck.shared.isArriving = true
            stage.show(drink, entrance: .flooded)
            actions.picked()
            calm()
        }
    }

    /// The ledge comes up with the finger and the open shelf goes down with it. Let go far or fast enough it goes the rest of the way.
    private func slideShelf(_ slide: ShelfSlide) {
        let way: CGFloat = shelving ? 1 : -1
        switch slide {
        case .moved(let down):
            guard !leaving else { return }
            let gone = max(0, down * way)
            // Opening, there is only paper under the ledge, so it grows heavier.
            slid = way * (shelving ? gone : 150 * (1 - exp(-gone / 150)))
        case .let(let down, let speed):
            guard slid != 0 else { return }
            withAnimation(spring) {
                slid = 0
                if down * way > 56 || speed * way > 500 { shelving = way < 0 }
            }
        }
    }

    private func calm() {
        touch.chosen = nil
        withAnimation(spring) { lift = 0 }
    }

    /// The drink under the finger, else the one in the glass. It waits for the finger to linger.
    private func upright(_ chosen: Recipe?) -> some View {
        let id = chosen.flatMap(FolioPlate.original) ?? stage.drink?.id
        return ZStack {
            if let standing { FolioPlate(standing).id(standing).transition(.opacity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: id) {
            if standing != nil { try? await Task.sleep(for: .milliseconds(110)) }
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { standing = id }
        }
    }

    // MARK: Words

    private func mark(_ id: String) {
        if let index = pickedIDs.firstIndex(of: id) { pickedIDs.remove(at: index) }
        else if pickedIDs.count < 100 { pickedIDs.append(id) }
        else { actions.full() }
    }

    private func makePrint() {
        let drinks = pickedIDs.compactMap { model.catalog.recipe($0) }.map(preferred)
        guard !drinks.isEmpty, actions.printSelection(drinks, light == .ready) else { return }
        picking = false
        pickedIDs = []
    }

    private func heading(_ recipe: Recipe?, glimpse: Bool = false) -> some View {
        HStack(spacing: 4) {
            if let recipe {
                name(of: recipe).lineLimit(1).minimumScaleFactor(0.6).frame(minHeight: 44).allowsHitTesting(false)
                Spacer(minLength: 0)
                if glimpse { ColourGlimpse(recipe: recipe) }
            } else if picking {
                InkCloseButton { picking = false; pickedIDs = [] }
                    .frame(width: 44, height: 44).accessibilityIdentifier("colours.cancel-print")
                Spacer(minLength: 0)
                Button(action: makePrint) {
                    Text(L10n.tr("制作酒单（{0}）", pickedIDs.count)).font(InkFont.item(18)).lineLimit(1).minimumScaleFactor(0.65)
                        .frame(minHeight: 44).contentShape(.rect)
                }
                .disabled(pickedIDs.isEmpty).accessibilityIdentifier("colours.print-selection")
            } else {
                // Two lights to switch between; a rarer one, turned on from 找酒, takes the second place while it is on.
                HStack(alignment: .firstTextBaseline, spacing: 18) {
                    word(.all)
                    word(light == .all ? .ready : light)
                }
                Spacer(minLength: 0)
                // The open shelf has a magnifier and a count of its own.
                if !shelving {
                    Button(action: actions.find) { Image(systemName: "magnifyingglass").frame(width: 44, height: 44).contentShape(.rect) }
                        .accessibilityLabel(L10n.tr("找酒")).accessibilityIdentifier("colours.search")
                    Button(action: actions.settings) { Image(systemName: "gearshape").frame(width: 44, height: 44).contentShape(.rect) }
                        .accessibilityLabel(L10n.tr("设置")).accessibilityIdentifier("colours.settings")
                }
            }
        }
        .buttonStyle(.plain).font(.system(size: 19)).padding(.top, 4)
    }

    /// One line of text, so both names change in the same frame while a finger runs over the card.
    private func name(of recipe: Recipe) -> Text {
        let title = Text(verbatim: recipe.name).font(InkFont.display(26))
        guard !recipe.nameEn.isEmpty, L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name) else { return title }
        let echo = Text(verbatim: "\u{2002}" + recipe.nameEn).font(.custom(InkFont.serif, size: 20)).foregroundStyle(theme.inkSoft)
        return Text("\(title)\(echo)")
    }

    private func word(_ item: ColourLight) -> some View {
        let on = item == light
        return Button {
            guard !on else { return }
            calm()
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.38)) {
                light = item
                shelving = false
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(verbatim: item.title).font(on ? InkFont.display(25) : InkFont.body(18))
                // The open shelf counts for itself. This one only fades, so that the words stay where they are and stay whole to the touch.
                Text(verbatim: String(matches[item]?.count ?? model.swatches.count)).font(InkFont.body(15)).opacity(shelving ? 0 : 1)
            }
            .foregroundStyle(on ? theme.ink : theme.inkSoft)
            .lineLimit(1).minimumScaleFactor(0.55).frame(minHeight: 44).contentShape(.rect)
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("colours." + item.rawValue)
    }

    // MARK: Without the card

    /// Drinks by the colour they are called, for VoiceOver and for the largest type.
    private var groups: [(color: SearchColor, drinks: [Recipe])] {
        let shown = model.swatches.filter { included?.contains($0.id) != false }.map(preferred)
        let sorted = Dictionary(grouping: shown) { SearchColor.of($0.look.colors.last ?? "#EEE9D7") }
        return SearchColor.allCases.compactMap { color in sorted[color].map { (color, $0) } }
    }

    /// One stop for each colour; a swipe up or down goes through its drinks.
    private func bands(in area: CGRect) -> some View {
        Color.clear.accessibilityElement(children: .contain).accessibilityChildren {
            VStack(spacing: 0) {
                ForEach(groups, id: \.color) { group in
                    ColourBand(title: group.color.name, drinks: group.drinks) { choose(only: $0) }
                }
            }
        }
        .frame(width: area.width, height: area.height)
        .position(x: area.midX, y: area.midY)
        .allowsHitTesting(false)
    }

    private func choose(only candidate: Recipe) {
        let recipe = preferred(candidate)
        if picking {
            if let swatch = model.swatches.first(where: { $0.swatchID == candidate.swatchID }) { mark(swatch.id) }
            return
        }
        if let replace = actions.replaceDetail { replace(recipe); return }
        guard let drink = PaintDrink.of(recipe, catalog: model.catalog) else { actions.open(recipe); return }
        DrinkDeck.shared.follow(groups.flatMap { $0.drinks }.filter { FolioPlate.original(for: $0) != nil })
        if isOpenSpread, stage.drink != nil { stage.turn(to: drink, direction: 1) } else { stage.show(drink, entrance: .painted) }
        if !isOpenSpread { actions.picked() }
    }

    private var list: some View {
        InkScroll {
            LazyVStack(alignment: .leading, spacing: 0) {
                heading(nil)
                if !picking, light != .all { ledge.frame(minHeight: ledgeHeight) }
                ForEach(groups, id: \.color) { group in
                    Text(verbatim: group.color.name).font(InkFont.item()).foregroundStyle(theme.inkSoft)
                        .padding(.top, 22).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                    ForEach(group.drinks) { drink in
                        Button { choose(only: drink) } label: {
                            HStack(spacing: 16) {
                                let colors = drink.look.colors.map { RGB(hex: $0).color }
                                Circle().fill(LinearGradient(colors: colors.reversed(), startPoint: .top, endPoint: .bottom)).frame(width: 34, height: 34)
                                    .overlay { Circle().stroke(theme.inkFaint, lineWidth: 0.6) }
                                Text(verbatim: drink.name).font(InkFont.body(19)).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                if picking, let position = pickedIDs.firstIndex(where: { model.catalog.recipe($0)?.swatchID == drink.swatchID }) {
                                    Text(verbatim: String(position + 1)).font(InkFont.item(18))
                                }
                            }
                            .frame(minHeight: 60).contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("colours.recipe." + drink.id)
                        Divider()
                    }
                }
            }
            .padding(.horizontal, 19).padding(.bottom, 40)
        }
    }

    /// The card's order, worked out again only when the drinks or its columns change.
    @MainActor private final class Order {
        private var edition: UUID?, had: Set<String> = [], columns = 0, drops: [ColourDrop] = []

        /// Without a light to say what is `had`, the last one still holds: its drops keep their paint while the others get theirs back.
        func drops(_ model: MenuScreen.Model, had lit: Set<String>?, columns: Int) -> [ColourDrop] {
            let had = lit ?? self.had
            if model.edition != edition || had != self.had || columns != self.columns {
                (edition, self.had, self.columns) = (model.edition, had, columns)
                drops = ColourDrop.arranged(model.swatches.map {
                    ColourDrop(id: $0.id, colors: $0.look.colors.map(RGB.init(hex:)), had: had.contains($0.id))
                }, columns: columns)
            }
            return drops
        }
    }
}

/// The drink a finger points at, at the end of the title: in the same place whatever the finger does, and never on the card.
private struct ColourGlimpse: View {
    let recipe: Recipe
    @State private var shown: Recipe?

    var body: some View {
        // The glass hangs below the line, never above it: a closed Duo has no room over its title.
        Color.clear.frame(width: 58, height: 44)
            .overlay(alignment: .top) {
                if let shown {
                    DrinkIllustration(shown).frame(width: 54, height: 54).id(shown.id)
                        .opacity(shown.id == recipe.id ? 1 : 0).transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.09), value: shown?.id == recipe.id)
            .allowsHitTesting(false).accessibilityHidden(true)
            .task(id: recipe.id) {
                // A finger sweeping past asks for no print.
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { return }
                if let plate = FolioPlate.original(for: recipe) { await CoastArt.warm(plate) }
                guard !Task.isCancelled else { return }
                shown = recipe
            }
    }
}

private struct ColourBand: View {
    let title: String
    let drinks: [Recipe]
    let pick: (Recipe) -> Void
    @State private var index = 0

    var body: some View {
        let drink = drinks[min(index, drinks.count - 1)]
        Rectangle()
            .accessibilityElement()
            .accessibilityLabel(title + L10n.listSeparator + String(drinks.count))
            .accessibilityValue(drink.name)
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { index = (min(index, drinks.count - 1) + ($0 == .increment ? 1 : drinks.count - 1)) % drinks.count }
            .accessibilityAction { pick(drink) }
    }
}
