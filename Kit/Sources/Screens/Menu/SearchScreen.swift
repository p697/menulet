import Catalog
import Engine
import Ink
import SwiftUI

/// The app owns the shared search field. With no query, the search tab offers visual browsing; the log
/// and party pickers offer a compact, pinned category row. Results belong to the menu snapshot.
public struct SearchScreen: View {
    public enum Browse: Sendable {
        case words
        case menu
    }

    let model: MenuScreen.Model
    let browse: Browse
    let open: (Recipe) -> Void
    /// Groups of drinks the card can be read in, and how many each holds; `showLight` goes back to the card.
    let lights: [ColourLight: Int]
    let showLight: () -> Void
    @SceneStorage(ColourLight.key) private var light = ColourLight.all
    let reportMissing: ((String) -> Void)?
    let endEditing: () -> Void
    let isEditing: Bool
    let pickerTitle: String?
    let selection: Selection?
    @Binding var query: String
    @State private var scope: RecipePickerScope
    @State private var filter: SearchFilter?
    @State private var availability = SearchAvailability.all
    @State private var adjustingFilters = false
    @State private var pickerRest = CGFloat.infinity
    @State private var pickerPinned = false
    @State private var found: SearchResults
    @Binding private var recentJSON: String
    @ScaledMetric(relativeTo: .body) private var availabilityInset: CGFloat = 12
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(model: MenuScreen.Model, query: Binding<String>, browse: Browse = .words, recentSearches: Binding<String> = .constant("[]"), isEditing: Bool = false,
                lights: [ColourLight: Int] = [:], showLight: @escaping () -> Void = {}, reportMissing: ((String) -> Void)? = nil,
                title: String? = nil, selection: Selection? = nil, initialScope: RecipePickerScope = .all,
                endEditing: @escaping () -> Void = {},
                open: @escaping (Recipe) -> Void) {
        self.model = model
        _query = query
        self.browse = browse
        self.lights = lights
        self.showLight = showLight
        self.reportMissing = reportMissing
        self.endEditing = endEditing
        self.isEditing = isEditing
        pickerTitle = title; self.selection = selection; _scope = State(initialValue: initialScope)
        _recentJSON = recentSearches
        self.open = open
        let request = SearchBrowseIndex.Request(query: query.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines), filter: nil, scope: initialScope)
        _found = State(initialValue: model.searchBrowse.results(for: request, model: model))
    }

    private static var suggestions: [String] { [L10n.tr("金酒"), L10n.tr("青柠"), L10n.tr("清爽")] }
    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var request: SearchBrowseIndex.Request { .init(query: trimmedQuery, filter: filter, availability: availability, scope: scope) }
    private var recent: [String] { RecentDrinkSearches.read(recentJSON) }
    private var hasResults: Bool { !trimmedQuery.isEmpty || filter != nil || availability != .all || scope != .all }
    nonisolated private static let column = "search-column"
    private static let listTop = "search-list-top"

    public var body: some View {
        ScrollViewReader { proxy in
            InkScroll {
                MenuColumn(pinsHeaders: !typeSize.isAccessibilitySize) {
                    if browse == .menu || selection != nil || pickerTitle != nil {
                        TabPageHeader(pickerTitle ?? L10n.tr("找一杯"), english: pickerTitle == nil ? "Find a drink" : nil) {
                        EmptyView()
                    }
                    }
                    Color.clear.frame(height: 0).id("search-top")
                    if let selection, let toggle = selection.toggleVisible {
                        let ids = Set((hasResults ? found.drinks : model.drinks).map(\.id)).subtracting(selection.existing)
                        Button(!ids.isEmpty && selection.selected.isSuperset(of: ids) ? L10n.tr("取消全选") : L10n.tr("全选")) { toggle(ids) }
                            .buttonStyle(.inkQuiet).disabled(ids.isEmpty)
                            .accessibilityIdentifier("menu.select-all").padding(.top, 8)
                    }
                    if browse == .words {
                        if selection == nil && pickerTitle == nil {
                            if hasResults { results }
                            else { studioBrowse }
                        } else {
                            availabilityChoices
                            if hasResults {
                                filterSummary
                                if adjustingFilters { words }
                                results
                            } else { words }
                        }
                    } else {
                        Color.clear.frame(height: 0)
                            .id(Self.listTop)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.column)).minY } action: { pickerRest = $0 }
                            .padding(.top, 14)
                        Section {
                            if hasResults || model.drinks.isEmpty {
                                results
                            } else {
                                ForEach(model.sections, id: \.family) { section in
                                    FamilyHeader(family: section.family)
                                        .padding(.top, 24)
                                        .padding(.bottom, MenuLines.headingGap)
                                    MenuLines(drinks: section.drinks, catalog: model.catalog, selection: selection, open: openResult)
                                }
                            }
                        } header: {
                            pickerFilters
                        }
                    }
                    Color.clear.frame(height: 40)
                }
                .padding(.horizontal, 22)
                .coordinateSpace(.named(Self.column))
            }
            .onChange(of: filter) {
                if browse == .words { proxy.scrollTo("search-top", anchor: .top) }
                else if pickerPinned { proxy.scrollTo(Self.listTop, anchor: .top) }
            }
            .onChange(of: availability) { proxy.scrollTo("search-top", anchor: .top) }
            .onChange(of: scope) { if pickerPinned { proxy.scrollTo(Self.listTop, anchor: .top) } }
            .onChange(of: trimmedQuery) {
                if browse == .menu, pickerPinned { proxy.scrollTo(Self.listTop, anchor: .top) }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .background(PaperBackground())
        .onChange(of: request) { refresh() }
        .onChange(of: model.searchBrowse.id) { refresh() }
        .onChange(of: trimmedQuery) { previous, current in
            if current.isEmpty { remember(previous) }
        }
        .onChange(of: isEditing) { _, editing in if !editing { remember() } }
        .onDisappear { remember() }
        .animation(reduceMotion || browse == .menu ? nil : .easeInOut(duration: 0.2), value: filter)
    }

    // MARK: Browse

    private var pickerFilters: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let selection, !selection.scopes.isEmpty {
                InkChoicePicker(selection.scopes, selection: Binding(get: { scope }, set: { scope = $0; endEditing() }), name: \.name)
                    .accessibilityLabel(L10n.tr("选择"))
                    .accessibilityIdentifier("recipe-picker-scope")
                    .padding(.horizontal, -22)
                HandRule(seed: 62, color: theme.inkFaint)
            }
            if !model.searchBrowse.menuFilters.isEmpty { menuPicker }
        }
        .background(PaperBackground())
        .onGeometryChange(for: Bool.self) { [rest = pickerRest] in $0.frame(in: .named(Self.column)).minY > rest + 0.5 } action: { pickerPinned = $0 }
    }

    private var menuPicker: some View {
        InkScroll(.horizontal) {
            HStack(spacing: 2) {
                CircleChoice(L10n.tr("全部"), selected: filter == nil) { pick(nil) }
                ForEach(model.searchBrowse.menuFilters, id: \.self) { choice in
                    CircleChoice(choice.name, selected: filter == choice) { pick(filter == choice ? nil : choice) }
                }
            }
            .padding(.horizontal, 12)
            // Keep the hand-drawn selection ring inside the scroll viewport, including at larger text sizes.
            .padding(.vertical, 4)
        }
        .padding(.bottom, 6)
        .padding(.horizontal, -22)
        .background(PaperBackground())
        .overlay(alignment: .bottom) {
            if pickerPinned { HandRule(seed: 61, color: theme.inkFaint).padding(.horizontal, 22) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.sections.count > 1 ? L10n.tr("按基酒") : L10n.tr("按口味"))
        .accessibilityIdentifier("search-menu-filters")
    }

    private func pick(_ choice: SearchFilter?) {
        filter = choice
        endEditing()
    }

    private var availabilityChoices: some View {
        InkScroll(.horizontal) {
            HStack(spacing: 4) {
                ForEach(SearchAvailability.allCases, id: \.self) { choice in
                    CircleChoice(choice.name, selected: availability == choice) {
                        availability = choice
                        adjustingFilters = false
                        endEditing()
                    }
                }
            }
            // HandCircle extends beyond each button; reserve room inside the scroll view's clipping bounds.
            .padding(availabilityInset)
        }
        .padding(.horizontal, -22)
        .padding(.top, 8)
        .accessibilityIdentifier("search-availability")
    }

    private var filterSummary: some View {
        WordFlow(lineSpacing: 0) {
            if let filter {
                Button {
                    self.filter = nil
                } label: {
                    Label(filter.name, systemImage: "xmark")
                }
                .buttonStyle(.inkQuiet)
                .accessibilityLabel(L10n.tr("清除筛选") + ": " + filter.name)
            }
            Button(adjustingFilters ? L10n.tr("收起筛选") : L10n.tr("调整筛选")) {
                adjustingFilters.toggle()
                endEditing()
            }
            .buttonStyle(.inkQuiet)
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var studioBrowse: some View {
        if !lights.isEmpty {
            VStack(spacing: 0) {
                ForEach([ColourLight.mine, .liked, .creations, .zero], id: \.self) { group in
                    if let count = lights[group], count > 0 || group == .mine || group == .liked {
                        Button {
                            endEditing()
                            light = group
                            showLight()
                        } label: {
                            HStack(alignment: .firstTextBaseline) {
                                Text(verbatim: group.title).font(InkFont.item(19))
                                Spacer(minLength: 12)
                                Text(verbatim: String(count)).font(InkFont.body(16)).foregroundStyle(theme.inkSoft)
                            }
                            .frame(minHeight: 50).contentShape(.rect)
                        }
                        .accessibilityIdentifier("light." + group.rawValue)
                        HandRule(seed: UInt64(71 + group.rawValue.count), color: theme.inkFaint)
                    }
                }
            }
            .buttonStyle(.plain).foregroundStyle(theme.ink).padding(.top, 10)
        }
        shortcutGroup(L10n.tr("按原料找"), "Ingredients", ["gin", "lime", "white_rum", "whiskey", "coffee", "orange_juice"]
            .compactMap { model.catalog[IngredientID($0)]?.name })
        shortcutGroup(L10n.tr("按口味找"), "Flavours", ["清爽", "酸甜", "无酒精", "草本", "果香", "气泡"].map { L10n.tr($0) })
        StudioHeading(L10n.tr("看调酒"), "In motion")
        let films = ["negroni", "tequila_sunrise", "spritz", "espresso_martini", "mojito", "gin_tonic", "daiquiri", "ramos_gin_fizz"]
        ShelfGrid(recipes: films.compactMap(model.catalog.recipe),
                  catalog: model.catalog, open: openResult)
        if !recent.isEmpty { recentGroup }
    }

    private func shortcutGroup(_ title: String, _ english: String, _ values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            StudioHeading(title, english)
            WordFlow(spacing: 18, lineSpacing: 0) {
                ForEach(values, id: \.self) { term in
                    Button { search(term) } label: {
                        Text(verbatim: term).font(InkFont.item(17)).foregroundStyle(theme.ink)
                            .frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private var words: some View {
        if !recent.isEmpty { recentGroup }
        familyGroup
        wordGroup(L10n.tr("按口味"), english: "By taste", Mood.allCases.filter { $0 != .gentle && $0 != .strong }.map { ($0.name, wordCount($0.name)) })
        colorGroup
        wordGroup(L10n.tr("按场合"), english: "By occasion", Occasion.allCases.map { ($0.name, wordCount($0.name)) })
        strengthGroup
    }

    private var colorGroup: some View {
        VStack(alignment: .leading, spacing: 12) {
            MenuSectionHeader(L10n.tr("按颜色"), english: "By color")
            InkScroll(.horizontal) {
                HStack(alignment: .top, spacing: 4) {
                    ForEach(SearchColor.allCases, id: \.self) { color in colorChoice(color) }
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(.top, 24)
    }

    private func colorChoice(_ color: SearchColor) -> some View {
        let choice = SearchFilter.color(color)
        let count = choiceCount(choice)
        return Button {
            filter = filter == choice ? nil : choice
            adjustingFilters = false
            endEditing()
        } label: {
            VStack(spacing: 3) {
                InkSwatch(color.paint)
                    .frame(width: 28, height: 28)
                    .frame(width: 44, height: 44)
                    .background {
                        HandCircle(progress: filter == choice ? 1 : 0, color: theme.accent, seed: InkRandom.hash(color.rawValue))
                    }
                Text(count, format: .number.locale(L10n.locale))
                    .font(InkFont.caption(13)).monospacedDigit().foregroundStyle(theme.inkSoft)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .opacity(count == 0 ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.count("{1}，{0} 杯", count, color.name))
        .accessibilityAddTraits(filter == choice ? .isSelected : [])
    }

    private var strengthGroup: some View {
        VStack(alignment: .leading, spacing: 12) {
            MenuSectionHeader(L10n.tr("按烈度"), english: "By strength")
            InkScroll(.horizontal) {
                HStack(alignment: .top, spacing: 22) {
                    ForEach(SearchStrength.allCases, id: \.self) { strength in
                        browseChoice(.strength(strength)) {
                            DrinkIllustration(DrinkSpec(glass: .rocks, look: DrinkLook(colors: ["#C99A58"], fill: strength.fill),
                                                        ice: .none, garnish: [], seed: 42))
                                .frame(width: 54, height: 64)
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(.top, 24)
    }

    private var familyGroup: some View {
        VStack(alignment: .leading, spacing: 12) {
            MenuSectionHeader(L10n.tr("按基酒"), english: "By spirit")
            InkScroll(.horizontal) {
                HStack(alignment: .top, spacing: 20) {
                    ForEach(model.sections, id: \.family) { section in
                        browseChoice(.family(section.family)) {
                            FamilyBottle(family: section.family)
                                .frame(width: 36, height: 66)
                        }
                    }
                }
                .padding(.horizontal, 6)
                .background(alignment: .top) {
                    ShelfPlank(seed: 34).padding(.top, 66 - ShelfPlank.surface)
                }
            }
        }
        .padding(.top, 24)
    }

    private func browseChoice<Art: View>(_ choice: SearchFilter, @ViewBuilder art: () -> Art) -> some View {
        let count = choiceCount(choice)
        return Button {
            filter = filter == choice ? nil : choice
            adjustingFilters = false
            endEditing()
        } label: {
            VStack(spacing: 5) {
                art().accessibilityHidden(true)
                Text(choice.name)
                    .font(InkFont.item(17))
                    .foregroundStyle(theme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background {
                        HandCircle(progress: filter == choice ? 1 : 0, color: theme.accent, seed: InkRandom.hash(choice.name))
                    }
                    .fixedSize(horizontal: true, vertical: false)
                CountText("{0} 杯", count: count)
                    .font(InkFont.caption(13))
                    .foregroundStyle(theme.inkSoft)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .opacity(count == 0 ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.count("{1}，{0} 杯", count, choice.name))
        .accessibilityAddTraits(filter == choice ? .isSelected : [])
    }

    private func wordGroup(_ title: String, english: String, _ words: [(String, Int)]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MenuSectionHeader(title, english: english)
            WordFlow(lineSpacing: 4) {
                ForEach(words, id: \.0) { word, count in
                    SearchWordChoice(word: word, count: count) { search(word) }
                }
            }
            .padding(.horizontal, -10)
        }
        .padding(.top, 24)
    }

    private var recentGroup: some View {
        VStack(alignment: .leading, spacing: 10) {
            MenuSectionHeader(L10n.tr("最近搜索"), english: "Recent searches")
            WordFlow(lineSpacing: 4) {
                ForEach(recent, id: \.self) { word in SearchWordChoice(word: word) { search(word) } }
            }
            .padding(.horizontal, -10)
            Button(L10n.tr("清除搜索记录")) { recentJSON = "[]" }
                .buttonStyle(.inkQuiet)
        }
        .padding(.top, 24)
    }

    // MARK: Results

    @ViewBuilder private var results: some View {
        if found.drinks.isEmpty {
            let isFiltered = filter != nil || availability != .all || scope != .all
            SearchEmptyNote(query: trimmedQuery.isEmpty ? filter?.name ?? availability.name : trimmedQuery,
                            suggestions: isFiltered ? [] : Self.suggestions, search: search,
                            report: isFiltered ? nil : reportMissing.map { report in { report(trimmedQuery) } },
                            title: selection != nil && trimmedQuery.isEmpty ? L10n.tr("没有找到合适的配方") : nil,
                            message: selection != nil ? L10n.tr("试试其他基酒，或搜索酒名、材料与口味。") : nil) {
                if !isFiltered { query = "" }
                filter = nil
                availability = .all
                scope = .all
                adjustingFilters = false
                endEditing()
            }
            .padding(.top, 30)
        } else {
            MenuSectionHeader(trimmedQuery.isEmpty ? filter?.name ?? (scope != .all ? scope.name : availability.name) : L10n.tr("搜索结果"),
                              english: trimmedQuery.isEmpty ? "" : "Results", count: found.drinks.count)
                .padding(.top, 24)
                .padding(.bottom, MenuLines.headingGap)
            if browse == .words && selection == nil && pickerTitle == nil {
                ShelfGrid(recipes: found.drinks.map(\.recipe), catalog: model.catalog, hints: found.hints, open: openResult)
            } else {
                MenuLines(drinks: found.drinks, catalog: model.catalog, hints: found.hints, selection: selection, open: openResult)
            }
        }
    }

    private func refresh() { found = model.searchBrowse.results(for: request, model: model) }

    private func choiceCount(_ choice: SearchFilter) -> Int {
        model.searchBrowse.results(for: .init(query: trimmedQuery, filter: choice, availability: availability), model: model).drinks.count
    }

    private func wordCount(_ word: String) -> Int {
        model.searchBrowse.results(for: .init(query: word, filter: filter, availability: availability), model: model).drinks.count
    }

    private func remember(_ completedQuery: String? = nil) {
        guard browse == .words else { return }
        recentJSON = RecentDrinkSearches.recording(completedQuery ?? trimmedQuery, in: recentJSON)
    }

    private func search(_ word: String) {
        query = word
        adjustingFilters = false
        remember()
        endEditing()
    }

    private func openResult(_ recipe: Recipe) {
        remember()
        endEditing()
        open(recipe)
    }
}

/// Dark, readable words with counts, each with at least a 44-point hit target.
private struct SearchWordChoice: View {
    let word: String
    var count: Int?
    let action: () -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: word).font(InkFont.item(18)).foregroundStyle(theme.ink)
                if let count {
                    Text(count, format: .number.locale(L10n.locale))
                        .font(InkFont.caption(14)).monospacedDigit().foregroundStyle(theme.inkSoft)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .opacity(count == 0 ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count.map { L10n.count("{1}，{0} 杯", $0, word) } ?? word)
    }
}

/// Nothing matched: an empty glass, the query, a few words to try instead (one tap searches them), a way back, and a
/// way to tell us what's missing.
struct SearchEmptyNote: View {
    let query: String
    let suggestions: [String]
    let search: (String) -> Void
    var report: (() -> Void)?
    var title: String? = nil
    var message: String? = nil
    let clear: () -> Void
    @Environment(\.inkTheme) private var theme

    /// Nothing in the glass but a big cube of ice. The liquid is the renderer's own paper tone by day and as dark as it
    /// goes at night, so the glass reads as empty rather than holding grey water.
    private var glass: DrinkSpec {
        DrinkSpec(glass: .rocks, look: DrinkLook(colors: [theme.isNight ? "#000000" : InkTheme.ivoryHex], opacity: 0, fill: 0.7),
                  ice: .bigCube, garnish: [], seed: 5)
    }

    var body: some View {
        InkEmptyState(title ?? L10n.tr("没找到“{0}”", query), message: message) {
            DrinkIllustration(glass)
                .frame(width: 86, height: 120)
        } actions: {
            VStack(spacing: 12) {
                if !suggestions.isEmpty {
                    Text(L10n.tr("换个词试试"))
                        .font(InkFont.body(15))
                        .foregroundStyle(theme.inkSoft)
                    HStack(spacing: 2) {
                        ForEach(suggestions, id: \.self) { word in
                            CircleChoice(word, selected: false) { search(word) }
                        }
                    }
                }
                Button(suggestions.isEmpty ? L10n.tr("清除筛选") : L10n.tr("清空重来"), action: clear)
                    .buttonStyle(.inkSecondary)
                    .padding(.top, 8)
                if let report {
                    InkTextLink(L10n.tr("还是没有？"), title: L10n.tr("告诉我们缺什么"), action: report)
                        .padding(.top, 14)
                }
            }
        }
    }
}
