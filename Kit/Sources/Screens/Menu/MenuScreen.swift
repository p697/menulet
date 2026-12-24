import Catalog
import Engine
import Ink
import SwiftUI

/// One scrolling volume from the daily cover to the last printed recipe.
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

    let model: Model
    let date: Date
    let open: (Recipe) -> Void
    /// Opens the first page's own drink without a transition, once its glass stands where the recipe page has it.
    let hand: ((Recipe) -> Void)?
    let search: () -> Void
    let zeroCollection: (() -> Void)?
    @State private var family: DrinkFamily?
    @State private var filters = RecipeShelf.Filter()
    @State private var filtering = false
    @State private var scrollPosition = ScrollPosition()
    @State private var pinned = false
    @State private var scroll = PaintScroll()
    @State private var pickerRest = CGFloat.infinity
    @State private var leaving = false
    private let stage = PaintStage.shared
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isStaticRender) private var isStaticRender
    @Environment(\.isOpenSpread) private var isOpenSpread
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let fewReady = 5
    private nonisolated static let column = "menu-column"

    public init(model: Model, date: Date = .now, family: DrinkFamily? = nil,
                search: @escaping () -> Void = {}, zeroCollection: (() -> Void)? = nil,
                hand: ((Recipe) -> Void)? = nil,
                open: @escaping (Recipe) -> Void) {
        self.model = model
        self.date = date
        self.search = search
        self.open = open
        self.zeroCollection = zeroCollection
        self.hand = hand
        _family = State(initialValue: family)
    }

    public var body: some View {
        PaintPage { page in
            let deck = PaintDeck(model.frontPage(on: date), catalog: model.catalog)
            // Open on iPhone Duo, the drink of the day has the facing page to itself (`DailyPlate`).
            let fronted = !isOpenSpread && !deck.drinks.isEmpty
            InkScroll {
                MenuColumn {
                    if fronted {
                        DrinkFront(deck: deck.drinks, recipes: deck.recipes, stage: stage, leaving: leaving, open: { enter($0) },
                                   search: search, browse: { withAnimation(.ink(.smooth(duration: 0.5), reduceMotion: reduceMotion)) { scrollPosition.scrollTo(y: page.size.height) } })
                            .frame(height: page.size.height)
                    } else {
                        StudioHeader("Menulet", search: search)
                    }
                    browse
                    Color.clear.frame(height: 36)
                }
                .fixedSize(horizontal: false, vertical: isStaticRender)
                .frame(maxWidth: 900, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .top)
                .padding(.horizontal, 19)
                .coordinateSpace(.named(Self.column))
            }
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: Bool.self) { [rest = pickerRest] geometry in
                geometry.contentOffset.y + geometry.contentInsets.top >= rest - 0.5
            } action: { _, value in pinned = value }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, value in scroll.y = value }
            .background(alignment: .top) {
                if fronted {
                    PaintBackdrop(stage: stage, drink: deck.drinks.first, page: page, area: area(on: page), fade: leaving ? 96 : page.size.height * 0.24,
                                  aside: leaving ? 0 : DrinkFront.aside(large: typeSize.isAccessibilitySize), scroll: scroll)
                }
            }
            .modifier(PaintOpening(stage: stage, deck: deck.drinks))
        }
        .background(PaperBackground())
    }

    private func area(on page: PaintFrame) -> CGRect {
        guard leaving else { return DrinkFront.area(size: page.size, large: typeSize.isAccessibilitySize) }
        // The recipe page's own frame, seen from here.
        let bar: CGFloat = 54, tabs: CGFloat = 58
        let next = RecipeStand.last ?? (page.origin.y + bar, page.size.height + tabs - bar)
        return RecipeStand.area(width: page.size.width, page: next.height).offsetBy(dx: 0, dy: next.top - page.origin.y)
    }

    /// The glass goes first, and its recipe opens around it.
    private func enter(_ recipe: Recipe) {
        guard let hand, !reduceMotion, !leaving else { open(recipe); return }
        withAnimation(.smooth(duration: 0.44)) { leaving = true } completion: {
            hand(recipe)
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                leaving = false
            }
        }
    }

    @ViewBuilder private var browse: some View {
        let includingZero = model.offMenu.isEmpty
        let list = RecipeShelf.edition.select(filters, family: family, includingZero: includingZero)
        StudioHeading(L10n.tr("酒谱"), "Cocktails", count: list.count)
        Color.clear.frame(height: 0)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.column)).minY } action: { keepShelf(from: pickerRest, to: $0) }
        Section {
            if list.isEmpty {
                VStack(spacing: 12) {
                    Text(L10n.tr("没有符合条件的酒谱")).font(InkFont.item())
                    Button(L10n.tr("清除筛选")) { filters = .init(); selectFamily(nil) }.buttonStyle(.inkQuiet)
                }.frame(maxWidth: .infinity).padding(.vertical, 36)
            } else {
                ShelfGrid(recipes: list, catalog: model.catalog, open: open)
            }
        } header: {
            familyPicker
        }
        .sheet(isPresented: $filtering) {
            ShelfFilters(draft: filters, family: family, includingZero: includingZero) {
                filters = $0
                selectFamily(family)
            }
            .presentationDetents([.fraction(0.73), .large])
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(24)
        }
    }

    private var familyPicker: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 0) {
                Group {
                    Button(action: search) {
                        Image("StudioFind").resizable().frame(width: 19, height: 19).frame(width: 34, height: 44, alignment: .leading).contentShape(.rect)
                    }.accessibilityLabel(L10n.tr("找一杯"))
                }
                InkScroll(.horizontal) {
                    HStack(spacing: 20) {
                        familyButton(nil)
                        ForEach(RecipeShelf.order) { familyButton($0) }
                        if let zeroCollection {
                            Button(L10n.tr("无酒精"), action: zeroCollection)
                                .font(InkFont.body(15)).frame(minHeight: 44)
                                .accessibilityIdentifier("collection.alcohol-free")
                        }
                    }
                }.accessibilityIdentifier("home.spirits")
                Button { filtering = true } label: {
                    Image("StudioTune").resizable().frame(width: 21, height: 21)
                        .foregroundStyle(filters == .init() ? theme.ink : theme.accent)
                        .frame(width: 34, height: 44, alignment: .trailing).contentShape(.rect)
                }.accessibilityLabel(L10n.tr("调整筛选")).accessibilityIdentifier("shelf.filters")
            }
            Divider()
            if filters != .init() {
                Button { filters = .init(); selectFamily(family) } label: {
                    let skill = filters.beginner.map { $0 ? L10n.tr("新手友好") : L10n.tr("进阶") }
                    let labels = [filters.flavor?.name, filters.band?.title, filters.method?.name, skill].compactMap { $0 }
                    HStack {
                        Text(verbatim: labels.joined(separator: " · ")).font(InkFont.body(14))
                        Spacer()
                        Image(systemName: "xmark")
                    }.frame(minHeight: 44).foregroundStyle(theme.accent)
                }.accessibilityHint(L10n.tr("清除筛选"))
            }
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
        .background(PaperBackground().padding(.horizontal, -22))
    }

    private func familyButton(_ item: DrinkFamily?) -> some View {
        Button { selectFamily(item) } label: {
            Text(verbatim: item?.name ?? L10n.tr("全部")).font(InkFont.body(15))
                .fixedSize().frame(minHeight: 44).contentShape(.rect)
                .foregroundStyle(item == family ? theme.accent : theme.ink)
                .overlay(alignment: .bottom) { if item == family { theme.accent.frame(height: 2) } }
        }
        .accessibilityAddTraits(item == family ? .isSelected : [])
        .accessibilityIdentifier("home.family." + (item?.rawValue ?? "all"))
    }

    /// The cover card comes and goes above the shelf as iPhone Duo opens and closes; the drink being read stays put.
    private func keepShelf(from old: CGFloat, to new: CGFloat) {
        pickerRest = new
        guard pinned, old.isFinite, old != new else { return }
        scrollPosition.scrollTo(y: max(new, scroll.y + new - old))
    }

    private func selectFamily(_ selection: DrinkFamily?) {
        // Capture the old scroll state before filtering can shorten the content and clamp its offset.
        let listOffset = pinned && pickerRest.isFinite ? pickerRest : nil
        family = selection
        // ScrollPosition uses the content's coordinates and applies the safe-area inset itself.
        if let listOffset { scrollPosition.scrollTo(y: listOffset) }
    }
}

/// The first page's drinks and their paint.
@MainActor struct PaintDeck {
    let drinks: [PaintDrink]
    let recipes: [Recipe]

    init(_ page: [DrinkSummary], catalog: Catalog) {
        let pairs = page.compactMap { drink in PaintDrink.of(drink.recipe, catalog: catalog).map { ($0, drink.recipe) } }
        drinks = pairs.map(\.0)
        recipes = pairs.map(\.1)
    }
}

/// Puts the day's drink on the first page. It pours itself once each time the app starts, then waits to be touched.
struct PaintOpening: ViewModifier {
    let stage: PaintStage
    let deck: [PaintDrink]
    @Environment(\.isPageCovered) private var isCovered

    func body(content: Content) -> some View {
        content
            .task(id: deck.first?.id) {
                guard let first = deck.first, !deck.contains(where: { $0.id == stage.drink?.id }) else { return }
                stage.show(first, entrance: stage.drink == nil ? .pencil : .painted)
                if deck.count > 1 { stage.warm([deck[1].id, deck[deck.count - 1].id]) }
            }
            .task(id: isCovered) {
                guard !isCovered else { return }
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                stage.pourItself()
            }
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
