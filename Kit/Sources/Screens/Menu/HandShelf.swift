import Catalog
import Ink
import SwiftUI

/// A temporary basket, independent of the user's saved cabinet and substitutions.
struct HandShelf: View {
    let open: (Recipe) -> Void
    private let catalog = Catalog.shared
    private let shelf = RecipeShelf.edition
    @Environment(\.dismiss) private var dismiss
    @State private var picked = Set<IngredientID>()
    @State private var matches = RecipeShelf.Match()
    @State private var near = false
    @State private var choosing = false
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        InkScroll {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Button { dismiss() } label: {
                        Image("StudioBack").resizable().frame(width: 22, height: 22).frame(width: 44, height: 44)
                    }.accessibilityLabel(L10n.tr("返回"))
                    Spacer()
                    Text(L10n.tr("手边有什么？")).font(InkFont.body(19)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(L10n.tr("清空")) { update([]) }.font(InkFont.body(15)).foregroundStyle(theme.inkSoft)
                        .frame(minWidth: 44, minHeight: 44).disabled(picked.isEmpty)
                }
                HStack {
                    Text(L10n.tr("常用材料")).font(InkFont.body(19))
                    Spacer()
                    Button { choosing = true } label: {
                        Label(L10n.tr("全部原料"), systemImage: "magnifyingglass").labelStyle(.titleAndIcon)
                            .font(InkFont.body(15)).foregroundStyle(theme.accent).frame(minHeight: 44)
                    }.accessibilityIdentifier("hand.choose")
                }
                Divider()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: type.isAccessibilitySize ? 2 : 5), spacing: 12) {
                    ForEach(RecipeShelf.quick, id: \.self) { id in
                        if let ingredient = catalog[id], let key = CoastArt.motif(id.rawValue) ?? CoastArt.ingredient(id, in: catalog) {
                            Button { toggle(id) } label: {
                                VStack(spacing: 4) {
                                    FolioPlate(key).frame(height: 69)
                                        .background {
                                            if picked.contains(id) {
                                                RadialGradient(colors: [theme.accent.opacity(0.14), .clear], center: .center, startRadius: 6, endRadius: 36)
                                            }
                                        }
                                        .overlay(alignment: .topTrailing) {
                                            if picked.contains(id) {
                                                Image(systemName: "checkmark.circle.fill").background(theme.paper, in: Circle())
                                            }
                                        }
                                    Text(verbatim: ingredient.name).font(InkFont.body(13))
                                        .foregroundStyle(picked.contains(id) ? theme.accent : theme.ink)
                                }.frame(maxWidth: .infinity).contentShape(.rect)
                            }
                            .accessibilityAddTraits(picked.contains(id) ? .isSelected : [])
                            .accessibilityIdentifier("hand." + id.rawValue)
                        }
                    }
                }
                if !picked.isEmpty {
                    WordFlow(spacing: 6) {
                        ForEach(picked.sorted(), id: \.self) { id in
                            Button { toggle(id) } label: {
                                Text(verbatim: (catalog[id]?.name ?? id.rawValue) + " ×")
                                    .font(InkFont.body(14)).padding(.horizontal, 11).padding(.vertical, 7)
                                    .background(theme.ink.opacity(0.07), in: Capsule()).frame(minHeight: 40)
                            }
                        }
                    }
                }
                Text(L10n.tr("只看必需材料，不计冰块、装饰和用量。")).font(InkFont.caption()).foregroundStyle(theme.inkSoft)
                FolioRule()
                if !picked.isEmpty {
                    HStack {
                        tab(false, L10n.tr("材料齐了"), matches.ready.count)
                        tab(true, L10n.tr("只差一样"), matches.near.count)
                    }.overlay(alignment: .bottom) { Divider() }.padding(.top, -9)
                    let list = near ? matches.near : matches.ready
                    if list.isEmpty {
                        Text(L10n.tr("没有符合条件的酒谱")).font(InkFont.item()).foregroundStyle(theme.inkSoft)
                            .frame(maxWidth: .infinity).padding(.vertical, 26)
                    } else if list.count == 1, let recipe = list.first, !type.isAccessibilitySize {
                        single(recipe)
                    } else {
                        ShelfGrid(recipes: list, catalog: catalog, missing: near ? matches.missing : [:], open: open)
                    }
                } else {
                    Button { update(["gin", "tonic_water"]) } label: {
                        VStack {
                            FolioPlate("gin_tonic").frame(height: 146)
                            Text(verbatim: [catalog["gin"]?.name, catalog["tonic_water"]?.name].compactMap { $0 }.joined(separator: " + ") + " ↗︎")
                                .font(InkFont.item()).foregroundStyle(theme.accent)
                        }.frame(maxWidth: .infinity)
                    }
                }
            }.padding(.horizontal, 19).padding(.vertical, 8).frame(maxWidth: 780).frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain).foregroundStyle(theme.ink).background(PaperBackground())
        #if os(iOS)
        .toolbarVisibility(.hidden, for: .navigationBar)
        #endif
        .sheet(isPresented: $choosing) {
            IngredientSelection(draft: picked, ingredients: shelf.ingredients.compactMap { catalog[$0] }, apply: update)
        }
    }

    private func single(_ recipe: Recipe) -> some View {
        ZStack(alignment: .topTrailing) {
            Button { open(recipe) } label: {
                HStack(spacing: 16) {
                    FolioDrink(recipe: recipe).frame(maxWidth: .infinity).frame(height: 190)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(verbatim: recipe.name).font(InkFont.body(23))
                        OriginalName(recipe.name, original: recipe.nameEn).font(InkFont.english(23)).foregroundStyle(theme.inkSoft)
                        if near, let missing = matches.missing[recipe.id], let ingredient = catalog[missing] {
                            Text(L10n.tr("还差{0}", ingredient.name)).foregroundStyle(theme.accent)
                        } else {
                            Text(verbatim: recipe.studioCaption)
                        }
                        Text(verbatim: L10n.tr("看配方") + " ↗︎").foregroundStyle(theme.accent).padding(.top, 8)
                    }.font(InkFont.body(15)).frame(maxWidth: .infinity, alignment: .leading)
                }.contentShape(.rect)
            }.accessibilityIdentifier("shelf.recipe." + recipe.id)
            StudioPlay(recipe: recipe, catalog: catalog, open: open)
        }.padding(.bottom, 10).overlay(alignment: .bottom) { Divider() }
    }

    private func tab(_ value: Bool, _ title: String, _ count: Int) -> some View {
        Button { near = value } label: {
            Text(verbatim: title + "  " + String(count)).font(InkFont.body(16))
                .frame(minHeight: 44)
                .foregroundStyle(near == value ? theme.accent : theme.ink)
                .overlay(alignment: .bottom) { if near == value { theme.accent.frame(height: 1.5) } }
                .frame(maxWidth: .infinity).contentShape(.rect)
        }
        .accessibilityAddTraits(near == value ? .isSelected : [])
        .accessibilityIdentifier(value ? "hand.near" : "hand.ready")
    }

    private func toggle(_ id: IngredientID) { update(picked.symmetricDifference([id])) }

    private func update(_ set: Set<IngredientID>) {
        picked = set
        matches = shelf.match(set)
        near = matches.ready.isEmpty && !matches.near.isEmpty
    }
}

