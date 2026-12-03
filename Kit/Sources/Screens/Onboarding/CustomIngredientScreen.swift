import Catalog
import Ink
import SwiftUI

/// Editable fields for an ingredient the catalog does not have.
public struct CustomIngredientDraft: Hashable, Sendable {
    /// Longer names no longer fit a shelf tile or a scan row.
    public static let maxNameLength = 40

    public var name: String
    /// Always the parent's kind when there is a parent (`choose(kind:)`).
    public var kind: IngredientKind
    /// Catalog ingredient this one counts as, so recipes calling for it can match. Always a built-in one: the store
    /// resolves parents against the built-in catalog only, so a custom parent would be dropped on the next read.
    public var parent: IngredientID?
    public var alcoholPercent = ""
    public var alcoholByVolume: Double? { L10n.decimal(alcoholPercent).map { $0 / 100 } }

    public init(name: String = "", kind: IngredientKind = .spirit, parent: IngredientID? = nil, abv: Double? = nil) {
        self.name = name
        self.kind = kind
        self.parent = parent
        alcoholPercent = abv.map { ($0 * 100).formatted(.number.grouping(.never).locale(L10n.locale)) } ?? ""
    }

    /// A draft for `name` that already counts as what the name points to: "桂花金酒" counts as 金酒.
    public init(suggesting name: String, catalog: Catalog) {
        let parent = Self.likelyParent(of: name, in: catalog)
        self.init(name: name, kind: parent?.kind ?? .spirit, parent: parent?.id)
    }

    public var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var isTooLong: Bool { trimmedName.count > Self.maxNameLength }
    public var isValid: Bool { !trimmedName.isEmpty && !isTooLong && (alcoholPercent.isEmpty || alcoholByVolume.map { $0.isFinite && (0...1).contains($0) } == true) }

    /// A parent is always the same kind of thing, so another kind leaves "相当于" at 都不是.
    public mutating func choose(kind: IngredientKind) {
        if kind != self.kind { parent = nil; alcoholPercent = "" }
        self.kind = kind
    }

    /// The ingredient to store. Kind, drawing and strength follow the parent when there is one, which also mends
    /// ingredients saved before the kind was kept in step with it.
    public func makeIngredient(id: IngredientID, catalog: Catalog) -> Ingredient {
        let parent = parent.flatMap { catalog[$0] }
        let look = parent.map { ($0.vessel, $0.color) } ?? kind.customLook
        return Ingredient(id: id, name: trimmedName, nameEn: "", kind: parent?.kind ?? kind, parent: parent?.id, abv: alcoholByVolume ?? parent?.abv,
                          vessel: look.0, color: look.1)
    }

    /// The built-in ingredient whose name, English name or alias appears in `name`.
    ///
    /// The longest term wins. Between terms of the same length, the one nearer the end wins, since a Chinese
    /// compound ends on what the thing is: "自制咖啡糖浆" is a 糖浆, not a 咖啡. Latin terms only count as whole
    /// words, so "Ginger" is not a gin.
    static func likelyParent(of name: String, in catalog: Catalog) -> Ingredient? {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return nil }
        var best: (ingredient: Ingredient, length: Int, end: Int)?
        for ingredient in catalog.ingredients.values where !ingredient.id.isCustom {
            for term in [ingredient.name, ingredient.nameEn] + ingredient.aliases {
                let term = term.lowercased()
                // One character ("糖") would match far too much.
                guard term.count >= 2, let end = lastMatchEnd(of: term, in: text) else { continue }
                if let current = best {
                    let rank = (term.count, end), currentRank = (current.length, current.end)
                    if rank < currentRank || (rank == currentRank && current.ingredient.id <= ingredient.id) { continue }
                }
                best = (ingredient, term.count, end)
            }
        }
        return best?.ingredient
    }

    /// Where the last whole-word occurrence of `term` ends in `text`, counted in characters.
    private static func lastMatchEnd(of term: String, in text: String) -> Int? {
        func isLatinLetter(_ character: Character?) -> Bool { character.map { $0.isASCII && $0.isLetter } ?? false }
        var end: Int?
        var searchStart = text.startIndex
        while let range = text.range(of: term, range: searchStart..<text.endIndex) {
            let before = range.lowerBound > text.startIndex ? text[text.index(before: range.lowerBound)] : nil
            let after = range.upperBound < text.endIndex ? text[range.upperBound] : nil
            let runsOn = (isLatinLetter(term.first) && isLatinLetter(before)) || (isLatinLetter(term.last) && isLatinLetter(after))
            if !runsOn { end = text.distance(from: text.startIndex, to: range.upperBound) }
            searchStart = text.index(after: range.lowerBound)
        }
        return end
    }
}

