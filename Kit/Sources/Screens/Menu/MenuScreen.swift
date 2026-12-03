import Catalog
import Engine
import Ink
import SwiftUI

/// "酒单" — the home tab: the whole catalog printed like a bar menu, made personal where it can be.
///
/// Top to bottom: the title and today's date; with an empty cabinet, a slim note asking what's at home; one drink drawn
/// large (tonight's pick from the cabinet, which 换一杯 swaps, or today's suggestion before anything can be made); while
/// the cabinet makes fewer than `fewReady` drinks, a slim note on the bottle that would add the most; the drink last
/// logged highly, to make again; collection covers, led by "今晚能调" once the cabinet makes something and the reader's
/// favourites once there are any; then one section per base spirit, each line ticked when it can be made tonight. A new
/// user can browse all of it before saying what they own.
///
/// App wiring:
/// - Build `Model` when the catalog or cabinet changes and keep it (it sorts and groups the whole catalog);
///   don't construct it inline in a parent's `body`. Favourites are passed on their own, so a heart doesn't rebuild it.
/// - `openCollection` pushes an id onto the tab's `NavigationStack` path. The destination builds
///   `MenuCollectionScreen.Model(id:menu:favorites:)` from the same `Model` and favourites; when that returns nil the
///   collection has left the menu, so pop instead of showing an empty page.
/// - Buttons (sharing tonight's menu) go in the navigation bar.
public struct MenuScreen: View {
    public struct Model: Sendable {
        /// Every drink on the menu, summarised for the current cabinet, in menu order.
        public let drinks: [DrinkSummary]
        /// Drinks kept off the menu (alcohol-free ones, `MenuBuilder.Menu.nonAlcoholic`) that a text search still finds.
        let offMenu: [DrinkSummary]
        public let catalog: Catalog
        /// Families that have drinks, in menu order.
        let sections: [SpiritSection]
        /// Collections with enough drinks to be worth a cover, in the region's order (`MenuCollection.all`).
        let shelves: [Shelf]
        /// The menu and the drinks kept off it together, in menu order: what a collection that lists every drink draws on.
        private let everything: [DrinkSummary]
        /// Which slot each drink took on a cover, so the favourites' cover strikes other poses.
        private let poses: [String: Int]
        /// The menu's best-known drinks (`Catalog.famous`), best known first.
        private let famous: [DrinkSummary]
        private let byID: [String: DrinkSummary]
        /// Reads the catalog on the first search and keeps that reading for the next keystroke.
        private let recipeSearch: RecipeSearch
        /// Counts and cached results for this exact menu snapshot.
        let searchBrowse: SearchBrowseIndex