private struct IngredientSelection: View {
    @State var draft: Set<IngredientID>
    let ingredients: [Ingredient]
    let apply: (Set<IngredientID>) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkTheme) private var theme

    var body: some View {
        NavigationStack {
            let key = L10n.searchKey(query)
            List(ingredients.filter { key.isEmpty || $0.searchNames.contains { L10n.searchKey($0).contains(key) } }) { item in
                Button {
                    draft.formSymmetricDifference([item.id])
                } label: {
                    HStack {
                        Text(verbatim: item.name).font(InkFont.item(17))
                        Spacer()
                        if draft.contains(item.id) { Image(systemName: "checkmark").foregroundStyle(theme.accent) }
                    }.contentShape(.rect)
                }
                .accessibilityAddTraits(draft.contains(item.id) ? .isSelected : [])
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain).scrollContentBackground(.hidden).background(PaperBackground())
            .searchable(text: $query, prompt: Text(L10n.tr("搜索材料")))
            .navigationTitle(L10n.tr("选择材料"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L10n.tr("取消")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(L10n.tr("完成")) { apply(draft); dismiss() } }
            }
        }
    }
}

struct HandLink: View {
    let open: (Recipe) -> Void
    @Environment(\.inkTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        NavigationLink {
            HandShelf(open: open)
        } label: {
            HStack(spacing: 12) {
                if !type.isAccessibilitySize {
                    HStack(alignment: .bottom, spacing: -14) {
                        FolioPlate("i0").frame(width: 38, height: 65)
                        FolioPlate("i8").frame(width: 34, height: 52).rotationEffect(.degrees(9))
                        FolioPlate("i12").frame(width: 44, height: 40)
                    }.accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.tr("手边有什么？")).font(InkFont.body(19))
                    Text(L10n.tr("选几样原料，看看能调什么")).font(InkFont.body(14)).foregroundStyle(theme.inkSoft)
                }
                Spacer(minLength: 0)
                Image("StudioArrow").resizable().frame(width: 20, height: 20)
            }.frame(minHeight: 83).contentShape(.rect)
        }.buttonStyle(.plain).foregroundStyle(theme.ink).accessibilityIdentifier("hand.open")
    }
}
