import Catalog
import Engine
import Ink
import SwiftUI

/// One collection on its own page, pushed from its cover on 酒单: the cover's still life drawn large,
/// a line about it, then its drinks printed like the menu, the ones you can make tonight first.
public struct MenuCollectionScreen: View {
    public struct Model: Sendable {
        let shelf: MenuScreen.Shelf
        let catalog: Catalog

        /// Taken from the menu so the page shows the same drinks and the same cover the reader just tapped; the
        /// favourites' page also needs the `favorites` the menu was given.
        /// Nil when the collection is no longer on the menu (the catalog or cabinet changed): pop back rather than show a blank page.
        public init?(id: MenuCollection.ID, menu: MenuScreen.Model, favorites: Set<String> = []) {
            let shelf = id == MenuCollection.favoritesID ? menu.favoritesShelf(favorites) : menu.shelves.first { $0.collection.id == id }
            guard let shelf else { return nil }
            self.shelf = shelf
            catalog = menu.catalog
        }
    }

    public struct Actions {
        public var open: (Recipe) -> Void

        public init(open: @escaping (Recipe) -> Void) {
            self.open = open
        }
    }

    let model: Model
    let actions: Actions
    @Environment(\.inkTheme) private var theme

    public init(model: Model, actions: Actions) {
        self.model = model
        self.actions = actions
    }

    private var collection: MenuCollection { model.shelf.collection }

    public var body: some View {
        let ready = model.shelf.drinks.filter(\.canMake)
        let rest = model.shelf.drinks.filter { !$0.canMake }
        InkScroll {
            MenuColumn {
                hero
                titleBlock.padding(.top, 6)
                if !ready.isEmpty { segment(L10n.tr("现在就能调"), english: "Ready tonight", drinks: ready) }
                if !rest.isEmpty { segment(L10n.tr("还差材料"), english: "Still to stock", drinks: rest) }
                Color.clear.frame(height: 40)
            }
            .padding(.horizontal, 22)
        }
        .background(PaperBackground())
    }

    @ViewBuilder private func segment(_ title: String, english: String, drinks: [DrinkSummary]) -> some View {
        MenuSectionHeader(title, english: english, count: drinks.count)
            .padding(.top, 30)
            .padding(.bottom, MenuLines.headingGap)
        MenuLines(drinks: drinks, catalog: model.catalog, open: actions.open)
    }

    private var hero: some View {
        ZStack {
            ColorWash(hex: collection.wash, seed: InkRandom.hash(collection.id))
                .frame(width: 236, height: 206)
                .offset(x: 12, y: 14)
            MenuDrinkStack(model.shelf.cover.map(\.recipe))
                .frame(width: 280, height: 230)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(collection.title)
                .font(InkFont.title(32))
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            if L10n.showsEnglishEcho(collection.english, title: collection.title) {
                // Decoration beside the title, not read aloud.
                Text(collection.english).font(InkFont.english(20)).foregroundStyle(theme.inkSoft).accessibilityHidden(true)
            }
            Text(collection.note)
                .font(InkFont.body(17))
                .foregroundStyle(theme.ink.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }
}
