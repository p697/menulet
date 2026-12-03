import Catalog
import Ink
import SwiftUI

/// A titled shelf of ingredients in the picker.
public struct PickerGroup: Identifiable, Hashable, Sendable {
    public var id: String { title }
    public var title: String
    /// Small English echo next to the title, in the menu voice.
    public var english: String?
    public var items: [Ingredient]

    public init(title: String, english: String? = nil, items: [Ingredient]) {
        self.title = title
        self.english = english
        self.items = items
    }

    /// The common things people actually have at home, shelf by shelf: in East Asia (`Market.isEastAsia`) with baijiu,
    /// umeshu and a row from the corner store; elsewhere an American home bar's, on the cabinet's own four shelves.
    /// Ids missing from `catalog` are skipped, and so are shelves that end up empty.
    public static func defaultGroups(catalog: Catalog, eastAsia: Bool = Market.isEastAsia) -> [PickerGroup] {
        shelves(eastAsia: eastAsia).compactMap { title, english, ids in
            let items = ids.compactMap { catalog[$0] }
            return items.isEmpty ? nil : PickerGroup(title: title, english: english, items: items)
        }
    }

    /// Every id the curated shelves offer, in either market, for checking against the catalog.
    static var curatedIDs: [IngredientID] { [true, false].flatMap { shelves(eastAsia: $0).flatMap(\.2) } }

    private static func shelves(eastAsia: Bool) -> [(String, String, [IngredientID])] {
        guard eastAsia else {
            // Fresh limes and lemons rather than juice: they give their juice too, and are what an American kitchen has.
            return [
                (ShelfTier.spirits.name, ShelfTier.spirits.english, ["gin", "vodka", "white_rum", "dark_rum", "whiskey", "bourbon", "rye_whiskey",
                                                                     "scotch", "tequila", "mezcal", "brandy"]),
                (ShelfTier.liqueursAndWine.name, ShelfTier.liqueursAndWine.english, ["campari", "aperol", "sweet_vermouth", "dry_vermouth", "prosecco",
                                                                                     "triple_sec", "coffee_liqueur", "irish_cream", "amaretto",
                                                                                     "elderflower_liqueur", "maraschino_liqueur", "peach_schnapps",
                                                                                     "angostura_bitters", "orange_bitters"]),
                (ShelfTier.mixers.name, ShelfTier.mixers.english, ["soda_water", "tonic_water", "cola", "lemon_lime_soda", "ginger_ale", "ginger_beer",
                                                                   "orange_juice", "cranberry_juice", "pineapple_juice", "grapefruit_juice",
                                                                   "simple_syrup", "grenadine", "agave_syrup"]),
                (ShelfTier.fridgeAndPantry.name, ShelfTier.fridgeAndPantry.english, ["lime", "lemon", "mint", "egg", "cream", "cocktail_cherry",
                                                                                     "honey", "sugar", "salt", "espresso", "coconut_cream"]),
            ]
        }
        return [
            (L10n.tr("基酒"), "Spirits", ["gin", "vodka", "white_rum", "dark_rum", "whiskey", "bourbon", "scotch", "tequila", "brandy", "baijiu"]),
            (L10n.tr("利口酒、味美思和苦精"), "Liqueurs & bitters", ["campari", "aperol", "sweet_vermouth", "dry_vermouth", "triple_sec", "coffee_liqueur",
                                                       "irish_cream", "amaretto", "peach_schnapps", "elderflower_liqueur", "umeshu", "angostura_bitters"]),
            (L10n.tr("汽水"), "Sodas", ["soda_water", "tonic_water", "cola", "lemon_lime_soda", "ginger_ale", "ginger_beer"]),
            (L10n.tr("果汁与水果"), "Juice & fruit", ["lime_juice", "lemon_juice", "orange_juice", "pineapple_juice", "grapefruit_juice", "cranberry_juice",
                                         "apple_juice", "white_peach"]),
            (L10n.tr("便利店饮品"), "From the corner store", ["vitamin_c_drink", "jasmine_tea", "oolong_tea", "green_tea", "lemon_tea", "yakult",
                                                 "coconut_water", "milk"]),
            (L10n.tr("其他"), "Pantry & more", ["simple_syrup", "grenadine", "honey", "sugar", "cream", "coconut_cream", "espresso", "mint", "egg", "salt"]),
        ]
    }
}