        public init(drinks: [DrinkSummary], offMenu: [DrinkSummary] = [], catalog: Catalog, eastAsia: Bool = Market.isEastAsia,
                    cabinetMatches: [DrinkSummary] = []) {
            let ordered = drinks.sorted(by: Self.menuOrder)
            self.drinks = ordered
            self.offMenu = offMenu.sorted(by: Self.menuOrder)
            self.catalog = catalog
            recipeSearch = RecipeSearch(catalog: catalog)
            searchBrowse = SearchBrowseIndex(drinks: ordered, catalog: catalog, cabinetMatches: cabinetMatches)
            everything = offMenu.isEmpty ? ordered : (ordered + offMenu).sorted(by: Self.menuOrder)
            byID = Dictionary(everything.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let grouped = Dictionary(grouping: ordered) { DrinkFamily.of($0.recipe, in: catalog) }
            sections = DrinkFamily.allCases.compactMap { family in grouped[family].map { SpiritSection(family: family, drinks: $0) } }
            (shelves, poses) = Self.shelves(from: ordered, everything: everything, catalog: catalog, eastAsia: eastAsia)
            famous = ordered.filter { Catalog.famousRank(of: $0.recipe.cocktailID) != nil }.sorted { MenuBuilder.familiarFirst($0.recipe, $1.recipe) }
        }

        /// The drink to suggest when the cabinet can't make one yet: a classic most people order by name, a different one
        /// each day.
        public func dailyPick(on date: Date) -> DrinkSummary? {
            let pool = famous.isEmpty ? drinks : famous
            return pool.isEmpty ? nil : pool[MenuBuilder.dayNumber(of: date) % pool.count]
        }

        /// The reader's favourites (recipe ids; a favourite version stands for its drink) as a shelf of every one of them,
        /// alcohol-free drinks off the menu too, or nil while there are none.
        func favoritesShelf(_ favorites: Set<String>) -> Shelf? {
            let cocktails = Set(favorites.compactMap { catalog.recipe($0)?.cocktailID })
            guard !cocktails.isEmpty else { return nil }
            let collection = MenuCollection.favorites(cocktails)
            let members = everything.filter { collection.contains($0, in: catalog) }
            guard !members.isEmpty else { return nil }
            return Shelf(collection: collection, drinks: members, cover: Self.cover(from: members, avoiding: poses))
        }

        /// `query` is already trimmed. A mood ("酸甜", "有气泡") or an occasion ("夏天", "Date night") means that mood or
        /// occasion rather than the literal text, also among other words ("夏天 金酒", "fizzy gin"), unless the whole query
        /// is what a drink or an ingredient is called ("Gingembre frais"). A base spirit ("金酒") lists its section first,
        /// then every other drink that uses it. Anything else is a text search (several words find drinks with all of
        /// them, see `RecipeSearch`). A text search alone also finds drinks kept off the menu, and says why a line matched
        /// when the line doesn't show it.
        func search(_ query: String, candidates: [DrinkSummary]? = nil) -> (drinks: [DrinkSummary], hints: [String: SearchHint]) {
            let listed = candidates ?? drinks
            let offMenu = candidates == nil ? self.offMenu : []
            let byID = candidates.map { Dictionary($0.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }) } ?? self.byID
            let whole = L10n.searchKey(query)
            var rest = whole
            var meant: [(DrinkSummary) -> Bool] = []
            for meaning in Self.meanings where Self.take(meaning.word, from: &rest) { meant.append(meaning.keeps) }
            var text = Substring(rest)
            while let first = text.first, RecipeSearch.separates(first) { text.removeFirst() }
            while let last = text.last, RecipeSearch.separates(last) { text.removeLast() }
            if !meant.isEmpty, !text.isEmpty, recipeSearch.names(whole, among: (listed + offMenu).map(\.recipe)) {
                (meant, text) = ([], Substring(whole))
            }
            let pool = meant.reduce(listed) { pool, keeps in pool.filter(keeps) }
            guard !text.isEmpty else { return (pool, [:]) }
            let search = recipeSearch.search(String(text), in: (meant.isEmpty ? pool + offMenu : pool).map(\.recipe))
            var found = search.recipes.compactMap { byID[$0.id] }
            if let section = sections.first(where: { L10n.searchKey($0.family.name) == text }) {
                let kept = Set(pool.map(\.id))
                let sectionDrinks = candidates?.filter { DrinkFamily.of($0.recipe, in: catalog) == section.family } ?? section.drinks
                let based = sectionDrinks.filter { kept.contains($0.id) }
                let ids = Set(based.map(\.id))
                found = based + found.filter { !ids.contains($0.id) }
            }
            let hints = found.compactMap { drink in hint(for: search, in: drink.recipe).map { (drink.id, $0) } }
            return (found, Dictionary(hints, uniquingKeysWith: { first, _ in first }))
        }

        /// Moods and occasions by the words that name them, longest first.
        private static var meanings: [(word: String, keeps: (DrinkSummary) -> Bool)] {
            let moods = Mood.allCases.map { mood in
                (word: L10n.searchKey(mood.name), keeps: { (drink: DrinkSummary) in mood.matches(drink.recipe, strength: drink.strength) })
            }
            let occasions = Occasion.allCases.map { occasion in
                (word: L10n.searchKey(occasion.name), keeps: { (drink: DrinkSummary) in drink.recipe.occasions.contains(occasion) })
            }
            return (moods + occasions).sorted { $0.word.count > $1.word.count }
        }

