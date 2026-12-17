import Catalog
import Engine
import Ink
import SwiftUI

struct ShelfFilm: Identifiable {
    let id: String
    let plan: MixingPlan

    init?(_ recipe: Recipe, catalog: Catalog) {
        let lines = Matcher(catalog: catalog).match(recipe, pantry: Pantry()).lines
        guard let plan = MixingPlan(recipe: recipe, lines: lines, catalog: catalog) else { return nil }
        self.plan = plan
        id = recipe.id
    }

    @MainActor func player(close: @escaping () -> Void) -> some View {
        NavigationStack { MixingPreviewScreen(plan: plan, close: close) }
    }
}

/// Each visible row owns just its plates. Compiling a storyboard waits for a tap.
struct ShelfGrid: View {
    let recipes: [Recipe]
    let catalog: Catalog
    var hints: [String: SearchHint] = [:]
    var missing: [String: IngredientID] = [:]
    let open: (Recipe) -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let count = type.isAccessibilitySize ? 1 : 2
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: count), spacing: 0) {
            ForEach(recipes.indices.lazy.map { ($0, recipes[$0]) }, id: \.1.id) { index, recipe in
                VStack(spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        Button { open(recipe) } label: {
                            VStack(spacing: 3) {
                                FolioDrink(recipe: recipe)
                                    .frame(maxWidth: .infinity, minHeight: 156, maxHeight: 166)
                                Text(verbatim: recipe.name)
                                    .font(InkFont.body(19)).fixedSize(horizontal: false, vertical: true)
                                if !recipe.nameEn.isEmpty && L10n.showsEnglishEcho(recipe.nameEn, title: recipe.name) {
                                    Text(verbatim: recipe.nameEn).font(InkFont.english(19))
                                        .foregroundStyle(theme.inkSoft).lineLimit(2)
                                }
                                if let id = missing[recipe.id], let ingredient = catalog[id] {
                                    Text(L10n.tr("还差{0}", ingredient.name)).font(InkFont.body(14))
                                        .foregroundStyle(theme.accent)
                                } else if let hint = hints[recipe.id] {
                                    switch hint {
                                    case .optional(let names):
                                        Text(verbatim: names.joined(separator: " · ")).font(InkFont.body(14))
                                            .foregroundStyle(theme.accent)
                                    case .tagline: Text(verbatim: recipe.tagline).font(InkFont.body(14)).lineLimit(2)
                                    }
                                } else {
                                    Text(verbatim: recipe.studioCaption)
                                        .font(InkFont.body(14)).foregroundStyle(theme.inkSoft)
                                }
                            }
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                            .padding(.horizontal, 7).contentShape(.rect)
                        }
                        .accessibilityIdentifier("shelf.recipe." + recipe.id)
                        StudioPlay(recipe: recipe, catalog: catalog, open: open)
                            .padding(.trailing, 2).offset(y: -3)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 10).padding(.bottom, 15)
                .overlay(alignment: .leading) {
                    if index % count != 0 { Rectangle().fill(theme.inkFaint.opacity(0.5)).frame(width: 0.5).padding(.vertical, 16) }
                }
                .overlay(alignment: .bottom) { Divider() }
            }
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink)
    }
}

struct ShelfChip: View {
    let title: String
    let selected: Bool
    let tap: () -> Void
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Button(action: tap) {
            Text(verbatim: title).font(InkFont.body(15))
                .foregroundStyle(selected ? theme.paper : theme.ink)
                .padding(.horizontal, 13).padding(.vertical, 8)
                .background(selected ? theme.ink : .clear, in: Capsule())
                .overlay(Capsule().stroke(theme.inkFaint, lineWidth: 0.5))
                .frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ShelfFilters: View {
    @State var draft: RecipeShelf.Filter
    let family: DrinkFamily?
    let includingZero: Bool
    let apply: (RecipeShelf.Filter) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let matches = RecipeShelf.edition.select(draft, family: family, includingZero: includingZero)
        VStack(spacing: 4) {
            HStack {
                Text(L10n.tr("筛选酒谱")).font(InkFont.body(21))
                Spacer()
                Button { dismiss() } label: { Image("StudioClose").resizable().frame(width: 22, height: 22).frame(width: 44, height: 44) }
                    .accessibilityLabel(L10n.tr("取消"))
            }
            InkScroll {
                VStack(alignment: .leading, spacing: 12) {
                    group(L10n.tr("口味"), [.refreshing, .fizzy, .fruity, .bitter, .sweet, .sour, .herbal, .creamy],
                          $draft.flavor, name: \.name)
                    group(L10n.tr("度数"), RecipeShelf.Band.allCases, $draft.band, name: \.title)
                    group(L10n.tr("做法"), [.build, .shake, .stir, .muddle, .layer],
                          $draft.method, name: \.name)
                    group(L10n.tr("难度"), [true, false], $draft.beginner) { $0 ? L10n.tr("新手友好") : L10n.tr("进阶") }
                }.padding(.vertical, 15)
            }
            HStack(spacing: 20) {
                Button(L10n.tr("重置")) { draft = .init() }.buttonStyle(.inkQuiet)
                Button {
                    apply(draft)
                    dismiss()
                } label: {
                    Text(verbatim: L10n.tr("查看 {0} 款", matches.count)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .font(InkFont.body(18)).frame(minHeight: 49)
                .foregroundStyle(theme.paper).background(theme.ink, in: RoundedRectangle(cornerRadius: 10))
                .disabled(matches.isEmpty).opacity(matches.isEmpty ? 0.5 : 1)
                .accessibilityIdentifier("shelf.apply")
            }.padding(.top, 6)
        }
        .padding(20).foregroundStyle(theme.ink).background(PaperBackground())
    }

    private func group<T: Hashable>(_ title: String, _ values: [T], _ selection: Binding<T?>,
                                    name: @escaping (T) -> String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title).font(InkFont.body(16))
            WordFlow(spacing: 7, lineSpacing: 2) {
                ForEach(values, id: \.self) { item in
                    let active = item == selection.wrappedValue
                    ShelfChip(title: name(item), selected: active) { selection.wrappedValue = active ? nil : item }
                }
            }
        }
    }
}
