import Catalog
import Engine
import Ink
import Screens
import SwiftUI

enum MenuSheets {
    @MainActor static var all: [GallerySheet] {
        [
            GallerySheet("menu") { Phone { MenuPreview() } },
            // The month at the foot of the page: well under way, pale drinks and all, on the first of the next, and before the first glass ever.
            GallerySheet("today") { Phone { TodayPreview(poured: ["mojito", "negroni", "aviation", "blue_lagoon", "gin_tonic"], of: 10) } },
            GallerySheet("today-pale") { Phone { TodayPreview(poured: ["gin_tonic", "dry_martini", "daiquiri"], of: 10) } },
            GallerySheet("today-new-month") { Phone { TodayPreview(poured: ["negroni", "white_russian", "bramble", "mai_tai", "aviation", "mojito"], of: 9) } },
            GallerySheet("today-first") { Phone { TodayPreview(poured: [], of: 10) } },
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
            GallerySheet("menu-long-names") { Phone { MenuPreview(drinks: longNames) } },
            GallerySheet("menu-large-text") { Phone(height: 1300) { MenuPreview().dynamicTypeSize(.accessibility3) } },
            GallerySheet("colours") { Phone { ColourPreview() } },
            // One bottle at home: nothing to make yet, and the everyday things offered.
            GallerySheet("colours-one-bottle") { Phone { ColourPreview(light: .ready, owned: ["whiskey"]) } },
            // A few that can be made stand there with their names.
            GallerySheet("colours-few") { Phone { ColourPreview(light: .ready, owned: ["gin", "campari", "sweet_vermouth", "tonic_water"]) } },
            // The shelf up, with the card folded over it, and the same on a wide page.
            GallerySheet("colours-shelf") { Phone { ColourPreview(light: .ready, owned: Sample.pantry.owned, shelving: true) } },
            GallerySheet("colours-shelf-tablet") { Phone(height: 1194, width: 834) { ColourPreview(light: .ready, owned: Sample.pantry.owned, shelving: true) } },
            GallerySheet("colours-shelf-lying") { Phone(height: 834, width: 1194) { ColourPreview(light: .ready, owned: Sample.pantry.owned, shelving: true) } },
            GallerySheet("colours-ready") { Phone { ColourPreview(light: .ready, owned: Sample.pantry.owned) } },
            // One's own makes an odd number.
            GallerySheet("colours-own") { Phone { ColourPreview(light: .creations, own: 1) } },
        ]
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

    /// A few hearted drinks: two the sample bar makes, one it doesn't, and an alcohol-free one kept off the menu.
    static let favorites: Set<String> = ["mojito", "espresso_martini", "negroni", "shirley_temple"]

    var body: some View {
        MenuScreen(model: Self.model(drinks), date: Sample.date) { _ in }
    }

    /// A Chinese render shows the shelves in East Asian order, any other language in the rest of the world's.
    static func model(_ drinks: [DrinkSummary]) -> MenuScreen.Model {
        .init(drinks: drinks, offMenu: Sample.menu.nonAlcoholic, catalog: Sample.catalog, eastAsia: L10n.isChinese)
    }
}

/// The first page on a day in October, with what was poured in one month behind it.
struct TodayPreview: View {
    let poured: [String]
    let of: Int

    var body: some View {
        let day = Day(year: 2026, month: 10, day: of == 10 ? 21 : 1), pick = Sample.catalog.recipe("south_side")
        let marks = poured.enumerated().compactMap { index, id in
            Sample.catalog.recipe(id).map { DayMark(day: Day(year: 2026, month: of, day: 2 + index * 3), title: $0.name, recipe: $0, colors: $0.look.colors, isDrunk: index % 2 == 0) }
        }
        MenuScreen(model: MenuPreview.model(Sample.menu.all), date: Sample.date,
                   today: TodayPage(day: day, pick: pick, reason: nil, marks: Dictionary(uniqueKeysWithValues: marks.map { ($0.day, $0) }), months: MonthPage.pages(of: marks))) { _ in }
    }
}

/// The colour card of the sample bar.
struct ColourPreview: View {
    var light = ColourLight.all
    var owned: Set<IngredientID> = []
    var own = 0
    var shelving = false

    var body: some View {
        let mine = (0..<own).compactMap { index -> Recipe? in
            var recipe = Sample.catalog.recipe("mojito")
            recipe?.id = "personal_\(index)"
            return recipe
        }
        let catalog = Catalog(ingredients: Array(Sample.catalog.ingredients.values), products: Sample.catalog.products, recipes: Sample.catalog.recipes + mine)
        let menu = MenuBuilder(catalog: catalog).menu(for: Pantry(owned: owned), includesNonAlcoholic: true)
        ColourScreen(model: .init(drinks: menu.all, catalog: catalog), had: MenuPreview.favorites, opening: light,
                     supply: ColourPantry(ready: menu.colourReady, pantry: Pantry(owned: owned), everyday: owned.isEmpty ? nil : 8),
                     shelving: .constant(shelving), actions: .init())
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
