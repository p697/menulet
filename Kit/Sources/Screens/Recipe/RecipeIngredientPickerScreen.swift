import Catalog
import Ink
import SwiftUI

/// The recipe editor's single-pick library. Present in a NavigationStack; the app owns creation and dismissal.
public struct RecipeIngredientPickerScreen: View {
    private enum Browse: CaseIterable {
        case quick, cabinet, categories

        var name: String {
            switch self {
            case .quick: L10n.tr("常用材料")
            case .cabinet: L10n.tr("我的酒柜")
            case .categories: L10n.tr("按分类")
            }
        }
    }

    let model: RecipeIngredientDiscovery
    let choose: (Ingredient) -> Void
    let create: () -> Void
    let reportMissing: (String) -> Void
    @Binding var query: String
    @State private var browse = Browse.quick
    @Environment(\.inkTheme) private var theme
    @ScaledMetric(relativeTo: .body) private var choiceInset: CGFloat = 12

    public init(model: RecipeIngredientDiscovery, query: Binding<String>, choose: @escaping (Ingredient) -> Void,
                create: @escaping () -> Void, reportMissing: @escaping (String) -> Void) {
        self.model = model
        _query = query
        self.choose = choose
        self.create = create
        self.reportMissing = reportMissing
    }

    private var isSearching: Bool { !L10n.searchKey(query).isEmpty }

    public var body: some View {
        List {
            if isSearching { searchResults }
            else {
                switch browse {
                case .quick:
                    if !model.recent.isEmpty {
                        Section(L10n.tr("最近选过")) { rows(model.recent) }
                    }
                    Section(L10n.tr("配方中常见")) { rows(model.common) }
                case .cabinet:
                    if model.cabinet.isEmpty {
                        Section {
                            Text(L10n.tr("酒柜还是空的，可以先按分类挑选材料。"))
                                .foregroundStyle(theme.inkSoft)
                            Button(L10n.tr("按分类")) { browse = .categories }
                        }
                    } else {
                        ForEach(model.categories, id: \.self) { kind in
                            let ingredients = model.cabinet.filter { $0.kind == kind }
                            if !ingredients.isEmpty { Section(kind.shortName) { rows(ingredients) } }
                        }
                    }
                case .categories:
                    ForEach(model.categories, id: \.self) { kind in
                        NavigationLink(value: kind) {
                            let ingredients = model.ingredients(in: kind)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(kind.shortName).foregroundStyle(theme.ink)
                                Text(ingredients.prefix(3).map(\.name).joined(separator: L10n.listSeparator))
                                    .font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).lineLimit(1)
                            }
                            .padding(.vertical, 3)
                        }
                        .accessibilityIdentifier("recipe.category.\(kind.rawValue)")
                    }
                }
            }
        }
        // Replacing the browsing scope starts at the top, even after a long cabinet scroll.
        .id(browse)
        .modifier(LibraryStyle())
        .safeAreaInset(edge: .top, spacing: 0) { if !isSearching { browseChoices } }
        .inkSearchBar(L10n.tr("材料名或品牌"), text: $query)
        .navigationTitle(L10n.tr("选一种材料"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        // Keep the bar preference on the complete page, outside List's identity and safe-area wrappers.
        .toolbarBackground(.hidden, for: .navigationBar)
        #endif
        .navigationDestination(for: IngredientKind.self) { kind in
            List {
                if isSearching { searchResults }
                else { rows(model.ingredients(in: kind)) }
            }
            .modifier(LibraryStyle())
            .paperBack()
            .navigationTitle(kind.shortName)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .inkSearchBar(L10n.tr("材料名或品牌"), text: $query)
            #if os(iOS)
            .toolbarBackground(.hidden, for: .navigationBar)
            #endif
        }
    }

    private var browseChoices: some View {
        InkScroll(.horizontal) {
            HStack(spacing: 0) {
                ForEach(Browse.allCases, id: \.self) { value in
                    CircleChoice(value.name, selected: browse == value) { browse = value }
                }
            }
            // The ink circles extend beyond the labels, including at larger text sizes.
            .padding(choiceInset)
        }
        .background(PaperBackground())
    }

    @ViewBuilder private var searchResults: some View {
        let found = model.search(query)
        if found.isEmpty {
            Section {
                Text(L10n.tr("材料库里还没有「{0}」", query.trimmingCharacters(in: .whitespacesAndNewlines)))
                    .foregroundStyle(theme.inkSoft)
                Button(L10n.tr("新建材料"), action: create)
                Button(L10n.tr("告诉我们缺什么")) { reportMissing(query.trimmingCharacters(in: .whitespacesAndNewlines)) }
            }
        } else {
            Section(L10n.tr("搜索结果")) { rows(found) }
        }
    }

    private func rows(_ ingredients: [Ingredient]) -> some View {
        ForEach(ingredients) { ingredient in
            Button { choose(ingredient) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ingredient.name).foregroundStyle(theme.ink)
                        OriginalName(ingredient.name, original: ingredient.nameEn)
                            .font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).accessibilityHidden(true)
                    }
                    Spacer(minLength: 0)
                    if model.owned.contains(ingredient.id) {
                        Image(systemName: "cabinet").foregroundStyle(theme.inkSoft).accessibilityHidden(true)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("recipe.ingredient.\(ingredient.id.rawValue)")
            .accessibilityLabel(ingredient.name)
            .accessibilityValue(model.owned.contains(ingredient.id) ? L10n.tr("在酒柜里") : "")
        }
    }
}

private struct LibraryStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(InkFont.body(16))
            .scrollContentBackground(.hidden)
            .paperScrollEdge()
            .background(PaperBackground())
            .scrollDismissesKeyboard(.interactively)
    }
}