/// "添加到酒柜" — circle the bottles you have, uncircle the ones that ran out.
///
/// Circling writes straight into `selection`: pass a working copy and store it in `done`, so `cancel` can simply drop it.
/// Present it in a `NavigationStack`, which carries the close button.
public struct IngredientPickerScreen: View {
    public struct Model: Sendable {
        public var title: String
        public var groups: [PickerGroup]
        /// Everything searchable, beyond the curated groups.
        public var catalog: Catalog
        public var confirmTitle: String
        /// Alternate action while nothing is circled. Nil disables confirmation until a first pick.
        public var emptyConfirmTitle: String?
        /// Describes the destructive empty-selection action; nil for non-destructive pickers.
        public var emptyConfirmationMessage: String?
        /// Sets to circle in one tap, offered above the shelves while the cabinet is just starting. None hides them.
        public var presets: [PickerPreset]

        public init(title: String, groups: [PickerGroup], catalog: Catalog, confirmTitle: String,
                    emptyConfirmTitle: String? = nil, emptyConfirmationMessage: String? = nil, presets: [PickerPreset] = []) {
            self.title = title
            self.groups = groups
            self.catalog = catalog
            self.confirmTitle = confirmTitle
            self.emptyConfirmTitle = emptyConfirmTitle
            self.emptyConfirmationMessage = emptyConfirmationMessage
            self.presets = presets
        }
    }

    public struct Actions {
        public var done: () -> Void
        /// The native photo menu offers only the sources available to its caller.
        public var takePhoto: (() -> Void)?
        public var choosePhoto: (() -> Void)?
        /// Adds something the catalog lacks; receives a suggested name (the search text, or empty). Hidden when nil.
        public var custom: ((String) -> Void)?
        /// Leaves without keeping changes: the sheet's "×".
        public var cancel: () -> Void
        /// "告诉我们缺什么" when the search finds nothing, with what was searched. Hidden when nil.
        public var reportMissing: ((String) -> Void)?
        /// Brings a cabinet over from another app, from screenshots or a pasted list. Hidden when nil.
        public var importBar: (() -> Void)?
        /// Reads a list typed or pasted into the search field, one thing after another. Offered when the search holds
        /// several things; hidden when nil.
        public var importList: ((String) -> Void)?

        public init(done: @escaping () -> Void, takePhoto: (() -> Void)? = nil, choosePhoto: (() -> Void)? = nil,
                    custom: ((String) -> Void)? = nil,
                    cancel: @escaping () -> Void, reportMissing: ((String) -> Void)? = nil, importBar: (() -> Void)? = nil,
                    importList: ((String) -> Void)? = nil) {
            self.done = done
            self.takePhoto = takePhoto
            self.choosePhoto = choosePhoto
            self.custom = custom
            self.cancel = cancel
            self.reportMissing = reportMissing
            self.importBar = importBar
            self.importList = importList
        }
    }

    @State private var confirmingEmpty = false

    /// Search results shown at once; the count says "40+" beyond that.
    private static let resultLimit = 40

