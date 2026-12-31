import Catalog
import Engine
import Ink
import SwiftUI

/// The first page: one drink, and nothing under it. Pushed up it becomes its recipe; the rest of the menu is a sheet of
/// colours away (`ColourScreen`).
public struct MenuScreen: View {
    public struct Model: Sendable {
        /// Every drink on the menu, summarised for the current cabinet, in menu order.
        public let drinks: [DrinkSummary]
        let edition = UUID()
        let pans: [Ingredient]
        let personal: Set<String>
        let swatches: [Recipe]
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
        /// Reads the catalog on the first search and keeps that reading for the next keystroke.
        private let recipeSearch: RecipeSearch
        /// Counts and cached results for this exact menu snapshot.
        let searchBrowse: SearchBrowseIndex

        public init(drinks: [DrinkSummary], offMenu: [DrinkSummary] = [], catalog: Catalog, eastAsia: Bool = Market.isEastAsia,
                    cabinetMatches: [DrinkSummary] = []) {
            let ordered = drinks.sorted(by: Self.menuOrder)
            self.drinks = ordered
            // The editorial deck has one version per cocktail. A saved variation is also a
            // painting in its own right even if it has never been made the default.
            let originals = ordered.map { item in
                let recipe = item.recipe
                guard recipe.isPersonal else { return recipe }
                return catalog.versions(of: recipe.cocktailID).first { !$0.isPersonal } ?? recipe
            }
            let listedIDs = Set(originals.map(\.id))
            let own = catalog.recipes.filter { $0.isPersonal }
            personal = Set(own.map(\.id))
            swatches = originals + own.filter { !listedIDs.contains($0.id) }
            // Stable while the reader is editing their shelf. No per-frame counting or reordering.
            var uses: [IngredientID: Int] = [:]
            for drink in swatches {
                for item in drink.items where !item.optional && !Pantry.staples.contains(item.ingredient) {
                    uses[item.ingredient, default: 0] += 1
                }
            }
            pans = uses.keys.sorted { (-(uses[$0] ?? 0), $0) < (-(uses[$1] ?? 0), $1) }.compactMap { catalog[$0] }
            self.offMenu = offMenu.sorted(by: Self.menuOrder)
            self.catalog = catalog
            recipeSearch = RecipeSearch(catalog: catalog)
            searchBrowse = SearchBrowseIndex(drinks: ordered, catalog: catalog, cabinetMatches: cabinetMatches)
            everything = offMenu.isEmpty ? ordered : (ordered + offMenu).sorted(by: Self.menuOrder)
            byID = Dictionary(everything.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            illustrated = Self.frontEdition.compactMap { [byID] in byID[$0] }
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

        func recipe(_ id: String) -> Recipe? { byID[id]?.recipe }

        /// The drink to suggest when the cabinet can't make one yet: a classic most people order by name, a different one
        /// each day.
        public func dailyPick(on date: Date) -> DrinkSummary? {
            let pool = famous.isEmpty ? drinks : famous
            return pool.isEmpty ? nil : pool[MenuBuilder.dayNumber(of: date) % pool.count]
        }

        /// Drinks people know, painted by hand, that a first page can carry on their own.
        nonisolated static let frontEdition = [
            "new_york_sour", "bramble", "whiskey_sour", "mai_tai", "blue_hawaii", "tom_collins", "pisco_sour", "jungle_bird",
            "irish_coffee", "hurricane", "appletini", "americano", "singapore_sling", "white_russian", "swimming_pool",
            "strawberry_daiquiri", "penicillin", "dark_n_stormy", "pina_colada", "hugo_spritz", "bloody_mary", "rusty_nail",
            "sangria", "bywater"
        ]

        /// The first page's drinks, a different one leading each day. Only what this menu has.
        func frontPage(on date: Date) -> [DrinkSummary] {
            guard !illustrated.isEmpty else { return dailyPick(on: date).map { [$0] } ?? [] }
            let offset = MenuBuilder.dayNumber(of: date) % illustrated.count
            return illustrated.indices.map { illustrated[(offset + $0) % illustrated.count] }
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
                    : Array(ordered.lazy.filter { collection.contains($0, in: catalog) }.prefix(MenuCollection.limit))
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

    let model: Model
    let date: Date
    let today: TodayPage?
    let open: (Recipe) -> Void
    /// Opens the first page's own drink without a transition, once its glass stands where the recipe page has it.
    let hand: ((Recipe) -> Void)?
    /// That recipe is still open over this page.
    let isAway: Bool
    let counter: (() -> Void)?
    @State private var scroll = PaintScroll()
    @State private var leaving = false
    /// The sheet follows a finger that pushes it up; 1 is where its recipe page has it.
    @State private var pushed = 0.0
    private let stage = PaintStage.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let fewReady = 5

    public init(model: Model, date: Date = .now, today: TodayPage? = nil, isAway: Bool = false, counter: (() -> Void)? = nil,
                hand: ((Recipe) -> Void)? = nil, open: @escaping (Recipe) -> Void) {
        self.model = model
        self.date = date
        self.today = today
        self.isAway = isAway
        self.counter = counter
        self.open = open
        self.hand = hand
    }

    public var body: some View {
        PaintPage { page in
            let deck = DrinkDeck.shared.recipes(model, on: date, leading: today?.pick)
            let large = typeSize.isAccessibilitySize
            DrinkFront(deck: deck, catalog: model.catalog, stage: stage, page: page, scroll: scroll, today: today, leaving: leaving || DrinkDeck.shared.isArriving, pushed: pushed,
                       lift: { push($0, $1) }, open: { enter($0) }, counter: counter)
                .padding(.horizontal, 19)
                .frame(maxWidth: 900).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(alignment: .top) {
                    PaintBackdrop(stage: stage, drink: deck.first.flatMap { PaintDrink.of($0, catalog: model.catalog) }, page: page, area: area(on: page, stage.drink.flatMap { model.catalog.recipe($0.id) } ?? deck.first),
                                  fade: page.size.height + (96 - page.size.height) * pushed, aside: DrinkFront.aside(large: large) * (1 - pushed), scroll: scroll)
                        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: page.bend)
                }
                .modifier(PaintOpening(stage: stage, deck: deck, catalog: model.catalog, today: today))
        }
        .background(PaperBackground())
        .task {
            // The words fade by themselves; an animation here would also catch the page as it is first laid out.
            guard DrinkDeck.shared.isArriving else { return }
            try? await Task.sleep(for: .milliseconds(420))
            DrinkDeck.shared.isArriving = false
        }
        .onChange(of: isAway) { _, away in
            guard !away, leaving else { return }
            withAnimation(.smooth(duration: 0.44)) { pushed = 0 }
            // The words wait until the glass has made room for them.
            Task { try? await Task.sleep(for: .milliseconds(200)); leaving = false }
        }
    }

    private func area(on page: PaintFrame, _ recipe: Recipe?) -> CGRect {
        let here = scroll.room ?? DrinkFront.area(on: page, type: typeSize, today: today, recipe: recipe)
        guard pushed > 0 else { return here }
        // The recipe page's own frame, seen from here.
        let bar: CGFloat = 54
        let next = RecipeStand.last ?? (page.origin.y + bar, page.size.height - bar)
        let there = RecipeStand.area(width: page.size.width, page: next.height).offsetBy(dx: 0, dy: next.top - page.origin.y + scroll.y)
        func way(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * pushed }
        return CGRect(x: way(here.minX, there.minX), y: way(here.minY, there.minY),
                      width: way(here.width, there.width), height: way(here.height, there.height))
    }

    /// The glass goes first, and its recipe opens around it. Closing the recipe brings it back the same way.
    private func enter(_ recipe: Recipe) {
        guard let hand, !reduceMotion, !leaving else { open(recipe); return }
        leaving = true
        // It leaves at once and glides the last few points. Those are where the recipe takes over, so that its words come in as the
        // glass lands: a spring only counts as done long after it looks it, and until then the page under the glass stood empty.
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.36)) { pushed = 1 }
        Task {
            try? await Task.sleep(for: .milliseconds(240))
            hand(recipe)
        }
    }