        /// Takes `word` out of `text` where it stands on its own: between separators or at either end. A name written in
        /// characters, without spaces, may also run into the rest at the start or the end ("夏天金酒").
        static func take(_ word: String, from text: inout String) -> Bool {
            let written = word.count > 1 && !word.contains { $0.isASCII && $0.isLetter }
            for range in text.ranges(of: word) {
                let atStart = range.lowerBound == text.startIndex, atEnd = range.upperBound == text.endIndex
                let opens = atStart || RecipeSearch.separates(text[text.index(before: range.lowerBound)])
                let closes = atEnd || RecipeSearch.separates(text[range.upperBound])
                guard (opens && closes) || (written && (atStart || atEnd)) else { continue }
                text.replaceSubrange(range, with: " ")
                return true
            }
            return false
        }

        /// Why `recipe` matched the search, when its printed line (name and essentials) doesn't show it: a word found
        /// only among the optional ingredients, or only in the tagline.
        private func hint(for search: RecipeSearch.Found, in recipe: Recipe) -> SearchHint? {
            let shown = [recipe.name, recipe.nameEn].map(L10n.searchKey)
            var optional: [String] = [], tagline = false
            for term in search.terms where !shown.contains(where: { $0.contains(term) }) {
                let hits = recipe.items.filter { search.mentions($0.ingredient, term) }
                if hits.contains(where: { !$0.optional }) { continue }
                if hits.isEmpty {
                    tagline = tagline || L10n.searchKey(recipe.tagline).contains(term)
                } else {
                    optional += hits.map { catalog[$0.ingredient]?.name ?? $0.ingredient.rawValue }.filter { !optional.contains($0) }
                }
            }
            if !optional.isEmpty { return .optional(optional) }
            return tagline ? .tagline : nil
        }

        /// Makeable first, then one short, then the rest; within each, the drinks people know by name first, then easier
        /// ones (`MenuBuilder.familiarFirst`).
        static func menuOrder(_ a: DrinkSummary, _ b: DrinkSummary) -> Bool {
            let (ra, rb) = (rank(a), rank(b))
            if ra != rb { return ra < rb }
            return MenuBuilder.familiarFirst(a.recipe, b.recipe)
        }

        private static func rank(_ drink: DrinkSummary) -> Int { min(drink.neededCount, 2) }

        /// Each collection keeps its first `MenuCollection.limit` members in menu order: what you can make comes first.
        /// One that lists every drink keeps them all, off the menu too. Also returns the slot each drink took on a cover.
        private static func shelves(from ordered: [DrinkSummary], everything: [DrinkSummary], catalog: Catalog,
                                    eastAsia: Bool) -> ([Shelf], [String: Int]) {
            var poses: [String: Int] = [:]
            let shelves = MenuCollection.all(eastAsia: eastAsia).compactMap { collection -> Shelf? in
                let members = collection.listsEveryDrink ? everything.filter { collection.contains($0, in: catalog) }
                    : Array(ordered.filter { collection.contains($0, in: catalog) }.prefix(MenuCollection.limit))
                guard members.count >= MenuCollection.minimumCount else { return nil }
                let cover = cover(from: members, avoiding: poses)
                for (slot, drink) in cover.enumerated() { poses[drink.id] = slot }
                return Shelf(collection: collection, drinks: members, cover: cover)
            }
            return (shelves, poses)
        }

        /// Three drinks for a cover, front first. The most colourful stands in front; drinks earlier covers used come last,
        /// different glasses beat three highballs, and a drink that has to appear again never strikes the same pose.
        /// `poses` maps a drink id to its slot on an earlier cover.
        static func cover(from drinks: [DrinkSummary], avoiding poses: [String: Int]) -> [DrinkSummary] {
            let fresh = drinks.filter { poses[$0.id] == nil }
            let pool = fresh + drinks.filter { poses[$0.id] != nil }
            guard let front = (fresh.isEmpty ? drinks : fresh).max(by: { chroma($0) < chroma($1) }) else { return [] }
            var picks = [front]
            var glasses: Set<Glassware> = [front.recipe.glass]
            for drink in pool where picks.count < 3 && glasses.insert(drink.recipe.glass).inserted { picks.append(drink) }
            for drink in pool where picks.count < 3 && !picks.contains(drink) { picks.append(drink) }
            if picks.count == 3, poses[picks[1].id] == 1 || poses[picks[2].id] == 2 { picks.swapAt(1, 2) }
            return picks
        }