/// "添一样新材料" — name it, then say what it counts as. When the name points to nothing, the kind comes first
/// and suggests what it might count as. The cabinet's picker and the recipe's ingredient picker both open it, so its words
/// fit either.
///
/// Swipe-to-dismiss is held back once the draft has changed, so an accidental swipe loses nothing.
public struct CustomIngredientScreen: View {
    public struct Model: Sendable {
        public var catalog: Catalog

        public init(catalog: Catalog) { self.catalog = catalog }
    }

    public struct Actions {
        public var save: () -> Void
        public var cancel: () -> Void
        /// The name is already in the catalog: add that ingredient instead and close.
        public var useExisting: (IngredientID) -> Void

        public init(save: @escaping () -> Void, cancel: @escaping () -> Void, useExisting: @escaping (IngredientID) -> Void) {
            self.save = save
            self.cancel = cancel
            self.useExisting = useExisting
        }
    }

    /// What a name points to in the catalog.
    private struct NameLookup {
        /// The ingredient that already goes by this name.
        var twin: Ingredient?
        /// The ingredient the name suggests it counts as.
        var guess: Ingredient?
    }

    let model: Model
    let actions: Actions
    @Binding var draft: CustomIngredientDraft
    @State private var parentQuery = ""
    /// Once the user picks what it counts as, renaming stops re-guessing it.
    @State private var pickedParent = false
    @State private var original: CustomIngredientDraft
    // Every keystroke redraws the page; these only recompute when their own text changes.
    @State private var nameLookup = Memo<String, NameLookup>()
    @State private var parentSearch = Memo<String, (items: [Ingredient], miss: String?)>()
    @Environment(\.inkTheme) private var theme

    /// Start from `CustomIngredientDraft(suggesting:catalog:)` to have "相当于" filled in from the name.
    /// `parentQuery` only seeds the "相当于" search (useful for previews).
    public init(model: Model, draft: Binding<CustomIngredientDraft>, actions: Actions, parentQuery: String = "") {
        self.model = model
        _draft = draft
        self.actions = actions
        _original = State(initialValue: draft.wrappedValue)
        _parentQuery = State(initialValue: parentQuery)
    }

    private var catalog: Catalog { model.catalog }
    private var parent: Ingredient? { draft.parent.flatMap { catalog[$0] } }

    private func lookUp(_ name: String) -> NameLookup {
        nameLookup(name) { name in
            NameLookup(twin: PickerSearch.exactMatch(name, in: catalog), guess: CustomIngredientDraft.likelyParent(of: name, in: catalog))
        }
    }

