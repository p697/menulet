import Catalog
import Engine
import Ink
import SwiftUI

/// The editable drink list lives beside the artwork, not on a second detail page.
struct MenuDrinkManager: View {
    @Binding var menu: DrinkMenu
    let catalog: Catalog
    let actions: MenuStudio.Actions
    @Environment(\.inkTheme) private var theme
    @State private var editing = EditMode.inactive

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: actions.rename) {
                    Label(menu.displayTitle, systemImage: "pencil").lineLimit(1)
                }.accessibilityIdentifier("menu.rename")
                Spacer()
                Button(editing.isEditing ? L10n.tr("完成") : L10n.tr("排序")) {
                    withAnimation { editing = editing.isEditing ? .inactive : .active }
                }.disabled(menu.drinks.count < 2).accessibilityIdentifier("menu.reorder")
            }.font(InkFont.caption(14)).buttonStyle(.plain).foregroundStyle(theme.accent)
                .frame(minHeight: 44).padding(.horizontal, 18)
            List {
                ForEach(menu.drinks) { drink in
                    Button { actions.open(drink) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            MenuDrinkLine(drink: drink, catalog: catalog)
                            if menu.usesIngredients {
                                let resolved = drink.snapshot.catalog(merging: catalog)
                                let match = Matcher(catalog: resolved).match(drink.snapshot.recipe, pantry: menu.pantry)
                                if !match.canMake {
                                    Text(L10n.tr("还缺：{0}", match.missing.compactMap { resolved[$0]?.name }.joined(separator: L10n.listSeparator)))
                                        .font(InkFont.caption(12)).foregroundStyle(theme.accent)
                                } else if match.usesSubstitute {
                                    Text(L10n.tr("使用替代材料")).font(InkFont.caption(12)).foregroundStyle(theme.inkSoft)
                                }
                            }
                        }.padding(.vertical, 5).contentShape(.rect)
                    }.buttonStyle(.plain).accessibilityIdentifier("menu.drink.\(drink.snapshot.recipe.id)")
                }
                .onDelete { offsets in
                    var changed = menu
                    let removed = Set(offsets.map { changed.drinks[$0].id.uuidString })
                    changed.drinks.remove(atOffsets: offsets)
                    if var design = changed.design {
                        design.text = design.text.filter { !removed.contains($0.key) }
                        changed.design = design
                    }
                    menu = changed
                }
                .onMove { offsets, target in menu.drinks.move(fromOffsets: offsets, toOffset: target) }
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .environment(\.editMode, $editing)
            .accessibilityIdentifier("menu.drinks-inspector")
            Button(action: actions.add) {
                Label(L10n.tr("添加酒款"), systemImage: "plus").frame(maxWidth: .infinity)
            }.buttonStyle(.inkSecondary).padding(.horizontal, 18).padding(.bottom, 10)
                .accessibilityIdentifier("menu.add-drinks")
        }.foregroundStyle(theme.ink)
    }
}

public struct MenuDrinkLine: View {
    let drink: DrinkMenu.Drink
    let catalog: Catalog
    @Environment(\.inkTheme) private var theme
    public init(drink: DrinkMenu.Drink, catalog: Catalog) { self.drink = drink; self.catalog = catalog }
    public var body: some View {
        HStack(spacing: 15) {
            DrinkIllustration(drink.snapshot.recipe).frame(width: 46, height: 70).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(drink.snapshot.recipe.name).font(InkFont.item(19)).foregroundStyle(theme.ink)
                Text(drink.composition(in: catalog)).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft).lineLimit(2)
                if drink.snapshot.recipe.isPersonal {
                    Text(L10n.tr("特调")).font(InkFont.caption(11)).foregroundStyle(theme.accent)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let strength = drink.strength(in: catalog) {
                Text(L10n.tr("约 {0}%", strength.percent)).font(InkFont.caption(13)).foregroundStyle(theme.inkSoft)
            }
        }
    }
}