        /// How colourful a drink's liquid is (spread between channels). Lightness is ignored, so pale drinks don't win.
        private static func chroma(_ drink: DrinkSummary) -> Double {
            drink.recipe.look.colors.map { hex in
                let c = RGB(hex: hex)
                return max(c.r, c.g, c.b) - min(c.r, c.g, c.b)
            }.max() ?? 0
        }
    }

    struct SpiritSection: Sendable {
        let family: DrinkFamily
        let drinks: [DrinkSummary]
    }

    struct Shelf: Sendable {
        let collection: MenuCollection
        let drinks: [DrinkSummary]
        /// Front, back-left, back-right.
        let cover: [DrinkSummary]
    }

    /// What the user's own cabinet adds to the menu.
    public struct Tonight: Sendable {
        public var date: Date
        /// Makeable now, tonight's pick first (`MenuBuilder.Menu.ready`).
        public var ready: [DrinkSummary]
        /// Missing exactly one thing.
        public var almost: [DrinkSummary]
        public var cabinetIsEmpty: Bool
        /// The best bottle to buy that isn't on the shopping list yet (`NextBottleAdvisor`).
        public var nextBottle: BottleSuggestion?

        public init(date: Date, ready: [DrinkSummary], almost: [DrinkSummary], cabinetIsEmpty: Bool, nextBottle: BottleSuggestion? = nil) {
            self.date = date
            self.ready = ready
            self.almost = almost
            self.cabinetIsEmpty = cabinetIsEmpty
            self.nextBottle = nextBottle
        }
    }

    public struct Actions {
        public var open: (Recipe) -> Void
        /// Push the collection's page; build it with `MenuCollectionScreen.Model(id:menu:)`.
        public var openCollection: (MenuCollection.ID) -> Void
        /// Push 今晚能调 (`TonightScreen`).
        public var openTonight: () -> Void
        /// Go and record what's at home.
        public var setUpCabinet: () -> Void
        public var replay: () -> Void
        /// Push 下一瓶买什么 (`NextBottleScreen`).
        public var openNextBottle: () -> Void

        public init(open: @escaping (Recipe) -> Void, openCollection: @escaping (MenuCollection.ID) -> Void,
                    openTonight: @escaping () -> Void, setUpCabinet: @escaping () -> Void, replay: @escaping () -> Void = {},
                    openNextBottle: @escaping () -> Void = {}) {
            self.open = open
            self.openCollection = openCollection
            self.openTonight = openTonight
            self.setUpCabinet = setUpCabinet
            self.replay = replay
            self.openNextBottle = openNextBottle
        }
    }

    let model: Model
    let tonight: Tonight
    let actions: Actions
    /// Recipe ids the reader hearted; their cover comes after the cabinet's own.
    let favorites: Set<String>
    /// The drink last logged with four stars or more, as it was made then; `Actions.replay` makes it again.
    let lastLiked: DrinkSummary?
    let lockedCollections: Set<MenuCollection.ID>
    @State private var family: DrinkFamily?
    /// Stable cover identity keeps the horizontal browsing position when returning from a collection.
    @State private var collectionPosition: String?
    @State private var hasMoreCollections = false
    @Environment(\.layoutDirection) private var collectionDirection
    /// Where the spirit picker sits when it isn't pinned, in the column's coordinates.
    @State private var pickerRest = CGFloat.infinity
    @State private var scrollPosition = ScrollPosition()
    @State private var pickerPinned = false
    /// The drink 换一杯 put on the card instead of tonight's pick; nil until the reader asks.
    @State private var swapped: String?
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStaticRender

    /// `family` only seeds the first selection (useful for previews); after that the screen owns it.
    public init(model: Model, tonight: Tonight, actions: Actions, family: DrinkFamily? = nil, favorites: Set<String> = [],
                lastLiked: DrinkSummary? = nil, lockedCollections: Set<MenuCollection.ID> = []) {
        self.model = model
        self.tonight = tonight
        self.actions = actions
        self.favorites = favorites
        self.lastLiked = lastLiked
        self.lockedCollections = lockedCollections
        _family = State(initialValue: family)
    }