    public var body: some View {
        let lookup = lookUp(draft.trimmedName)
        InkScroll {
            VStack(alignment: .leading, spacing: 0) {
                header
                nameField(twin: lookup.twin).padding(.top, 26)
                // Nothing to relate until there is a name. A name that points somewhere leads with that guess;
                // one that points nowhere asks the kind first and draws suggestions from it.
                if !draft.trimmedName.isEmpty {
                    if let guess = lookup.guess {
                        parentPicker(guess: guess).padding(.top, 30)
                        if draft.parent == nil { kindPicker.padding(.top, 30) }
                    } else {
                        kindPicker.padding(.top, 30)
                        parentPicker(guess: nil).padding(.top, 30)
                    }
                }
                if [.spirit, .liqueur, .wine, .bitters].contains(draft.kind) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.tr("酒精度（%，选填）")).font(InkFont.item(17))
                        UnderlineField("40", text: $draft.alcoholPercent, label: L10n.tr("酒精度（%，选填）"), font: InkFont.body(18))
                            .accessibilityIdentifier("ingredient.abv")
                        if !draft.alcoholPercent.isEmpty, draft.alcoholByVolume.map({ $0.isFinite && (0...1).contains($0) }) != true {
                            note(L10n.tr("请输入 0 到 100 之间的酒精度。"))
                        }
                    }.padding(.top, 26)
                }
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 22)
        }
        .scrollDismissesKeyboard(.immediately)
        .inkBottomBar { saveBar(twin: lookup.twin) }
        .sheetCloseButton(actions.cancel)
        .background(PaperBackground())
        .interactiveDismissDisabled(draft != original)
        .onChange(of: draft.name) {
            guard !pickedParent else { return }
            let guess = lookUp(draft.trimmedName).guess
            draft.parent = guess?.id
            if let guess { draft.kind = guess.kind }
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            PageHeader(L10n.tr("添一样新材料"), subtitle: L10n.tr("材料库里找不到的，在这里记上。"))
            Spacer(minLength: 0)
            let look = parent.map { ($0.vessel, $0.color) } ?? draft.kind.customLook
            ZStack {
                ColorWash(hex: look.1, seed: 33).frame(width: 84, height: 84).offset(x: 4, y: 8)
                BottleIllustration(vessel: look.0, color: look.1, seed: 34).frame(width: 50, height: 84)
            }
            .accessibilityHidden(true)
        }
    }

    private func nameField(twin: Ingredient?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            MenuSectionTitle(title: L10n.tr("名字"), english: "Name")
            UnderlineField(L10n.tr("比如：自泡青梅酒"), text: $draft.name, label: L10n.tr("名字"), font: InkFont.title(23),
                           focusOnAppear: original.name.isEmpty)
                .submitLabel(.done)
            if draft.isTooLong {
                note(L10n.tr("名字短一点，{0} 个字以内就好。", CustomIngredientDraft.maxNameLength))
            } else if let twin {
                note(L10n.tr("材料库里已经有「{0}」了，不用再添。", twin.name))
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(InkFont.caption(13))
            .foregroundStyle(theme.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func parentPicker(guess: Ingredient?) -> some View {
        let options = parentOptions(guess: guess)
        return VStack(alignment: .leading, spacing: 8) {
            MenuSectionTitle(title: L10n.tr("相当于"), english: "Counts as")
            Text(verbatim: parent.map { L10n.tr("要用「{0}」的配方，也用得上它。", $0.name) } ?? L10n.tr("都不是的话，只有写明要它的配方才用得上。"))
                .font(InkFont.caption(14))
                .foregroundStyle(theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            InkSearchField(L10n.tr("搜索材料库"), text: $parentQuery, label: L10n.tr("搜索相当于的材料"), identifier: "ingredient.parent-search")
                .padding(.top, 2)
            if let miss = options.miss {
                note(miss).padding(.top, 4)
            }
            choices {
                ForEach(options.items) { option in
                    CircleChoice(option.name, selected: draft.parent == option.id) { pick(option) }
                }
                CircleChoice(L10n.tr("都不是"), selected: draft.parent == nil) { pick(nil) }
            }
            .padding(.top, 4)
        }
    }

    private func pick(_ option: Ingredient?) {
        pickedParent = true
        draft.parent = option?.id
        if let option { draft.kind = option.kind }
    }

    /// The chosen parent, then search results. With no search: the guess and its shelf neighbours, or, with no
    /// guess, the shelf items of the chosen kind. Only built-in ingredients, like `CustomIngredientDraft.parent`.
    /// Tapping a choice never reshuffles the list it is in.
    private func parentOptions(guess: Ingredient?) -> (items: [Ingredient], miss: String?) {
        let query = parentQuery.trimmingCharacters(in: .whitespaces)
        let base: [Ingredient], miss: String?
        if query.isEmpty {
            let shelves = PickerGroup.defaultGroups(catalog: catalog).flatMap(\.items)
            let kind = guess?.kind ?? draft.kind
            base = [guess].compactMap { $0 } + shelves.filter { $0.kind == kind }
            miss = nil
        } else {
            (base, miss) = parentSearch(query) { Self.parentMatches(for: $0, in: catalog) }
        }
        let chosen = parent.flatMap { parent in base.contains { $0.id == parent.id } ? nil : parent }
        var seen = Set<IngredientID>()
        let items = ([chosen].compactMap { $0 } + base).filter { seen.insert($0.id).inserted }.prefix(6)
        return (Array(items), miss)
    }

    /// Built-in ingredients matching `query`, and what to say when there are none. The user's own ingredients turn up
    /// in the search but can't be chosen, so finding only those says so rather than "not in the library".
    static func parentMatches(for query: String, in catalog: Catalog) -> (items: [Ingredient], miss: String?) {
        let found = PickerSearch.search(query, in: catalog).items
        let items = found.filter { !$0.id.isCustom }
        guard items.isEmpty else { return (items, nil) }
        return (items, found.first.map { L10n.tr("「{0}」是你自己添的，这里只能选材料库自带的。", $0.name) }
            ?? L10n.tr("材料库里没有「{0}」，换个叫法，或者选「都不是」。", query))
    }

    private var kindPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            MenuSectionTitle(title: L10n.tr("种类"), english: "Kind")
            choices {
                ForEach(IngredientKind.allCases, id: \.self) { kind in
                    CircleChoice(kind.customLabel, selected: draft.kind == kind) { draft.choose(kind: kind) }
                }
            }
        }
    }

    /// Circle-able words that wrap like a sentence. `CircleChoice` pads its words by 14, so pulling the row out
    /// by as much sets the first word of each line on the page margin.
    private func choices(@ViewBuilder _ content: () -> some View) -> some View {
        FlowLayout(spacing: 0, lineSpacing: 2) { content() }
            .padding(.horizontal, -14)
    }

    // MARK: Bar

    @ViewBuilder private func saveBar(twin: Ingredient?) -> some View {
        if let twin, !draft.isTooLong {
            ButtonPair {
                Button { actions.useExisting(twin.id) } label: {
                    Text(L10n.tr("就用「{0}」", twin.name)).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
                }
            } secondary: {
                Button(action: actions.save) { Text(L10n.tr("还是新添一样")).frame(maxWidth: .infinity) }
            }
        } else {
            Button(action: actions.save) { Text(L10n.tr("保存")).frame(maxWidth: .infinity) }
                .buttonStyle(.ink)
                .disabled(!draft.isValid)
        }
    }
}

private extension IngredientKind {
    /// Words for the kind of thing, kept apart from catalog names: 糖浆 is an ingredient, so the kind is 糖浆和蜜.
    var customLabel: String {
        switch self {
        case .spirit: L10n.tr("基酒")
        case .liqueur: L10n.tr("利口酒")
        case .wine: L10n.tr("葡萄酒")
        case .bitters: L10n.tr("苦精")
        case .soda: L10n.tr("汽水")
        case .juice: L10n.tr("果汁")
        case .syrup: L10n.tr("糖浆和蜜")
        case .dairy: L10n.tr("奶和蛋")
        case .fruit: L10n.tr("水果")
        case .herb: L10n.tr("香草")
        case .pantry: L10n.tr("调料")
        case .tea: L10n.tr("茶饮")
        }
    }

    /// Default drawing for a custom ingredient with no parent to borrow from.
    var customLook: (VesselShape, String) {
        switch self {
        case .spirit: (.tallBottle, "#D9E4DE")
        case .liqueur: (.squatBottle, "#C7843A")
        case .wine: (.wineBottle, "#7A2433")
        case .bitters: (.dasher, "#8C3B1F")
        case .soda: (.can, "#9CC5D6")
        case .juice: (.carton, "#F2C14E")
        case .syrup: (.syrupBottle, "#D99A4E")
        case .dairy: (.carton, "#EFE6D2")
        case .fruit: (.fruit, "#C5D86D")
        case .herb: (.leaf, "#5E9B4C")
        case .pantry: (.jar, "#C9A27A")
        case .tea: (.smallBottle, "#D8D28A")
        }
    }
}