    let model: Model
    let actions: Actions
    let preview: (Set<IngredientID>) -> Int
    @Binding var selection: Set<IngredientID>
    /// Every id the shelves show.
    private let shelved: Set<IngredientID>
    @State private var query: String
    @State private var found: PickerSearch.Results
    /// Circled things no shelf shows (scanned bottles, custom ingredients, the rest of the cabinet), in the order they
    /// arrived. It only grows, so a bottle un-circled here keeps its place and can be circled again.
    @State private var extras: [IngredientID]
    /// Counts the user's own taps, so changes made elsewhere (a scan, a new ingredient) do not buzz a second time.
    @State private var taps = 0
    /// What a preset just circled, in its order, so the pen goes round them one after another.
    @State private var cascade: [IngredientID: Int] = [:]
    @State private var makeable = Memo<Set<IngredientID>, Int>()
    @State private var presetGains = Memo<Set<IngredientID>, [Int]>()
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter preview: how many drinks a selection can make, shown live in the bottom bar.
    ///   Called once per change of selection.
    public init(model: Model, selection: Binding<Set<IngredientID>>, preview: @escaping (Set<IngredientID>) -> Int,
                actions: Actions, initialQuery: String = "") {
        self.model = model
        _selection = selection
        self.preview = preview
        self.actions = actions
        let shelved = Set(model.groups.flatMap { $0.items.map(\.id) })
        self.shelved = shelved
        _query = State(initialValue: initialQuery)
        _found = State(initialValue: PickerSearch.search(initialQuery, in: model.catalog))
        _extras = State(initialValue: Self.unshelved(selection.wrappedValue, shelved: shelved, in: model.catalog))
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isSearching: Bool { !trimmedQuery.isEmpty }

    /// The search text, when it is worth offering as a new ingredient's name: two characters or more, and not
    /// already something the catalog has.
    private var newName: String? { trimmedQuery.count >= 2 && found.exact == nil ? trimmedQuery : nil }

    /// Fewer, wider columns once the text is large enough that four names no longer fit.
    private var columns: Int {
        if typeSize >= .accessibility3 { return 2 }
        return typeSize.isAccessibilitySize ? 3 : 4
    }

    public var body: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                header
                searchField.padding(.top, 20)
                if isSearching {
                    results
                } else {
                    // A cabinet just starting out sees the ways to fill it fast together, at the top.
                    if !model.presets.isEmpty {
                        quickStart
                        importLink.padding(.top, 22)
                    }
                    if !extras.isEmpty {
                        shelf(L10n.tr("家里还有"), english: "Also at home", items: extras.compactMap { model.catalog[$0] })
                    }
                    ForEach(model.groups) { group in
                        shelf(group.title, english: group.english ?? "", items: group.items)
                    }
                    VStack(spacing: 0) {
                        if let custom = actions.custom {
                            InkTextLink(L10n.tr("没看到你家那瓶？"), title: L10n.tr("自己添一样")) { custom("") }
                        }
                        if model.presets.isEmpty { importLink }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 36)
                }
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 22)
        }
        .scrollDismissesKeyboard(.immediately)
        .inkBottomBar { bar }
        // This page's footer stays at the screen edge while the keyboard covers it.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheetCloseButton(actions.cancel)
        .toolbar {
            if actions.takePhoto != nil || actions.choosePhoto != nil {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if let takePhoto = actions.takePhoto {
                            Button(L10n.tr("拍照"), systemImage: "camera", action: takePhoto)
                        }
                        if let choosePhoto = actions.choosePhoto {
                            Button(L10n.tr("从相册选择"), systemImage: "photo", action: choosePhoto)
                        }
                    } label: { photoActionLabel }
                    // The same system toolbar glass as the close button, with no hidden background or custom style.
                    .tint(theme.ink)
                    .accessibilityLabel(L10n.tr("拍照识别"))
                    .accessibilityIdentifier("ingredient-picker-scan")
                }
                .sharedBackgroundVisibility(.visible)
            }
        }
        .background(PaperBackground())
        // One buzz a tap, however much it circles: a rising count when it makes more drinks.
        .sensoryFeedback(trigger: TapFeedback(taps: taps, drinks: makeable(selection, preview))) { old, new in
            guard new.taps != old.taps else { return nil }
            return new.drinks > old.drinks ? .increase : .selection
        }
        .onChange(of: query) { refreshResults() }
        // A custom ingredient added mid-search should show up circled among the results.
        .onChange(of: model.catalog.ingredients.count) { refreshResults() }
        .onChange(of: selection) {
            extras += Self.unshelved(selection.subtracting(extras), shelved: shelved, in: model.catalog)
        }
    }

    private var photoActionLabel: some View {
        HStack(spacing: 6) {
            Image(systemName: "camera").accessibilityHidden(true)
            Text(L10n.tr("拍照识别")).lineLimit(1)
        }
        .foregroundStyle(theme.ink)
    }

    /// The ids in `ids` that no shelf shows, ordered as the shelves are: by kind, then name.
    /// Ids the catalog does not know have nothing to draw and are left out.
    private static func unshelved(_ ids: Set<IngredientID>, shelved: Set<IngredientID>, in catalog: Catalog) -> [IngredientID] {
        let kinds = IngredientKind.allCases
        return ids.subtracting(shelved).compactMap { catalog[$0] }
            .sorted { a, b in (kinds.firstIndex(of: a.kind) ?? 0, a.name) < (kinds.firstIndex(of: b.kind) ?? 0, b.name) }
            .map(\.id)
    }

    private func refreshResults() {
        found = PickerSearch.search(query, in: model.catalog)
    }

    private func toggle(_ id: IngredientID) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
        cascade = [:]
        taps += 1
    }

    /// Only clears the working selection; the caller still decides whether to keep the edit on confirm.
    private func clearSelection() {
        guard !selection.isEmpty else { return }
        selection.removeAll()
        cascade = [:]
        taps += 1
    }

    /// Circles what the set adds, one tap however many it is.
    private func circle(_ preset: PickerPreset) {
        let added = preset.items.filter { !selection.contains($0) }
        guard !added.isEmpty else { return }
        cascade = reduceMotion ? [:] : Dictionary(uniqueKeysWithValues: added.enumerated().map { ($1, $0) })
        selection.formUnion(added)
        taps += 1
    }

    private func shelf(_ title: String, english: String, items: [Ingredient]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            MenuSectionHeader(title, english: english)
            grid(items)
        }
        .padding(.top, 30)
    }

    private func grid(_ items: [Ingredient]) -> some View {
        InkGrid(items, columns: columns, spacing: 6, rowSpacing: 14) { ingredient in
            PickerTile(ingredient: ingredient, isSelected: selection.contains(ingredient.id),
                       delay: Double(cascade[ingredient.id] ?? 0) * 0.04, toggle: toggle)
                .equatable()
        }
    }

    // MARK: Quick start

    /// The sets, each with how many more drinks it would make now. Worked out once per selection.
    private var quickStart: some View {
        let gains = presetGains(selection) { owned in
            let now = preview(owned)
            return model.presets.map { preview(owned.union($0.items)) - now }
        }
        return VStack(alignment: .leading, spacing: 14) {
            MenuSectionHeader(L10n.tr("快速开始"), english: "Quick start")
            Text(verbatim: L10n.tr("圈上后，留下家里有的材料。"))
                .font(InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
            InkGrid(Array(zip(model.presets, gains)), id: \.0.id, columns: 2, spacing: 12, rowSpacing: 18) { preset, gain in
                PickerPresetCard(preset: preset, ingredients: preset.items.compactMap { model.catalog[$0] }, gain: gain,
                                 isCircled: selection.isSuperset(of: preset.items)) { circle(preset) }
            }
        }
        .padding(.top, 30)
    }

    // MARK: Sections

    /// Clearing edits the selection beside its title; the toolbar stays available for adding bottles by photo.
    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            PageHeader(model.title)
            Button(L10n.tr("清空"), action: clearSelection)
                .font(InkFont.item(15))
                .foregroundStyle(theme.inkSoft)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
                .buttonStyle(.plain)
                .disabled(selection.isEmpty)
                .opacity(selection.isEmpty ? 0.45 : 1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(L10n.tr("清空重来"))
        }
    }

    private var searchField: some View {
        InkSearchField(L10n.tr("搜索全部材料，比如「青柠」"), text: $query,
                       label: L10n.tr("搜索材料"))
    }

    @ViewBuilder private var importLink: some View {
        if let importBar = actions.importBar {
            InkTextLink(L10n.tr("在别的 App 里记过？"), title: L10n.tr("截图搬过来"), action: importBar)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var results: some View {
        let items = PastedList.lines(in: query)
        if let importList = actions.importList, items.count > 1 {
            listFound(items.count) {
                importList(query)
                query = ""
            }
            .padding(.top, 48)
        } else if found.items.isEmpty {
            notFound.padding(.top, 48)
        } else {
            let shown = min(found.items.count, Self.resultLimit), font = InkFont.hand(22)
            (found.items.count > shown ? CountText("材料库里找到 {0} 多样", count: shown, numberFont: font)
                : CountText("材料库里找到 {0} 样", count: shown, numberFont: font))
                .font(InkFont.caption(14))
                .foregroundStyle(theme.inkSoft)
                .padding(.top, 22)
            grid(Array(found.items.prefix(Self.resultLimit))).padding(.top, 16)
            if let custom = actions.custom {
                InkTextLink(L10n.tr("都不是？"), title: newName.map { L10n.tr("添加「{0}」", $0) } ?? L10n.tr("自己添一样")) { custom(newName ?? "") }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 36)
            }
        }
    }

    /// Several things in the search, such as a pasted list: offer to read them one by one.
    private func listFound(_ count: Int, read: @escaping () -> Void) -> some View {
        VStack(spacing: 14) {
            BottleIllustration(vessel: .tallBottle, color: "#E4DCCB", seed: 7)
                .frame(width: 48, height: 80)
                .opacity(0.75)
            CountText("这是一份 {0} 样的清单？", count: count)
                .font(InkFont.headline(18))
                .foregroundStyle(theme.ink)
                .multilineTextAlignment(.center)
            Text(verbatim: L10n.tr("一样样认出来，你看过再圈上。"))
                .font(InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
                .multilineTextAlignment(.center)
            Button(L10n.tr("逐样认一认"), action: read)
                .buttonStyle(.inkSecondary)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }

    private var notFound: some View {
        VStack(spacing: 14) {
            BottleIllustration(vessel: .tallBottle, color: "#E4DCCB", seed: 7)
                .frame(width: 48, height: 80)
                .opacity(0.75)
            Text(L10n.tr("材料库里还没有「{0}」", trimmedQuery))
                .font(InkFont.headline(18))
                .foregroundStyle(theme.ink)
                .multilineTextAlignment(.center)
            Text(verbatim: L10n.tr("换个叫法试试，比如写品类而不是品牌。"))
                .font(InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
                .multilineTextAlignment(.center)
            if let custom = actions.custom {
                Button(newName.map { L10n.tr("添加「{0}」", $0) } ?? L10n.tr("自己添一样")) { custom(newName ?? "") }
                    .buttonStyle(.inkSecondary)
                    .padding(.top, 4)
            }
            if let report = actions.reportMissing {
                InkTextLink(L10n.tr("想让材料库收录？"), title: L10n.tr("告诉我们缺什么")) { report(trimmedQuery) }
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Bar

    /// The tally and the button on one line, or stacked when they cannot share one (large text).
    /// Both are sized for the longest thing they can say, so circling never moves the button or re-wraps the bar.
    private var bar: some View {
        let drinks = makeable(selection, preview)
        let tally = ZStack(alignment: .leading) {
            Group {
                PickerTally(count: 99, drinks: 99)
                PickerTally(count: 99, drinks: 0)
            }
            .hidden()
            PickerTally(count: selection.count, drinks: drinks)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                tally
                Spacer(minLength: 8)
                confirm(fill: false)
            }
            VStack(alignment: .leading, spacing: 10) {
                tally
                confirm(fill: true)
            }
        }
    }

    /// Quiet while nothing is circled, so emptying the cabinet never looks like the thing to do here.
    private func confirm(fill: Bool) -> some View {
        let isEmpty = selection.isEmpty
        let title = isEmpty ? model.emptyConfirmTitle ?? model.confirmTitle : model.confirmTitle
        return Button {
            if isEmpty && model.emptyConfirmationMessage != nil { confirmingEmpty = true } else { actions.done() }
        } label: {
            ZStack {
                Text(model.confirmTitle).hidden()
                if let empty = model.emptyConfirmTitle { Text(empty).hidden() }
                Text(title)
            }
            .frame(maxWidth: fill ? .infinity : nil)
        }
        .buttonStyle(InkButtonStyle(isEmpty ? .secondary : .primary))
        .disabled(isEmpty && model.emptyConfirmTitle == nil)
        .confirmationDialog(L10n.tr("清空酒柜？"), isPresented: $confirmingEmpty, titleVisibility: .visible) {
            Button(L10n.tr("清空"), role: .destructive, action: actions.done)
            Button(L10n.tr("再想想"), role: .cancel) {}
        } message: { Text(model.emptyConfirmationMessage ?? "") }
    }
}

// MARK: - Pieces

/// What a tap did, for its one buzz.
private struct TapFeedback: Equatable {
    let taps: Int
    let drinks: Int
}

/// "圈了 10 样 · 能调 4 杯", the numbers written large and rolling as they change; gentler words while there is nothing
/// circled, or nothing to make yet.
private struct PickerTally: View {
    let count: Int
    let drinks: Int
    @Environment(\.inkTheme) private var theme

    var body: some View {
        if count == 0 {
            Text(L10n.tr("圈几样你家有的"))
                .font(InkFont.item(16))
                .foregroundStyle(theme.inkSoft)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                CountText("圈了 {0} 样", count: count, numberFont: InkFont.hand(27), numberColor: theme.ink)
                Text(verbatim: " · ").foregroundStyle(theme.inkSoft)
                if drinks == 0 {
                    Text(L10n.tr("还调不出")).foregroundStyle(theme.inkSoft)
                } else {
                    CountText("能调 {0} 杯", count: drinks, numberFont: InkFont.hand(27), numberColor: theme.accent)
                }
            }
            .font(InkFont.item(16))
            .foregroundStyle(theme.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([L10n.count("圈了 {0} 样", count), drinks == 0 ? L10n.tr("还调不出") : L10n.count("能调 {0} 杯", drinks)]
                .joined(separator: L10n.clauseSeparator))
        }
    }
}

/// One bottle on the shelf. Tapping circles it in red, like marking a menu with a pen.
///
/// Equatable on what it shows, so a tap redraws only the bottle that changed, not the whole shelf.
/// `toggle` is left out of the comparison: it only writes through the selection binding,
/// so a closure kept from an earlier render still acts on the current selection.
struct PickerTile: View, Equatable {
    let ingredient: Ingredient
    let isSelected: Bool
    /// How long the circle waits before it is drawn, when a preset circles several in turn.
    let delay: Double
    let toggle: (IngredientID) -> Void
    @Environment(\.inkTheme) private var theme

    nonisolated static func == (a: PickerTile, b: PickerTile) -> Bool {
        a.isSelected == b.isSelected && a.ingredient == b.ingredient
    }

    var body: some View {
        Button { toggle(ingredient.id) } label: {
            VStack(spacing: 4) {
                BottleIllustration(ingredient)
                    .frame(width: 42, height: 70)
                    .frame(width: 76, height: 94)
                    .background {
                        HandCircle(progress: isSelected ? 1 : 0, color: theme.accent, seed: InkRandom.hash(ingredient.id.rawValue))
                            .frame(width: 66, height: 90)
                            .animation(.easeOut(duration: 0.35).delay(isSelected ? delay : 0), value: isSelected)
                    }
                // Long names wrap onto a second line at full size; tiles sit top-aligned, so bottles stay level.
                Text(ingredient.name)
                    .font(InkFont.item(15))
                    .foregroundStyle(isSelected ? theme.ink : theme.ink.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ingredient.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
