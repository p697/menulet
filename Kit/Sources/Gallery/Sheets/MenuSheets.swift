import Catalog
import Engine
import Ink
import Screens
import SwiftUI

enum MenuSheets {
    @MainActor static var all: [GallerySheet] {
        [
            GallerySheet("menu") { Phone(height: 3000) { MenuPreview() } },
            GallerySheet("menu-filtered") { Phone { MenuPreview(family: .rum) } },
            GallerySheet("menu-collection") { Phone(height: 3000) { CollectionPreview(id: MenuCollection.classics.id) } },
            // Every alcohol-free drink, though the menu itself leaves them off.
            GallerySheet("menu-collection-alcohol-free") { Phone(height: 3000) { CollectionPreview(id: MenuCollection.alcoholFree.id) } },
            // Every favourite, makeable or not; a favourite version stands for its drink.
            GallerySheet("menu-collection-favorites") {
                Phone(height: 1600) { CollectionPreview(id: MenuCollection.favoritesID, favorites: MenuPreview.favorites) }
            },
            GallerySheet("search") { Phone(height: 1100) { SearchPreview() } },
            GallerySheet("search-results") { Phone { SearchPreview(query: "青柠") } },
            GallerySheet("search-occasion") { Phone { SearchPreview(query: "夏天") } },
            // Several ingredients at once, and the same written without a space.
            GallerySheet("search-words") { Phone { SearchPreview(query: "金酒 青柠") } },
            GallerySheet("search-words-joined") { Phone { SearchPreview(query: "金酒青柠") } },
            // The hurricane's umbrella, the tallest garnish, on the first line under the heading.
            GallerySheet("search-tall-garnish") { Phone(height: 600) { SearchPreview(query: "蓝色夏威夷") } },
            GallerySheet("menu-name-wrap") { Phone(height: 520) { NameWrapPreview() } },
            GallerySheet("search-empty") { Phone { SearchPreview(query: "桂花酿") } },
            GallerySheet("menu-empty-cabinet") { Phone(height: 3000) { MenuPreview(drinks: emptyCabinet, cabinetIsEmpty: true) } },
            // A cabinet that makes a few drinks, or none yet: the next bottle under the day's drink.
            GallerySheet("menu-few") { Phone(height: 1300) { MenuPreview(pantry: ["gin", "campari", "tonic_water"]) } },
            GallerySheet("menu-none-ready") { Phone(height: 1300) { MenuPreview(pantry: ["campari", "lemon_juice"]) } },
            GallerySheet("menu-long-names") { Phone(height: 3000) { MenuPreview(drinks: longNames, family: .vodka) } },
            // Favourites lead the collections after the cabinet's own cover; the last drink logged highly can be made again.
            GallerySheet("menu-favorites") { Phone(height: 1300) { MenuPreview(favorites: MenuPreview.favorites, replaying: "negroni") } },
            // Accessibility text: the drawing steps up above the words on the card, and out of the notes.
            GallerySheet("menu-large-text") {
                Phone(height: 2200) { MenuPreview(pantry: ["gin", "campari", "tonic_water"]).dynamicTypeSize(.accessibility3) }
            },
            GallerySheet("menu-empty-cabinet-large-text") {
                Phone(height: 1600) { MenuPreview(drinks: emptyCabinet, cabinetIsEmpty: true).dynamicTypeSize(.accessibility3) }
            },
        ]
    }

    /// Nothing at home: no ticks, no rings.
    static var emptyCabinet: [DrinkSummary] {
        MenuBuilder(catalog: Sample.catalog).menu(for: Pantry(), on: Sample.date).all
    }

