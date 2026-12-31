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
        /// A recipe of the reader's own, written down.
        public var write: () -> Void = {}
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
    /// What one tap put on the shelf together, until the shelf is closed.
    @State private var stocked: [IngredientID] = []
    /// One's own drinks with a ring round them just now, and those that have had theirs.
    @State private var circled: Set<String> = []
    @AppStorage("colours.circled", store: L10n.defaults) private var circledBefore = ""
    /// The drop that is open was opened by nobody's finger.
    @State private var isShowing = false
    @AppStorage("colours.openedByItself", store: L10n.defaults) private var hasSeenADropOpen = false
    @AppStorage(EverydayOffer.answeredKey, store: L10n.defaults) private var answeredEveryday = false
    private var included: Set<String>? { matches[light] }
    /// Whose paint shows. A drink that can be made, but not in its own colour, is only a ring; it is there to be held like the rest.
    private var lit: Set<String>? {
        guard light == .ready, let included, !supply.faded.isEmpty else { return included }
        return included.subtracting(model.swatches.filter { supply.faded.contains($0.swatchID) }.map(\.id))
    }
    /// The shelf is being searched, and has the page to itself.
    @State private var searching = false
    /// How far the shelf is up: 0 is its edge under the card, 1 the whole of it.
    @State private var rise = 0.0
    @State private var sheet = SheetHand()
    @State private var isGliding = false
    /// The rest of the shelf is laid out under its edge before a finger comes for it.
    @State private var isShelfLaid = false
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

    /// `had` holds the cocktails in the journal, `opening` is the light the very first visit finds.
    public init(model: MenuScreen.Model, had: Set<String>, opening: ColourLight = .all, supply: ColourPantry = .init(), photo: ShelfPhoto? = nil,
                shelving: Binding<Bool> = .constant(false), picking: Binding<Bool> = .constant(false), actions: Actions) {
        self.model = model
        _light = SceneStorage(wrappedValue: opening, ColourLight.key)
        self.supply = supply
        self.photo = photo
        _shelving = shelving
        _rise = State(initialValue: shelving.wrappedValue ? 1 : 0)
        _picking = picking
        matches = ColourLight.matches(model, had: had, supply: supply)
        self.actions = actions
    }

    public var body: some View {
        Group {
            if !typeSize.isAccessibilitySize { card } else if shelving { shelf() } else { list }
        }
        .foregroundStyle(theme.ink)
        .background(PaperBackground())
        .onAppear {
            leaving = false
            bloom = 0
        }
        .onChange(of: shelving, initial: true) { before, open in
            if open { calm(); light = .ready } else { searching = false; stocked = [] }
            // Thrown there by a finger it is on its way already.
            if before != open, rise != (open ? 1 : 0) { settle(open, speed: 0) }
        }
        .onDisappear { hand = nil; calm() }
        .onChange(of: light) { stocked = [] }
        .onChange(of: included) { _, visible in
            calm()
            pickedIDs.removeAll { visible?.contains($0) == false || model.catalog.recipe($0) == nil }
        }
    }

    // MARK: The card

    private var card: some View {
        PaintPage { page in Rising(rise: rise, hand: sheet) { rise in card(page, rise: rise) } }
    }

    private struct Place { let grid: ColourGrid, top, high, low: CGFloat }

    /// Where the card and the shelf's edge are when the shelf is that far up.
    private func place(on page: PaintFrame, rise: Double) -> Place {
        let count = model.swatches.count
        // Standing half open, the card lies flat under the hand and the drink it points at stands above the fold.
        let flat = page.bend.map { $0.upperBound + 12 } ?? Self.head
        // The page alone settles the rows, as if the whole card lay on it. A light, a ledge or the shelf only makes the sheet step back.
        let rows = ColourGrid(count: count, in: Self.area(page.size.width, from: flat, to: page.size.height - Self.foot)).rows
        // With the shelf open it is the shelf that lies flat, and the card goes above the fold.
        let high = Self.high(page, count: count, rows: rows), low = page.size.height - ShelfEdge.height
        let near = ColourGrid(count: count, in: Self.area(page.size.width, from: flat, to: page.size.height - ledgeHeight), rows: rows)
        return Place(grid: rise == 0 ? near : near.moved(to: high.grid, by: min(max(rise, 0), 1)), top: low + (high.top - low) * rise, high: high.top, low: low)
    }

    @ViewBuilder private func card(_ page: PaintFrame, rise: Double) -> some View {
        let place = place(on: page, rise: rise), grid = place.grid
        let drops = order.drops(model, had: lit, on: grid)
        let chosen = touch.chosen.flatMap { drops.indices.contains($0) ? selectedRecipe(drops[$0]) : nil }
        VStack(alignment: .leading, spacing: 0) {
            if !filling {
                heading(chosen, glimpse: page.bend == nil || shelving).padding(.horizontal, 19).frame(height: Self.head, alignment: .topLeading)
                Spacer(minLength: 0)
            }
            ledge.frame(height: ledgeHeight, alignment: .top).opacity(max(0, 1 - rise * 5)).allowsHitTesting(rise == 0).accessibilityHidden(rise != 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) { if light == .ready || shelving, !picking { shelf(on: page, place, rise: rise).transition(.opacity) } }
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
                    .id(grid.rows).transition(.opacity)
                    .animation(glides && !reduceMotion ? .interactiveSpring(response: 0.16, dampingFraction: 0.86) : nil, value: touch.point)
                    .mask { LinearGradient(colors: [isOpenSpread ? .clear : .black, .black], startPoint: direction == .rightToLeft ? .leading : .trailing,
                                           endPoint: UnitPoint(x: direction == .rightToLeft ? 0.06 : 0.94, y: 0.5)) }
            }
            .environment(\.layoutDirection, .leftToRight)
            .ignoresSafeArea()
        }
        .onChange(of: grid) { _, _ in
            // The drops went away under the finger that lay on one: lifted now, it opens nothing.
            if hand != nil { aim = ColourAim() }
            if touch.chosen != nil || lift != 0 { calm() }
        }
        // The system may take the finger for itself, along the edges above all.
        .onChange(of: pressing) { _, down in
            guard !down else { return }
            Task { if hand != nil, !pressing { hand = nil; calm() } }
        }
        .overlay { if picking, touch.chosen == nil { numbers(grid, drops: drops) } }
        // Sorted by colour, for those who listen; not again for every step of the shelf.
        .overlay { if rise == 0 || rise == 1 { bands(in: grid.bounds) } }
        .overlay { marks(grid, drops: drops).opacity(max(0, 1 - rise * 4)) }
        .task(id: Arrival(light: light, count: included?.count ?? -1, shelving: shelving)) { await arrive(grid, drops: drops) }
        .sensoryFeedback(.selection, trigger: touch.chosen) { _, new in new != nil && hand != nil }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: letGo)
    }

    /// One sheet from its edge down. Being searched it takes the whole page over the card, so that neither the keyboard nor the card
    /// is in its way.
    private func shelf(on page: PaintFrame, _ place: Place, rise: Double) -> some View {
        shelf(rise: rise).frame(height: max(1, filling ? page.size.height : page.size.height - place.high))
            .offset(y: filling ? 0 : place.top)
            .frame(maxHeight: .infinity, alignment: .top)
            // Its paper may run on below the page, and nothing else of it.
            .mask { Rectangle().padding(.top, -20).padding(.bottom, -PaintShelf.under) }
            .onChange(of: place.low - place.high, initial: true) { _, way in sheet.way = way }
    }

    /// The order the drinks for a menu were picked in.
    private func numbers(_ grid: ColourGrid, drops: [ColourDrop]) -> some View {
        ForEach(pickedIDs, id: \.self) { id in
            if let i = drops.firstIndex(where: { $0.id == id }), let pos = pickedIDs.firstIndex(of: id) {
                Text(verbatim: String(pos + 1)).font(InkFont.item(13)).lineLimit(1).minimumScaleFactor(0.55)
                    .frame(width: grid.cell * 0.82, height: grid.cell * 0.82)
                    .background { Circle().fill(theme.paper).stroke(theme.ink, lineWidth: 1.2) }
                    .position(grid.center(of: i)).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    /// Where the shelf stands when it is up, and the card above it. The card lies as wide there as before, folded or not, whichever
    /// leaves its drops larger, and the shelf comes up to it.
    private static func high(_ page: PaintFrame, count: Int, rows: Int) -> (top: CGFloat, grid: ColourGrid) {
        let room = area(page.size.width, from: head, to: (page.bend?.lowerBound ?? head + max(160, page.size.height * 0.38)) - 8)
        let flat = ColourGrid(count: count, in: room, rows: rows), folded = ColourGrid(count: count, in: room, rows: rows, folded: true)
        let grid = folded.cell > flat.cell ? folded : flat
        if let bend = page.bend { return (bend.upperBound, grid) }
        return (head + grid.bounds.height + 14, grid.moved(by: CGPoint(x: 0, y: room.minY - grid.bounds.minY)))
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

    /// Where hardly more than rings shows, the everyday things are one tap away; and for as long as they can go back again.
    private var offersEveryday: Bool {
        guard light == .ready, !picking else { return false }
        return !EverydayOffer.added(stocked, supply).isEmpty || (included?.count ?? 0) <= DropNames.few && !answeredEveryday && EverydayOffer.stands(supply)
    }

    /// What the card stands on in this light: the shelf, the journal, or the counter.
    private var ledgeHeight: CGFloat {
        guard !picking else { return Self.foot }
        let height: CGFloat = switch light {
        case .ready: ShelfEdge.height + Self.foot
        case .mine, .creations: 54
        default: Self.foot
        }
        return height + (offersEveryday ? EverydayOffer.height : emptyNote == nil ? 0 : 44)
    }

    @ViewBuilder private var ledge: some View {
        if picking { Color.clear } else {
            VStack(spacing: 0) {
                if let emptyNote {
                    Text(verbatim: emptyNote).font(InkFont.body(15)).foregroundStyle(theme.inkSoft).minimumScaleFactor(0.7)
                        .padding(.horizontal, 19).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                if offersEveryday, rise == 0 {
                    EverydayOffer(supply: supply, actions: actions.shelf, stocked: $stocked) { answeredEveryday = true }
                } else if offersEveryday {
                    // The open shelf lies over this place and makes the same offer.
                    Color.clear.frame(height: EverydayOffer.height)
                }
                switch light {
                case .ready:
                    // On the card the shelf's own edge lies here.
                    if typeSize.isAccessibilitySize { ShelfLedge(ingredients: shelved, supply: supply) { shelving = true } } else { Color.clear }
                case .mine: way(L10n.tr("翻翻每一杯的记录"), "journal", actions.journal)
                case .creations:
                    HStack(spacing: 0) {
                        way(L10n.tr("从空杯调一杯"), "counter", actions.counter)
                        way(L10n.tr("写配方"), "write", actions.write).fixedSize(horizontal: true, vertical: false)
                    }
                default: Color.clear
                }
            }
        }
    }

    private func way(_ title: String, _ id: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Text(verbatim: title).font(InkFont.body(17)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(theme.accent)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain).padding(.horizontal, 19).accessibilityIdentifier("colours." + id)
    }

    /// Every pan there is, and whatever stands at home that no recipe asks for.
    private var shelved: [Ingredient] {
        let known = Set(model.pans.map(\.id))
        return model.pans + supply.owned.subtracting(known).subtracting(Pantry.staples).sorted().compactMap { model.catalog[$0] }
    }

    private func shelf(rise: Double = 1) -> some View {
        PaintShelf(ingredients: shelved, supply: supply, suggested: supply.next.flatMap { model.catalog[$0.ingredient] }, photo: photo,
                   rise: rise, isGliding: isGliding, isLaid: isShelfLaid || rise > 0, searching: $searching.animation(spring), stocked: $stocked,
                   answeredEveryday: $answeredEveryday, slide: slideShelf, actions: actions.shelf, open: { shelving = true }) { shelving = false }
            .task {
                try? await Task.sleep(for: .milliseconds(700))
                if !Task.isCancelled { isShelfLaid = true }
            }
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
                guard !leaving, sheet.held == nil, !isGliding else { return }
                let point: CGPoint, found: Int?
                if hand == nil {
                    point = value.startLocation
                    found = drop(at: point, slack: 14, over: 14)
                    guard found != nil else { return }
                    hand = .still
                    isShowing = false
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

    /// The shelf goes with the finger, point for point, from wherever it is just then. Let go far or fast enough it goes the rest of
    /// the way at the speed it has; past either end it grows heavy.
    private func slideShelf(_ slide: ShelfSlide) {
        guard !leaving, sheet.way > 0 else { return }
        switch slide {
        case .moved(let down):
            if sheet.held == nil { sheet.held = (sheet.rise, down) }
            guard let held = sheet.held else { return }
            let free = held.rise - (down - held.down) / sheet.way
            func heavy(_ over: Double) -> Double { let end = 46 / sheet.way; return end * (1 - exp(-over / end)) }
            rise = free > 1 ? 1 + heavy(free - 1) : free < 0 ? -heavy(-free) : free
        case .let(_, let speed):
            guard sheet.held != nil else { return }
            sheet.held = nil
            let thrown = rise - speed / sheet.way * 0.18
            let open = abs(speed) > 350 ? speed < 0 : thrown > 0.5
            settle(open, speed: -speed / sheet.way)
            if shelving != open { shelving = open }
        }
    }

    /// `speed` is the finger's, in whole ways a second.
    private func settle(_ open: Bool, speed: Double) {
        let end = open ? 1.0 : 0, rest = end - sheet.rise
        // Told to go where it is, it only gives up the little it was pulled past the end.
        let push = abs(rest) < 0.02 ? 0 : min(max(speed / rest, -12), 30)
        isGliding = !reduceMotion
        withAnimation(reduceMotion ? nil : .interpolatingSpring(duration: 0.4, bounce: 0.06, initialVelocity: push)) { rise = end } completion: {
            // Caught on the way, it is in a hand again.
            if sheet.held == nil { isGliding = false }
        }
    }

    private func calm() {
        isShowing = false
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

    // MARK: The first time

    private struct Arrival: Equatable { let light: ColourLight, count: Int, shelving: Bool }

    /// Once ever, on the first chosen set: one drop swells and says its name by itself, as if a finger lay on it, so that everybody
    /// knows the others can be asked too. A finger takes over at any moment.
    private func arrive(_ grid: ColourGrid, drops: [ColourDrop]) async {
        circled = []
        let own = model.personal.subtracting(circledBefore.split(separator: ",").map(String.init))
        let isShown = light == .all || light == .creations
        if !shelving, !picking, isShown, !own.isEmpty {
            // Where one's own drink went among all the others: a ring round it, once.
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.7)) { circled = own }
            circledBefore = model.personal.sorted().joined(separator: ",")
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.6)) { circled = [] }
            return
        }
        guard !shelving, !picking, !hasSeenADropOpen, let lit, lit.count > DropNames.few, hand == nil, touch.chosen == nil else { return }
        // Well known, and with room around it.
        let sheet = grid.bounds.insetBy(dx: grid.bounds.width * 0.22, dy: grid.bounds.height * 0.18)
        let candidates = drops.indices.filter { lit.contains(drops[$0].id) }
        let inside = candidates.filter { sheet.contains(grid.center(of: $0)) }
        func fame(_ index: Int) -> Int { Catalog.famousRank(of: selectedRecipe(drops[index])?.cocktailID ?? "") ?? .max }
        guard let index = (inside.isEmpty ? candidates : inside).min(by: { (fame($0), $0) < (fame($1), $1) }) else { return }
        try? await Task.sleep(for: .milliseconds(900))
        guard !Task.isCancelled, hand == nil, touch.chosen == nil else { return }
        hasSeenADropOpen = true
        isShowing = true
        touch.point = grid.center(of: index)
        touch.chosen = index
        withAnimation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.8)) { lift = 1 }
        try? await Task.sleep(for: .seconds(1.9))
        // It is let go of only if no finger has it by now.
        guard hand == nil, touch.chosen == index else { return }
        isShowing = false
        touch.chosen = nil
        withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9)) { lift = 0 }
    }

    /// What is written on the sheet: the names of a few, and the ring round one's own.
    @ViewBuilder private func marks(_ grid: ColourGrid, drops: [ColourDrop]) -> some View {
        if let included, !included.isEmpty, included.count <= DropNames.few, !shelving, !picking {
            let few = drops.indices.compactMap { index in selectedRecipe(drops[index]).map { (index, $0) } }.filter { included.contains(drops[$0.0].id) }
            DropNames(centers: few.map { grid.center(of: $0.0) }, cell: grid.cell, sheet: grid.bounds) {
                ForEach(few, id: \.1.id) { index, recipe in
                    Text(verbatim: recipe.name).font(InkFont.item(15)).foregroundStyle(theme.ink).lineLimit(1)
                        .padding(.horizontal, 4).padding(.vertical, 1).contentShape(.rect)
                        // The rings behind it fade out under the words.
                        .background { theme.paper.padding(-2).blur(radius: 5).opacity(0.92) }
                        // A finger goes for the word as much as for the drop it belongs to.
                        .onTapGesture {
                            guard hand == nil, !leaving else { return }
                            touch.point = grid.center(of: index)
                            touch.chosen = index
                            choose(drops)
                        }
                }
            }
            .opacity(1 - lift).environment(\.layoutDirection, .leftToRight)
            .allowsHitTesting(lift == 0 && !leaving).accessibilityHidden(true).transition(.opacity)
        }
        ForEach(drops.indices.filter { circled.contains(drops[$0].id) }, id: \.self) { index in
            HandCircle(color: theme.ink.opacity(0.75), seed: UInt64(index + 1)).frame(width: grid.cell + 15, height: grid.cell + 13)
                .position(grid.center(of: index)).opacity(1 - lift)
                .allowsHitTesting(false).accessibilityHidden(true)
                .transition(reduceMotion ? .opacity : .scale(scale: 1.5).combined(with: .opacity))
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
            if picking, recipe == nil {
                InkCloseButton { picking = false; pickedIDs = [] }
                    .frame(width: 44, height: 44).accessibilityIdentifier("colours.cancel-print")
                Spacer(minLength: 0)
                Button(action: makePrint) {
                    Text(L10n.tr("制作酒单（{0}）", pickedIDs.count)).font(InkFont.item(18)).lineLimit(1).minimumScaleFactor(0.65)
                        .frame(minHeight: 44).contentShape(.rect)
                }
                .disabled(pickedIDs.isEmpty).accessibilityIdentifier("colours.print-selection")
            } else {
                ZStack(alignment: .leading) {
                    // Out of sight under a name, so that it is where it was when the finger lifts.
                    lights.opacity(recipe == nil ? 1 : 0).allowsHitTesting(recipe == nil).accessibilityHidden(recipe != nil)
                    if let recipe {
                        // Shown to somebody who was on their way to these words, it gives them back at once.
                        name(of: recipe).lineLimit(1).minimumScaleFactor(0.6).frame(minHeight: 44).contentShape(.rect)
                            .onTapGesture(perform: calm).allowsHitTesting(isShowing)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let recipe, !isShowing {
                    if glimpse { ColourGlimpse(recipe: recipe) }
                } else if !shelving {
                    // The open shelf has a magnifier and a count of its own.
                    Button(action: actions.find) { Image(systemName: "magnifyingglass").frame(width: 44, height: 44).contentShape(.rect) }
                        .accessibilityLabel(L10n.tr("找酒")).accessibilityIdentifier("colours.search")
                    Button(action: actions.settings) { Image(systemName: "gearshape").frame(width: 44, height: 44).contentShape(.rect) }
                        .accessibilityLabel(L10n.tr("设置")).accessibilityIdentifier("colours.settings")
                }
            }
        }
        .buttonStyle(.plain).font(.system(size: 19)).padding(.top, 4)
    }

    /// Every light the card can be read in, on one line that runs on under the finger. The one that is on is always in sight.
    private var lights: some View {
        ScrollViewReader { line in
            ScrollView(.horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 18) {
                    ForEach(ColourLight.allCases, id: \.self) { word($0).id($0) }
                }
                .padding(.trailing, 22)
            }
            .scrollIndicators(.hidden)
            // Runs out on the paper instead of being cut.
            .mask {
                HStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 26)
                }
            }
            .onChange(of: light, initial: true) { before, now in
                withAnimation(before == now || reduceMotion ? nil : .easeInOut(duration: 0.38)) { line.scrollTo(now, anchor: .center) }
            }
        }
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
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.38)) { light = item }
            shelving = false
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(verbatim: item.title).font(on ? InkFont.display(25) : InkFont.body(18))
                // The open shelf counts for itself. This one only fades, so that the words stay where they are and stay whole to the touch.
                Text(verbatim: String(matches[item]?.count ?? model.swatches.count)).font(InkFont.body(15)).opacity(shelving ? 0 : 1)
            }
            .foregroundStyle(on ? theme.ink : theme.inkSoft)
            .lineLimit(1).fixedSize().frame(minHeight: 44).contentShape(.rect)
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
        private var edition: UUID?, had: Set<String> = [], rows = 0, drops: [ColourDrop] = []

        /// Without a light to say what is `had`, the last one still holds: its drops keep their paint while the others get theirs back.
        func drops(_ model: MenuScreen.Model, had lit: Set<String>?, on grid: ColourGrid) -> [ColourDrop] {
            let had = lit ?? self.had, rows = grid.rows
            if model.edition != edition || had != self.had || rows != self.rows {
                (edition, self.had, self.rows) = (model.edition, had, rows)
                drops = ColourDrop.arranged(model.swatches.map {
                    ColourDrop(id: $0.id, colors: $0.look.colors.map(RGB.init(hex:)), had: had.contains($0.id))
                }, on: grid)
            }
            return drops
        }
    }
}

/// What a hand on the shelf needs to know: how far up it is at this moment, also between two places, and how far it can go.
@MainActor private final class SheetHand {
    var rise = 0.0
    var way: CGFloat = 0
    var held: (rise: Double, down: CGFloat)?
}

/// Lays its content out again for every step of the way, instead of leaving each part to find its own.
private struct Rising<Content: View>: View, Animatable {
    var rise: Double
    let hand: SheetHand
    @ViewBuilder let content: (Double) -> Content

    nonisolated var animatableData: Double {
        get { rise }
        set { rise = newValue }
    }

    var body: some View {
        let _ = hand.rise = rise
        content(rise)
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