    /// Below this many drinks the menu points at the next bottle: the cabinet is still getting started.
    static let fewReady = 5

    private nonisolated static let column = "menu-column"

    /// The selection, ignoring one that no longer has drinks after the catalog or cabinet changed.
    private var active: DrinkFamily? {
        model.sections.contains { $0.family == family } ? family : nil
    }

    /// Tonight's drink: the one 换一杯 last chose while the cabinet still makes it, otherwise tonight's pick.
    private var featured: DrinkSummary? {
        tonight.ready.first { $0.id == swapped } ?? tonight.ready.first
    }

    public var body: some View {
        InkScroll {
            MenuColumn {
                TabPageHeader(L10n.tr("配方")) { Text(Self.dateLine(tonight.date)) }
                if tonight.cabinetIsEmpty {
                    CabinetInvite(action: actions.setUpCabinet).padding(.top, 18)
                }
                featuredCard.padding(.top, 18)
                if !tonight.cabinetIsEmpty, tonight.ready.count < Self.fewReady,
                   let next = tonight.nextBottle, let ingredient = model.catalog[next.ingredient] {
                    NextBottleInvite(suggestion: next, ingredient: ingredient, action: actions.openNextBottle)
                        .padding(.top, 20)
                }
                if let lastLiked {
                    MenuSectionHeader(L10n.tr("再调上次喜欢的"), english: "Make it again")
                        .padding(.top, 30)
                        .padding(.bottom, MenuLines.headingGap)
                    Button(action: actions.replay) { MenuLine(drink: lastLiked, catalog: model.catalog) }
                        .buttonStyle(.plain)
                        .accessibilityHint(L10n.tr("照上次再调"))
                        .accessibilityIdentifier("replay-last-liked")
                }
                browse
                Color.clear.frame(height: 40)
            }
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 22)
            .coordinateSpace(.named(Self.column))
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: Bool.self) { [rest = pickerRest] geometry in
            geometry.contentOffset.y + geometry.contentInsets.top >= rest - 0.5
        } action: { _, pinned in pickerPinned = pinned }
        .background(PaperBackground())
        .sensoryFeedback(.selection, trigger: swapped)
    }

    /// Tonight's drink from the cabinet, which 换一杯 swaps for the next one it makes; before it makes any, the day's
    /// suggestion.
    @ViewBuilder private var featuredCard: some View {
        if let drink = featured {
            // The frame keeps tonight's line while drinks change in it.
            FeaturedDrinkCard(drink: drink, label: L10n.tr("今晚这一杯"), frameSeed: InkRandom.hash(tonight.ready[0].id),
                              pours: swapped != nil, swap: tonight.ready.count > 1 ? { swap(from: drink) } : nil) {
                actions.open(drink.recipe)
            }
        } else if let pick = model.dailyPick(on: tonight.date) {
            FeaturedDrinkCard(drink: pick, label: L10n.tr("今天推荐"), frameSeed: InkRandom.hash(pick.id)) { actions.open(pick.recipe) }
        }
    }

    /// The next drink the cabinet makes, in tonight's order, back to the first after the last.
    private func swap(from drink: DrinkSummary) {
        let ready = tonight.ready
        let next = ready[((ready.firstIndex { $0.id == drink.id } ?? 0) + 1) % ready.count]
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { swapped = next.id }
    }

    /// "Sun, Oct 11 · Good evening", the date in the reader's own order and words.
    static func dateLine(_ date: Date) -> String {
        let greeting = switch Calendar.current.component(.hour, from: date) {
        case 5..<11: L10n.tr("早上好")
        case 11..<14: L10n.tr("中午好")
        case 14..<18: L10n.tr("下午好")
        case 18..<23: L10n.tr("晚上好")
        default: L10n.tr("夜深了，少喝一点")
        }
        return L10n.date(date, template: "EEEMMMd") + " · " + greeting
    }

    // MARK: Browse

    @ViewBuilder private var browse: some View {
        shelfRow
            .padding(.top, 24)
            .padding(.horizontal, -22)
        // Cache the picker's natural position; it remains usable when this lazy spacer is off screen.
        Color.clear
            .frame(height: 0)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.column)).minY } action: { pickerRest = $0 }
            .padding(.top, 24)
        Section {
            ForEach(model.sections.filter { active == nil || active == $0.family }, id: \.family) { section in
                FamilyHeader(family: section.family)
                    // Only the first heading sits under the picker; later groups keep their existing spacing.
                    .padding(.top, section.family == (active ?? model.sections.first?.family) ? 26 : 30)
                    .padding(.bottom, MenuLines.headingGap)
                MenuLines(drinks: section.drinks, catalog: model.catalog, open: actions.open)
            }
        } header: {
            // One section leaves nothing to choose between.
            if model.sections.count > 1 { familyPicker }
        }
    }

    /// The cabinet's own cover comes first: what it makes tonight, or failing that, what's one bottle away. The reader's
    /// favourites follow, then every collection in the same scrollable row.
    private var shelfRow: some View {
        InkScroll(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
                let own = tonight.ready.isEmpty ? tonight.almost : tonight.ready
                if !own.isEmpty {
                    // Ready tonight counts what needs no swap, as the page it opens does; drinks that all need one still count.
                    let exact = tonight.ready.count { !$0.usesSubstitute }
                    CollectionCover(title: tonight.ready.isEmpty ? L10n.tr("只差一样") : L10n.tr("今晚能调"), count: exact > 0 ? exact : own.count,
                                    wash: Self.ownWash, cover: Array(own.prefix(3)), seed: 7, isOwn: true, action: actions.openTonight)
                        .id("tonight")
                        .accessibilityIdentifier("collection.tonight")
                }
                ForEach([model.favoritesShelf(favorites)].compactMap { $0 } + model.shelves, id: \.collection.id) { shelf in
                    CollectionCover(title: shelf.collection.title, count: shelf.drinks.count, wash: shelf.collection.wash,
                                    cover: shelf.cover, seed: InkRandom.hash(shelf.collection.id), locked: lockedCollections.contains(shelf.collection.id)) {
                        actions.openCollection(shelf.collection.id)
                    }
                    .id(shelf.collection.id)
                    .accessibilityIdentifier("collection.\(shelf.collection.id)")
                }
            }
            .scrollTargetLayout()
            // Gallery flattens scroll views, so it needs the same inset as the live scroll content.
            .padding(.horizontal, isStaticRender ? 22 : 0)
        }
        .contentMargins(.horizontal, 22, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollPosition(id: $collectionPosition, anchor: .leading)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentSize.width - geometry.visibleRect.maxX > 1
        } action: { _, more in
            hasMoreCollections = more
        }
        .overlay(alignment: .trailing) {
            // A slight ink shade on the same paper, only while more covers remain offscreen.
            // UnitPoint is geometric, so mirror the gradient as well as its alignment in RTL.
            LinearGradient(colors: [.clear, theme.ink.opacity(0.045)],
                           startPoint: collectionDirection == .rightToLeft ? .trailing : .leading,
                           endPoint: collectionDirection == .rightToLeft ? .leading : .trailing)
                .frame(width: 18)
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                           .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .opacity(hasMoreCollections && !isStaticRender ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.tr("专题"))
        .accessibilityIdentifier("collections.shelf")
    }

    /// Vermilion, like the ticks the cover stands for.
    private static let ownWash = "#D2452F"

    /// Like the moods on 今晚能调: nothing circled until the reader picks a spirit, and picking it again clears it.
    /// The list swaps without animation; only the pen circle draws itself. Once pinned, a faint rule marks its lower edge.
    private var familyPicker: some View {
        CircleChoiceRow(model.sections.map(\.family), selected: active, name: \.name, verticalPadding: 4, pick: selectFamily)
            .padding(.bottom, 6)
            .padding(.horizontal, -22)
            .background(PaperBackground())
            .overlay(alignment: .bottom) {
                // The overlay already uses the menu column's 22 pt inset, just like the section rules below.
                if pickerPinned { HandRule(seed: 61, color: theme.inkFaint) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L10n.tr("按基酒筛选"))
    }

    private func selectFamily(_ selection: DrinkFamily?) {
        // Capture the old scroll state before filtering can shorten the content and clamp its offset.
        let listOffset = pickerPinned && pickerRest.isFinite ? pickerRest : nil
        family = selection
        // ScrollPosition uses the content's coordinates and applies the safe-area inset itself.
        if let listOffset { scrollPosition.scrollTo(y: listOffset) }
    }
}