    /// The vodka drinks renamed to the longest names a menu is likely to carry.
    static var longNames: [DrinkSummary] {
        let names: [String: (String, String)] = [
            "white_russian": ("白色俄罗斯加一份燕麦奶", "White Russian with Oat Milk"),
            "espresso_martini": ("浓缩咖啡马天尼", "Espresso Martini, Double Shot"),
            "jasmine_breeze": ("茉莉晚风配青柠与苏打", "Jasmine Breeze Highball"),
        ]
        return Sample.menu.all.map { drink in
            guard let (name, english) = names[drink.id] else { return drink }
            let r = drink.recipe
            let renamed = Recipe(id: r.id, name: name, nameEn: english, tagline: r.tagline, story: r.story, base: r.base,
                                 items: r.items, method: r.method, glass: r.glass, ice: r.ice, garnish: r.garnish, steps: r.steps,
                                 tips: r.tips, flavors: r.flavors, occasions: r.occasions, difficulty: r.difficulty, look: r.look,
                                 source: r.source)
            return DrinkSummary(recipe: renamed, strength: drink.strength, missing: drink.missing, usesSubstitute: drink.usesSubstitute)
        }
    }
}

struct MenuPreview: View {
    var drinks = Sample.menu.all
    var cabinetIsEmpty = false
    var family: DrinkFamily?
    var nextBottle: BottleSuggestion?
    var favorites: Set<String> = []
    /// A drink logged highly, made again from its snapshot.
    var replaying: String?

    init(drinks: [DrinkSummary] = Sample.menu.all, cabinetIsEmpty: Bool = false, family: DrinkFamily? = nil,
         favorites: Set<String> = [], replaying: String? = nil) {
        self.drinks = drinks
        self.cabinetIsEmpty = cabinetIsEmpty
        self.family = family
        self.favorites = favorites
        self.replaying = replaying
    }

    /// The menu for a small cabinet, with its best next bottle.
    init(pantry: Set<IngredientID>) {
        drinks = MenuBuilder(catalog: Sample.catalog).menu(for: Pantry(owned: pantry), on: Sample.date).all
        nextBottle = NextBottleAdvisor(catalog: Sample.catalog).suggestions(for: Pantry(owned: pantry)).first
    }

    /// A few hearted drinks: two the sample bar makes, one it doesn't, and an alcohol-free one kept off the menu.
    static let favorites: Set<String> = ["mojito", "espresso_martini", "negroni", "shirley_temple"]

    var body: some View {
        let ready = MenuBuilder.featuring(MenuBuilder.naturalOrder(drinks.filter(\.canMake)), on: Sample.date)
        MenuScreen(
            model: Self.model(drinks),
            tonight: .init(date: Sample.date, ready: ready, almost: drinks.filter { $0.missing.count == 1 }, cabinetIsEmpty: cabinetIsEmpty,
                           nextBottle: nextBottle),
            actions: .init(open: { _ in }, openCollection: { _ in }, openTonight: {}, setUpCabinet: {}),
            family: family,
            favorites: favorites,
            lastLiked: replaying.flatMap(Sample.catalog.recipe).map { MenuBuilder(catalog: Sample.catalog).summary(for: $0, pantry: Sample.pantry) }
        )
    }

    /// A Chinese render shows the shelves in East Asian order, any other language in the rest of the world's.
    static func model(_ drinks: [DrinkSummary]) -> MenuScreen.Model {
        .init(drinks: drinks, offMenu: Sample.menu.nonAlcoholic, catalog: Sample.catalog, eastAsia: L10n.isChinese)
    }
}

struct SearchPreview: View {
    var query = ""

    var body: some View {
        SearchScreen(model: .init(drinks: Sample.menu.all, catalog: Sample.catalog), query: .constant(query), reportMissing: { _ in }) { _ in }
    }
}

struct CollectionPreview: View {
    let id: MenuCollection.ID
    var favorites: Set<String> = []

    var body: some View {
        if let model = MenuCollectionScreen.Model(id: id, menu: MenuPreview.model(Sample.menu.all), favorites: favorites) {
            MenuCollectionScreen(model: model, actions: .init(open: { _ in }))
        }
    }
}

/// Ticked names at narrowing widths, standing in for large text: the tick follows a name that fits and moves in front
/// of one that wraps.
struct NameWrapPreview: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach([360, 240, 190, 150] as [CGFloat], id: \.self) { width in
                MenuNameLine(name: "浓缩咖啡马天尼", english: "Espresso Martini", percent: 13, ticked: true)
                    .frame(width: width, alignment: .leading)
            }
        }
        .padding(22)
    }
}