    /// Pushed far or fast enough the page goes on to the recipe; let go sooner, it comes back down.
    private func push(_ lift: PaintLift, _ recipe: Recipe) {
        guard !leaving else { return }
        switch lift {
        case .moved(let up):
            if hand != nil, !reduceMotion { pushed = min(1, max(0, up / 260)) }
        case .let(let up, let speed):
            if up > 91 || speed > 600 { enter(recipe) } else { withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { pushed = 0 } }
        }
    }
}

/// Puts the day's drink on the first page: empty until it is poured, and full again for the rest of the day.
struct PaintOpening: ViewModifier {
    let stage: PaintStage
    let deck: [Recipe]
    let catalog: Catalog
    var today: TodayPage?

    func body(content: Content) -> some View {
        content
            // Before the first frame, not after it.
            .onChange(of: [today?.day.key, today?.pick?.id ?? deck.first?.id], initial: true) { if !isHeld { place() } }
            .task(id: [today?.day.key, today?.pick?.id ?? deck.first?.id]) {
                // Another drink for the same day waits until the finger has let go.
                while isHeld {
                    if (try? await Task.sleep(for: .milliseconds(200))) == nil { return }
                }
                place()
            }
    }

    private var isHeld: Bool { stage.drink != nil && DrinkDeck.shared.opened == today?.day && stage.isTouched }

    private func place() {
        let shelf = DrinkDeck.shared
        guard let first = (today?.pick ?? deck.first).flatMap({ PaintDrink.of($0, catalog: catalog) }), shelf.awaits(first, today: today, on: stage) else { return }
        // Last night's glass goes back on the shelf.
        if shelf.opened != today?.day { shelf.follow([]) }
        (shelf.opened, shelf.placed) = (today?.day, first.id)
        stage.show(first, entrance: today?.isOpen == false ? .painted : .waiting)
        if deck.count > 1 { stage.warm([deck[1].id, deck[deck.count - 1].id]) }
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