// MARK: - Pieces

/// A base spirit's heading. Its little bottle stands on the right end of the rule, flush with the strengths below;
/// at accessibility text sizes the heading needs that room, so the bottle steps out.
struct FamilyHeader: View {
    let family: DrinkFamily
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        MenuSectionHeader(family.name, english: family.english)
            .overlay(alignment: .bottomTrailing) {
                if !typeSize.isAccessibilitySize {
                    BottleIllustration(vessel: family.doodle.vessel, color: family.doodle.color, seed: InkRandom.hash(family.rawValue))
                        .frame(width: 24, height: 40)
                        // Bottles are drawn centred, their bodies about 6 pt inside the frame: this puts the body's
                        // right side on the page margin, flush with the strengths below.
                        .offset(x: layoutDirection == .rightToLeft ? -6 : 6)
                        .padding(.bottom, 2)
                }
            }
    }
}

/// A cover: a few drinks standing together on a watercolour wash, then the title and how many.
/// The cabinet's own cover writes its title in vermilion.
struct CollectionCover: View {
    let title: String
    let count: Int
    let wash: String
    /// Front, back-left, back-right.
    let cover: [DrinkSummary]
    let seed: UInt64
    var isOwn = false
    var locked = false
    let action: () -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.inkZoom) private var zoom
    @State private var sourceID = "collection-cover-" + UUID().uuidString
    /// Grows with the title's text size.
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 108

    var body: some View {
        Button { zoom.from(sourceID) { action() } } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .leading) {
                    ColorWash(hex: wash, seed: seed)
                        .frame(width: 100, height: 92)
                        .offset(x: 2, y: 8)
                    // Flush left, so the glasses start on the same line as the title under them.
                    MenuDrinkStack(cover.map(\.recipe), flushLeading: true)
                }
                .frame(width: 108, height: 112, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(InkFont.item(16))
                        .foregroundStyle(isOwn ? theme.accent : theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    HStack(spacing: 5) {
                        CountText("{0} 杯", count: count)
                        if locked { Image(systemName: "lock").font(.system(size: 10)).accessibilityHidden(true) }
                    }.font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
                }
            }
            .frame(width: width, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.count("{1}，{0} 杯", count, title))
        .accessibilityHint(locked ? L10n.tr("买断后解锁") : "")
        .inkZoomSource(sourceID)
        .accessibilityAddTraits(.isButton)
    }
}

