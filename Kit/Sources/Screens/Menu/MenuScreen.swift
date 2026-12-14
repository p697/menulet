import Catalog
import Engine
import Ink
import SwiftUI

/// The illustrated front page. At home the first pick always comes from the cabinet.
/// Before setup, a rotating set of illustrated classics lets the reader watch or mix straight away.
/// Build the model once per catalog or cabinet change. Favorites and recent menus can change separately.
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
        private let illustrated: [DrinkSummary]
        /// A family is on the front menu even if its preferred recipe is a private variation.
        /// The index contains only bundled cocktail IDs, never a user's own recipe or its text.
        let albumFamilies: Set<String>
        /// Presentation order only. The pantry, shopping suggestions and widget retain
        /// the engine's ordering and exact set of results.
        let readyPages: [Int]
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
            illustrated = CoastArt.portraitEdition.compactMap { [byID] in byID[$0] }
            readyPages = Self.pageOrder(cabinetMatches, on: .now)
            var listed = Set<String>()
            let grouped = Dictionary(grouping: ordered) { drink in
                let id = drink.recipe.cocktailID
                if Catalog.shared.recipe(id) != nil { listed.insert(id) }
                return DrinkFamily.of(drink.recipe, in: catalog)
            }
            albumFamilies = listed
            sections = DrinkFamily.allCases.compactMap { family in grouped[family].map { SpiritSection(family: family, drinks: $0) } }
            (shelves, poses) = Self.shelves(from: ordered, everything: everything, catalog: catalog, eastAsia: eastAsia)
            famous = ordered.filter { Catalog.famousRank(of: $0.recipe.cocktailID) != nil }.sorted { MenuBuilder.familiarFirst($0.recipe, $1.recipe) }
        }

        /// One pass over the ready prefix of ready + almost, once per menu rebuild.
        /// Keep exact matches ahead of substitutes. Whenever today's original pick
        /// has no portrait in the leading group, rotate among those that do.
        static func pageOrder(_ matches: [DrinkSummary], on date: Date) -> [Int] {
            var groups = [[Int]](repeating: [], count: 4)
            for (index, drink) in matches.enumerated() {
                guard drink.canMake else { break }
                let group = (drink.usesSubstitute ? 2 : 0) + (FolioDrink.isInEdition(drink.recipe) ? 0 : 1)
                groups[group].append(index)
            }
            if let first = groups.firstIndex(where: { !$0.isEmpty }), groups[first].first != 0 {
                groups[first] = MenuBuilder.featuring(groups[first], on: date)
            }
            return groups.flatMap { $0 }
        }

        /// The drink to suggest when the cabinet can't make one yet: a classic most people order by name, a different one
        /// each day.
        public func dailyPick(on date: Date) -> DrinkSummary? {
            let pool = famous.isEmpty ? drinks : famous
            return pool.isEmpty ? nil : pool[MenuBuilder.dayNumber(of: date) % pool.count]
        }

        /// At most twelve plates plus a classic from the wider catalog. Only featured drinks
        /// actually present on this menu get a place in the carousel.
        func frontPage(on date: Date) -> [DrinkSummary] {
            guard !illustrated.isEmpty else { return dailyPick(on: date).map { [$0] } ?? [] }
            let offset = MenuBuilder.dayNumber(of: date) % illustrated.count
            var spread = (0..<min(12, illustrated.count)).map { illustrated[(offset + $0) % illustrated.count] }
            if let daily = dailyPick(on: date), !spread.contains(where: { $0.id == daily.id }) { spread.append(daily) }
            return spread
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
        public var pantry: Pantry

        public init(date: Date, ready: [DrinkSummary], almost: [DrinkSummary], cabinetIsEmpty: Bool,
                    nextBottle: BottleSuggestion? = nil, pantry: Pantry = Pantry()) {
            self.date = date
            self.ready = ready
            self.almost = almost
            self.cabinetIsEmpty = cabinetIsEmpty
            self.nextBottle = nextBottle
            self.pantry = pantry
        }
    }

    public enum Visit {
        /// Hand control to the app after the album closes.
        case leave(@MainActor () -> Void)
        /// A postcard opens over the current spread and returns to it.
        case read(AnyView)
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
        public var toggleFavorite: ((Recipe) -> Void)?
        public var openMenus: (() -> Void)?
        public var openMenu: ((DrinkMenu) -> Void)?
        public var follow: ((Recipe) -> Void)?
        public var makeHouseAlbum: (@MainActor () -> HouseAlbum)?
        public var visitHouse: (@MainActor (HouseAlbum.Route) -> Visit)?
        public var invitation: CoastLetter?

        public init(open: @escaping (Recipe) -> Void, openCollection: @escaping (MenuCollection.ID) -> Void,
                    openTonight: @escaping () -> Void, setUpCabinet: @escaping () -> Void, replay: @escaping () -> Void = {},
                    openNextBottle: @escaping () -> Void = {}, toggleFavorite: ((Recipe) -> Void)? = nil,
                    openMenus: (() -> Void)? = nil, openMenu: ((DrinkMenu) -> Void)? = nil, follow: ((Recipe) -> Void)? = nil,
                    makeHouseAlbum: (@MainActor () -> HouseAlbum)? = nil, visitHouse: (@MainActor (HouseAlbum.Route) -> Visit)? = nil,
                    invitation: CoastLetter? = nil) {
            self.open = open
            self.openCollection = openCollection
            self.openTonight = openTonight
            self.setUpCabinet = setUpCabinet
            self.replay = replay
            self.openNextBottle = openNextBottle
            self.toggleFavorite = toggleFavorite
            self.openMenus = openMenus
            self.openMenu = openMenu
            self.follow = follow
            self.makeHouseAlbum = makeHouseAlbum
            self.visitHouse = visitHouse
            self.invitation = invitation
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
    /// A small snapshot, already in the library's pin/recency order.
    let menus: [DrinkMenu]
    @State private var family: DrinkFamily?
    /// Stable cover identity keeps the horizontal browsing position when returning from a collection.
    @State private var collectionPosition: String?
    @State private var hasMoreCollections = false
    @Environment(\.layoutDirection) private var collectionDirection
    /// Where the spirit picker sits when it isn't pinned, in the column's coordinates.
    @State private var pickerRest = CGFloat.infinity
    @State private var scrollPosition = ScrollPosition()
    @State private var pickerPinned = false
    @State private var selectedIndex = 0
    @State private var selectedID: String?
    private enum Volume: Identifiable {
        case edition(DrinkAlbum)
        case personal(HouseAlbum)
        var id: Int { if case .edition = self { 0 } else { 1 } }
    }

    @State private var album: Volume?
    private struct Insert: Identifiable {
        let id = UUID()
        let page: AnyView
    }

    @State private var insert: Insert?
    @State private var afterAlbum: (@MainActor () -> Void)?
    @Environment(\.practicedCocktails) private var practiced
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isStaticRender) private var isStaticRender

    /// `family` only seeds the first selection (useful for previews); after that the screen owns it.
    public init(model: Model, tonight: Tonight, actions: Actions, family: DrinkFamily? = nil, favorites: Set<String> = [],
                lastLiked: DrinkSummary? = nil, lockedCollections: Set<MenuCollection.ID> = [], menus: [DrinkMenu] = []) {
        self.model = model
        self.tonight = tonight
        self.actions = actions
        self.favorites = favorites
        self.lastLiked = lastLiked
        self.lockedCollections = lockedCollections
        self.menus = Array(menus.prefix(5))
        _family = State(initialValue: family)
    }

    /// Below this many drinks the menu points at the next bottle: the cabinet is still getting started.
    static let fewReady = 5

    private nonisolated static let column = "menu-column"

    /// The selection, ignoring one that no longer has drinks after the catalog or cabinet changed.
    private var active: DrinkFamily? {
        model.sections.contains { $0.family == family } ? family : nil
    }

    public var body: some View {
        InkScroll {
            MenuColumn {
                TabPageHeader(L10n.tr("配方")) {
                    FolioRule().padding(.top, 5)
                }
                featuredCard
                if actions.visitHouse != nil, let make = actions.makeHouseAlbum {
                    HouseNote(letter: actions.invitation) {
                        if let letter = actions.invitation { openFromAlbum(.invite(letter)) }
                        else { album = .personal(make()) }
                    }
                    .padding(.top, 16)
                }
                if tonight.cabinetIsEmpty {
                    CabinetInvite(action: actions.setUpCabinet).padding(.top, actions.visitHouse == nil ? 16 : 0)
                }
                if !tonight.cabinetIsEmpty, tonight.ready.count < Self.fewReady,
                   let next = tonight.nextBottle, let ingredient = model.catalog[next.ingredient] {
                    NextBottleInvite(suggestion: next, ingredient: ingredient, action: actions.openNextBottle)
                        .padding(.top, actions.visitHouse == nil ? 20 : 0)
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
                if !tonight.ready.isEmpty { collections }
                if let open = actions.openMenu, let seeAll = actions.openMenus, !menus.isEmpty {
                    HomeMenuRack(menus: menus, open: open, seeAll: seeAll)
                        .padding(.top, 20)
                }
                if tonight.ready.isEmpty { collections }
                browse
                Color.clear.frame(height: 40)
            }
            .fixedSize(horizontal: false, vertical: isStaticRender)
            .frame(minWidth: 0, maxWidth: 900, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .top)
            .padding(.horizontal, 22)
            .coordinateSpace(.named(Self.column))
        }
        .scrollPosition($scrollPosition)
        .onScrollGeometryChange(for: Bool.self) { [rest = pickerRest] geometry in
            geometry.contentOffset.y + geometry.contentInsets.top >= rest - 0.5
        } action: { _, pinned in pickerPinned = pinned }
        .background(PaperBackground())
        .sensoryFeedback(.selection, trigger: selectedID)
        .sheet(item: $album, onDismiss: {
            let visit = afterAlbum
            afterAlbum = nil
            visit?()
        }) { volume in
            NavigationStack {
                switch volume {
                case .edition(let book):
                    AlbumReader(book: book, makeHouse: actions.makeHouseAlbum, close: { album = nil }, open: openFromAlbum)
                case .personal(let personal):
                    HouseAlbumScreen(album: personal, open: openFromAlbum)
                        .sheetCloseButton({ album = nil }, identifier: "album.close")
                }
            }
            .sheet(item: $insert) { $0.page }
            // A sheet can fall back to the device language even when the app is in Arabic.
            .environment(\.locale, L10n.locale)
            .environment(\.layoutDirection, collectionDirection)
            .presentationSizing(.page)
        }
    }

    @ViewBuilder private var featuredCard: some View {
        let ready = !tonight.ready.isEmpty
        let picks = ready ? tonight.ready : model.frontPage(on: tonight.date)
        if !picks.isEmpty {
            // Do not scan a large cabinet on every view update. When the list changes, return
            // to its first pick unless both the original index and drink still agree.
            let order = ready && theme.artStyle == .riso && model.readyPages.count == picks.count ? model.readyPages : []
            let page: (Int) -> DrinkSummary = { picks[order.isEmpty ? $0 : order[$0]] }
            let index = picks.indices.contains(selectedIndex) && page(selectedIndex).id == selectedID ? selectedIndex : 0
            let drink = page(index)
            let showAlbum: (() -> Void)? = model.albumFamilies.isEmpty ? nil : { presentAlbum() }
            FeaturedDrinkCard(drink: drink, label: ready ? L10n.tr("今晚这一杯") : L10n.tr("今天推荐"),
                              date: Self.dateLine(tonight.date), catalog: model.catalog, pantry: tonight.pantry,
                              actions: actions, isFavorite: favorites.contains(drink.id),
                              openAlbum: showAlbum,
                              swap: picks.count > 1 ? { offset in
                                  let next = (index + picks.count + offset) % picks.count
                                  withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) {
                                      selectedIndex = next
                                      selectedID = page(next).id
                                  }
                              } : nil)
        }
    }

    private func presentAlbum() {
        let book = DrinkAlbum(menu: model, practiced: practiced, favorites: favorites,
                              allowsAlcoholFreeShelf: !lockedCollections.contains(MenuCollection.alcoholFree.id))
        if !book.topics.isEmpty { album = .edition(book) }
    }

    private func openFromAlbum(_ route: HouseAlbum.Route) {
        let destination: Visit
        if let visit = actions.visitHouse { destination = visit(route) }
        else if case .recipe(let recipe) = route { destination = .leave { actions.open(recipe) } }
        else { return }

        switch destination {
        case .read(let page):
            insert = Insert(page: page)
        case .leave(let visit):
            guard album != nil else { visit(); return }
            afterAlbum = visit
            album = nil
        }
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

    private var collections: some View {
        shelfRow
            .padding(.top, 20)
            .padding(.horizontal, -22)
    }

    @ViewBuilder private var browse: some View {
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
                                    cover: shelf.cover, seed: InkRandom.hash(shelf.collection.id), topic: shelf.collection.id,
                                    locked: lockedCollections.contains(shelf.collection.id)) {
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
        CircleChoiceRow(model.sections.map(\.family), selected: active, name: \.name, verticalPadding: 4,
                        optionIdentifier: { "home.family." + $0.rawValue }, pick: selectFamily)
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
                    FamilyBottle(family: family)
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
    var topic: MenuCollection.ID? = nil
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
                vignette.frame(width: 108, height: 112, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(InkFont.item(16))
                        .foregroundStyle(isOwn ? theme.accent : theme.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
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

    /// Small still lifes distinguish neighboring topics even before their captions are read.
    /// For a personal shelf the glass is always from that shelf.
    private static let pairings: [String: (String, String)] = [
        "starter": ("gin", "lime"), "corner-store": ("tonic_water", "lemon"), "party": ("prosecco", "orange"),
        "house": ("rum", "mint"), "classics": ("campari", "orange"), "gentle": ("aperol", "grapefruit"),
        "after-dinner": ("coffee_liqueur", "espresso"), "winter": ("whiskey", "honey"), "alcohol-free": ("soda_water", "mint")
    ]

    @ViewBuilder private var vignette: some View {
        if theme.artStyle == .riso, CoastArt.available {
            if let topic, let pair = Self.pairings[topic],
               let bottle = CoastArt.motif(pair.0), let garnish = CoastArt.motif(pair.1) {
                ZStack(alignment: .bottomLeading) {
                    ColorWash(hex: wash, seed: seed)
                        .frame(width: 98, height: 82)
                        .opacity(0.62)
                    FolioPlate(bottle).frame(width: 57, height: 99, alignment: .bottom).offset(x: 4)
                    FolioPlate(garnish).frame(width: 62, height: 58, alignment: .bottomLeading).offset(x: 43, y: 3)
                }
            } else if let drink = cover.first(where: { FolioDrink.hasPlate(for: $0.recipe, theme: theme) }) ?? cover.first {
                FolioDrink(recipe: drink.recipe)
            }
        } else {
            ZStack(alignment: .leading) {
                ColorWash(hex: wash, seed: seed).frame(width: 100, height: 92).offset(x: 2, y: 8)
                MenuDrinkStack(cover.map(\.recipe), flushLeading: true)
            }
        }
    }
}

/// While the cabinet is empty: one line asking what's at home, slim enough to leave the menu in view.
struct CabinetInvite: View {
    let action: () -> Void

    var body: some View {
        MenuNote(title: L10n.tr("家里有哪些酒？"), detail: L10n.tr("选好酒柜，看看今晚能调什么。"), hint: L10n.tr("整理我的酒柜"),
                 action: action) {
            if CoastArt.available {
                FolioPlate("post3").frame(width: 74, height: 50)
            } else {
                BottleIllustration(vessel: .squareBottle, color: "#C7843A", seed: 2).frame(width: 24, height: 44)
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