/// The hero of the menu: one drink drawn large inside a sketched frame, the only frame on the page. At accessibility
/// text sizes the drawing steps up above the words, which then have the whole width.
struct FeaturedDrinkCard: View {
    let drink: DrinkSummary
    /// "今晚这一杯" for a drink the cabinet makes, "今天推荐" otherwise.
    let label: String
    /// Keeps the frame's line when another drink takes the card.
    let frameSeed: UInt64
    /// Pours the drink in rather than showing it poured: for a drink 换一杯 just brought.
    var pours = false
    /// 换一杯: puts another drink on the card. Nil when there is no other to offer.
    var swap: (() -> Void)?
    let open: () -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.inkZoom) private var zoom
    @State private var sourceID = "featured-drink-" + UUID().uuidString
    /// The ↻ grows with the label beside it.
    @ScaledMetric(relativeTo: .caption) private var swapSize: CGFloat = 15

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .center, spacing: 16))
        layout {
            // The leaving drink fades out while the new one fades in over it and pours.
            ZStack {
                Group {
                    if pours { PouringDrink(drink.recipe) } else { DrinkIllustration(drink.recipe) }
                }
                .id(drink.id)
                .transition(.opacity)
            }
            .frame(width: stacked ? 80 : 112, height: stacked ? 112 : 156)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(label)
                        .font(InkFont.caption(13))
                        .foregroundStyle(theme.accent)
                    Spacer(minLength: 0)
                    if let swap {
                        Button(action: swap) {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: swapSize, weight: .regular))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(theme.inkSoft)
                        // A 44 pt target that leaves the line its own height.
                        .padding(14)
                        .contentShape(.rect)
                        .padding(-14)
                    }
                }
                ZStack(alignment: .topLeading) {
                    words.id(drink.id).transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .background(HandFrame(seed: frameSeed, color: theme.ink.opacity(0.85)))
        .contentShape(.rect)
        .inkZoomSource(sourceID)
        .onTapGesture { zoom.from(sourceID) { open() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("{0}：{1}。{2}", label, drink.recipe.name, drink.recipe.tagline))
        .accessibilityHint(L10n.tr("看配方"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default) { zoom.from(sourceID) { open() } }
        .accessibilityActions {
            if let swap { Button(L10n.tr("换一杯"), action: swap) }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(drink.recipe.name)
                .font(InkFont.title(26))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            OriginalName(drink.recipe.name, original: drink.recipe.nameEn)
                .font(InkFont.english(17))
                .foregroundStyle(theme.inkSoft)
            Text(drink.recipe.tagline)
                .font(InkFont.body(15))
                .foregroundStyle(theme.ink.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            // One run of text, so the arrow wraps with the last word.
            Text("\(Text(L10n.tr("看配方"))) \(Image(systemName: "arrow.forward"))")
                .font(InkFont.item(16))
                .foregroundStyle(theme.ink)
                .padding(.top, 6)
        }
    }
}

/// While the cabinet is empty: one line asking what's at home, slim enough to leave the menu in view.
struct CabinetInvite: View {
    let action: () -> Void

    var body: some View {
        MenuNote(title: L10n.tr("家里有哪些酒？"), detail: L10n.tr("选好酒柜，看看今晚能调什么。"), hint: L10n.tr("整理我的酒柜"),
                 action: action) {
            HStack(alignment: .bottom, spacing: 2) {
                BottleIllustration(vessel: .tallBottle, color: "#DCE8E4", seed: 1).frame(width: 20, height: 40)
                BottleIllustration(vessel: .squareBottle, color: "#C7843A", seed: 2).frame(width: 24, height: 44)
                BottleIllustration(vessel: .fruit, color: "#C5D86D", seed: 3).frame(width: 18, height: 26)
            }
        }
    }
}

/// While the cabinet makes only a few drinks: the bottle that would add the most, and what it opens up.
/// The whole note leads to 下一瓶买什么.
struct NextBottleInvite: View {
    let suggestion: BottleSuggestion
    let ingredient: Ingredient
    let action: () -> Void

    /// "尼格罗尼、美国佬、花花公子…": the ellipsis ends the list rather than standing in it.
    private var drinks: String {
        let names = suggestion.unlocks.prefix(3).map(\.name).joined(separator: L10n.listSeparator)
        return suggestion.unlocks.count > 3 ? names + "…" : names
    }

    var body: some View {
        MenuNote(title: L10n.count("买{1}，能多调 {0} 杯", suggestion.unlocks.count, ingredient.name), detail: drinks,
                 hint: L10n.tr("看看还有哪些值得买"), action: action) {
            BottleIllustration(ingredient).frame(width: 28, height: 46)
        }
    }
}

/// A slim note on the menu that leads somewhere: a small drawing, a line, a smaller line under it and an arrow, between
/// two faint rules, so the featured card keeps the page's only frame. One button for VoiceOver. At accessibility text
/// sizes the drawing steps out and the words take its room.
struct MenuNote<Art: View>: View {
    let title: String
    let detail: String
    let hint: String
    let action: () -> Void
    @ViewBuilder let art: Art
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HandRule(seed: 52, color: theme.inkFaint)
                HStack(alignment: .center, spacing: 14) {
                    if !typeSize.isAccessibilitySize { art.accessibilityHidden(true) }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: title)
                            .font(InkFont.headline(18))
                            .monospacedDigit()
                            .foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: detail)
                            .font(InkFont.body(14.5))
                            .foregroundStyle(theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.forward")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(theme.ink)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 14)
                HandRule(seed: 53, color: theme.inkFaint)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(hint)
    }
}
