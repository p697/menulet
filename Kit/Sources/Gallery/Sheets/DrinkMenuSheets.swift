import Catalog
import Engine
import Ink
import Screens
import SwiftUI

enum DrinkMenuSheets {
    static var sample: DrinkMenu { menu(["gin_tonic", "margarita", "negroni", "daiquiri"]) }

    /// An evening that fills two pages of `style`.
    static func evening(_ style: DrinkMenu.PosterStyle) -> DrinkMenu {
        let ids = ["gin_tonic", "margarita", "negroni", "daiquiri", "mojito", "old_fashioned", "whiskey_sour", "cuba_libre",
                   "paloma", "french_75", "clover_club", "espresso_martini", "moscow_mule", "cosmopolitan", "tequila_sunrise",
                   "mai_tai", "manhattan", "mimosa", "white_russian"]
        return menu(Array(ids.prefix(style.capacity * 2 - 1)))
    }

    private static func menu(_ ids: [String]) -> DrinkMenu {
        var menu = DrinkMenu(title: L10n.isChinese ? "今晚，来喝一杯" : "One more together", now: Sample.date)
        menu.subtitle = L10n.isChinese ? "朋友相聚 · 今晚由我调酒" : "Good company · Drinks by the host"
        menu.designOptions.showsTitle = true
        for id in ids {
            if let recipe = Sample.catalog.recipe(id) { menu.add(recipe, catalog: Sample.catalog) }
        }
        if var recipe = Sample.catalog.recipe("screwdriver")?.personalVersion(basedOn: "House") {
            recipe.name = L10n.isChinese ? "橘子假日" : "Orange holiday"
            recipe.tagline = L10n.isChinese ? "明亮的柑橘香，像周末的第一缕阳光。" : "Bright citrus, like the first sunshine of a weekend."
            menu.add(recipe, catalog: Sample.catalog)
        }
        return menu
    }

    @MainActor private static func page(_ style: DrinkMenu.PosterStyle, _ base: DrinkMenu, page: Int,
                             paper: DrinkMenu.Paper? = nil) -> DrinkMenuArtPage {
        var menu = base
        menu.selectedPosterStyle = style
        if let paper { menu.selectedPaper = paper }
        return DrinkMenuArtPage(menu: menu, catalog: Sample.catalog, page: page)
    }

    /// Fixed drink order for comparing print styles, paper, and short final pages.
    @MainActor private static var proofs: [GallerySheet] {
        let ids = ["spritz", "mojito", "tequila_sunrise", "gin_tonic", "daiquiri",
                   "espresso_martini", "old_fashioned", "clover_club", "margarita"]
        let papers = DrinkMenu.Paper.allCases.flatMap { paper in
            [DrinkMenu.PosterStyle.signature, .signatureList, .cellar].map { style in
                GallerySheet("proof-\(style.rawValue)-\(paper.rawValue)") {
                    var value = DefaultDrinkMenus.afterDinner.make(catalog: Sample.catalog)!
                    value.designOptions.pageCount = 1
                    return page(style, value, page: 0, paper: paper)
                }
            }
        }
        let classic = GallerySheet("proof-classic-five") {
            var value = DrinkMenu(title: L10n.tr("酒吧经典五杯"))
            value.subtitle = L10n.tr("从清爽酸甜到醇厚微苦，把经典带回家。")
            for id in ["margarita", "negroni", "daiquiri", "whiskey_sour", "espresso_martini"] {
                if let recipe = Sample.catalog.recipe(id) { value.add(recipe, catalog: Sample.catalog) }
            }
            return page(.signature, value, page: 0)
        }
        return papers + [classic] + DrinkMenu.PosterStyle.allCases.flatMap { style in
            (1...style.capacity).map { count in
                GallerySheet("proof-\(style.rawValue)-\(count)") {
                    var value = DrinkMenu(title: L10n.isChinese ? "海边的午后" : "An afternoon by the sea")
                    value.subtitle = L10n.isChinese ? "An afternoon by the sea" : "The summer collection"
                    for id in ids.prefix(count) {
                        if let recipe = Sample.catalog.recipe(id) { value.add(recipe, catalog: Sample.catalog) }
                    }
                    return page(style, value, page: 0)
                }
            }
        }
    }

    private static var starters: [DrinkMenu] { DefaultDrinkMenus.allCases.compactMap { $0.make(catalog: Sample.catalog, now: Sample.date) } }

    private static var month: MonthPage {
        MonthPage(year: 2026, month: 12, glasses: ["negroni", "gin_tonic", "clover_club", "daiquiri", "blue_lagoon"].enumerated().compactMap { index, id in
            Sample.catalog.recipe(id).map { DayMark(day: Day(year: 2026, month: 12, day: index * 4 + 2), title: $0.name, recipe: $0, colors: $0.look.colors, isDrunk: index != 1) }
        })
    }

    /// A month that gained a glass almost every evening, in every style, at the sizes where its picture changes.
    private static func full(_ count: Int, _ style: DrinkMenu.PosterStyle) -> MonthPage {
        let ids = ["negroni", "gin_tonic", "clover_club", "mojito", "blue_lagoon", "espresso_martini", "tequila_sunrise", "daiquiri", "old_fashioned", "aviation",
                   "spritz", "whiskey_sour", "pina_colada", "margarita", "manhattan", "paloma", "french_75", "bloody_mary", "white_russian", "cosmopolitan",
                   "moscow_mule", "mai_tai", "last_word", "sidecar", "bellini", "dark_n_stormy", "gimlet", "sazerac", "singapore_sling", "irish_coffee", "corpse_reviver_2"]
        let known = ids.filter { Sample.catalog.recipe($0) != nil }, more = Sample.catalog.drinks.map(\.id).filter { !known.contains($0) }
        var month = MonthPage(year: 2026, month: 12, glasses: (known + more).prefix(count).enumerated().compactMap { index, id in
            Sample.catalog.recipe(id).map { DayMark(day: Day(year: 2026, month: 12, day: index + 1), title: $0.name, recipe: $0, colors: $0.look.colors, isDrunk: true) }
        })
        month.style = style
        return month
    }

    @MainActor private static var months: [GallerySheet] {
        DrinkMenu.PosterStyle.paintings.flatMap { style in
            [6, 7, 8, 12, 13, 20, 21, 31].flatMap { count in
                GallerySheet.bilingual("month-\(style.rawValue)-\(count)") {
                    DrinkMenuArtPage(menu: full(count, style).painting(in: Sample.catalog), catalog: Sample.catalog, page: 0)
                }
            }
        }
    }

    /// What a painter has trouble with: foam over the rim, water, and every recipe in the colour it is printed in.
    @MainActor private static var hard: [GallerySheet] {
        func sheet(_ name: String, _ style: DrinkMenu.PosterStyle, _ ids: [String]) -> GallerySheet {
            GallerySheet(name) {
                var menu = DrinkMenu(title: "白色的夜晚", now: Sample.date)
                menu.designOptions.showsTitle = true
                menu.selectedPosterStyle = style
                for recipe in ids.compactMap(Sample.catalog.recipe) { menu.add(recipe, catalog: Sample.catalog) }
                return DrinkMenuArtPage(menu: menu, catalog: Sample.catalog, page: 0)
            }
        }
        let foam = ["ramos_gin_fizz", "bourbon_lift", "keoke_coffee", "irish_coffee"], clear = ["dry_martini", "ramos_gin_fizz", "vodka_soda"]
        let water = ["gin_tonic", "gibson", "raki_water", "white_lady", "blue_hawaii", "negroni"]
        let recipes = Sample.catalog.recipes, days = 31
        let inks = stride(from: 0, to: recipes.count, by: days).map { start in
            GallerySheet("hard-inks-\(start / days)") {
                var month = MonthPage(year: 2026, month: 12, glasses: recipes[start..<min(recipes.count, start + days)].enumerated().map { day, recipe in
                    DayMark(day: Day(year: 2026, month: 12, day: day + 1), title: recipe.name, recipe: recipe, colors: recipe.look.colors, isDrunk: true)
                })
                month.style = .woodcut
                return DrinkMenuArtPage(menu: month.painting(in: Sample.catalog), catalog: Sample.catalog, page: 0)
            }
        }
        let cuts = stride(from: 0, to: recipes.count, by: 60).map { start in
            GallerySheet("hard-cuts-\(start / 60)") {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(190), spacing: 6), count: 10), spacing: 6) {
                    ForEach(recipes[start..<min(recipes.count, start + 60)]) { recipe in
                        MenuPlate(recipe, onTable: true, square: true).frame(width: 190, height: 190)
                            .overlay(alignment: .bottomLeading) { Text(verbatim: recipe.id).font(.system(size: 11)).foregroundStyle(.white) }
                    }
                }
                .padding(10).background(Color(hex: "#2E7D52"))
            }
        }
        return ["ramos_gin_fizz", "bourbon_lift"].map { sheet("hard-crayon-\($0)", .crayon, [$0]) } + [sheet("hard-crayon-foam", .crayon, foam), sheet("hard-night-clear", .night, clear),
            sheet("hard-night-water", .night, water), sheet("hard-night-one", .night, ["vodka_soda"]), sheet("hard-woodcut-water", .woodcut, water), sheet("hard-woodcut-clear", .woodcut, clear)] + inks + cuts
    }

    @MainActor private static func year(_ months: [Int]) -> YearScreen {
        let styles: [DrinkMenu.PosterStyle] = [.window, .dusk, .crayon, .lily, .night, .group, .woodcut, .swatch, .field, .impasto, .memphis, .dots]
        let pages = months.map { month -> (Int, MonthPage) in
            var page = full(4 + month * 2 % 13, styles[month - 1])
            page = MonthPage(year: 2026, month: month, glasses: page.glasses)
            page.style = styles[month - 1]
            return (month, page)
        }
        return YearScreen(year: 2026, years: [2026], pages: Dictionary(uniqueKeysWithValues: pages), catalog: Sample.catalog, turn: { _ in }) { _ in }
    }

    @MainActor private static func wall(_ month: MonthPage, _ menus: [DrinkMenu], open: [PartyNight] = []) -> MenuWall {
        MenuWall(month: month, menus: menus, catalog: Sample.catalog, evening: false, open: open,
                 actions: .init(month: {}, year: {}, party: {}, open: { _ in }, create: {}))
    }

    /// An evening of another day, never put away.
    @MainActor private static var open: PartyNight {
        var menu = DrinkMenu(title: L10n.tr("今晚"), now: Sample.date), night = PartyNight(menu: sample, now: Sample.date)
        menu.drinks = sample.drinks
        night.menu = menu
        return night
    }

    @MainActor private static func party(_ stage: PartyNight.Stage) -> PartyScreen {
        var menu = sample
        menu.selectedPosterStyle = .window
        var night = PartyNight(menu: menu)
        for (guest, drink) in [("Lin", 0), ("Mia", 0), ("Ada", 2), ("Yu", 1)] { night.order(menu.drinks[drink], for: guest) }
        night.made = [menu.drinks[0].id]
        night.stage = stage
        return PartyScreen(night: .constant(night), candidates: [], lacking: [], catalog: Sample.catalog, actions: .init())
    }

    /// One menu on its own page.
    @MainActor private static func deck(_ base: DrinkMenu, style: DrinkMenu.PosterStyle = .window, hold: MenuHold? = nil) -> DrinkMenuLibrary {
        var menu = base, actions = DrinkMenuLibrary.Actions(open: { _ in }, duplicate: { _ in }, pin: { _ in }, archive: { _ in }, delete: { _ in })
        menu.selectedPosterStyle = style
        actions.order = { _ in }
        actions.pour = {}
        actions.offered = { _ in
            let recipes = ["mojito", "paloma", "espresso_martini", "clover_club", "whiskey_sour"].compactMap { Sample.catalog.recipe($0) }
            return recipes.map { PartyScreen.Candidate(recipe: $0, missing: nil) }
        }
        return DrinkMenuLibrary(menus: [menu], catalog: Sample.catalog, start: menu.id, hold: hold, actions: actions)
    }

    /// The page of a menu with each thing that can be in hand.
    @MainActor private static var editing: [GallerySheet] {
        var sheets = GallerySheet.bilingual("menus-page") { Phone(height: 852) { deck(sample) } }
        sheets += GallerySheet.bilingual("menus-page-drink") { let menu = sample; return Phone(height: 852) { deck(menu, hold: .drink(menu.drinks[1].id)) } }
        sheets += GallerySheet.bilingual("menus-page-more") { Phone(height: 852) { deck(sample, hold: .more) } }
        sheets += GallerySheet.bilingual("menus-page-words") { Phone(height: 852) { deck(sample, hold: .words(.title)) } }
        sheets += GallerySheet.bilingual("menus-page-large") { Phone(height: 852) { deck(sample).environment(\.dynamicTypeSize, .accessibility3) } }
        return sheets
    }

    /// An evening put away, with its friends' rings, in every painting.
    @MainActor private static var kept: [GallerySheet] {
        DrinkMenu.PosterStyle.paintings.map { style in
            GallerySheet("kept-\(style.rawValue)") {
                var menu = DrinkMenu(title: "周五", now: Sample.date)
                for id in ["gin_tonic", "margarita", "negroni", "daiquiri", "mojito"] {
                    if let recipe = Sample.catalog.recipe(id) { menu.add(recipe, catalog: Sample.catalog) }
                }
                menu.guests = ["安安", "Lin", "小周"]
                menu.orders = Dictionary(uniqueKeysWithValues: zip([menu.drinks[0], menu.drinks[2], menu.drinks[3]].map(\.id.uuidString), [["安安", "Lin"], ["小周"], ["4 号朋友"]]))
                return page(style, menu, page: 0)
            }
        }
    }

    @MainActor static var all: [GallerySheet] {
        proofs + kept + months + hard + GallerySheet.bilingual("menus-wall") {
            var kept = sample; kept.guests = ["Lin", "Mia"]
            return Phone(height: 1100) { wall(month, [kept] + starters) }
        }
        + GallerySheet.bilingual("menus-wall-new") { Phone(height: 1100) { wall(MonthPage(year: 2026, month: 12), starters, open: [open]) } }
        + GallerySheet.bilingual("menus-month") {
            Phone(height: 1500) { MonthScreen(page: month, catalog: Sample.catalog, isCurrent: true, repaint: { _ in }) { _ in } }
        }
        + [6, 12, 14, 31].flatMap { count in
            GallerySheet.bilingual("menus-month-\(count)") {
                Phone(height: 1000 + CGFloat(count) * 90) { MonthScreen(page: full(count, .window), catalog: Sample.catalog, isCurrent: true, repaint: { _ in }) { _ in } }
            }
        }
        + [("one", [12]), ("three", [9, 10, 12]), ("all", Array(1...12))].flatMap { name, months in
            GallerySheet.bilingual("menus-year-\(name)") { Phone(height: 852) { year(months) } }
        }
        + editing
        + GallerySheet.bilingual("party-ordering-first") {
            var menu = sample
            menu.selectedPosterStyle = .window
            var night = PartyNight(menu: menu)
            night.stage = .ordering
            return Phone(height: 852) { PartyScreen(night: .constant(night), candidates: [], lacking: [], catalog: Sample.catalog, actions: .init()) }
        }
        + PartyNight.Stage.allCases.flatMap { stage in
            GallerySheet.bilingual("party-\(stage.rawValue)") { Phone(height: 852) { party(stage) } }
        }
        + GallerySheet.bilingual("menus-poster") {
            var menu = sample; menu.selectedPosterStyle = .list
            return DrinkMenuPoster(menu: menu, catalog: Sample.catalog)
        }
        + GallerySheet.bilingual("menus-poster-long") {
            var menu = DrinkMenu(title: L10n.isChinese ? "今晚的完整酒单" : "Tonight’s full menu", now: Sample.date)
            for recipe in Sample.catalog.drinks.prefix(14) { menu.add(recipe, catalog: Sample.catalog) }
            menu.selectedPosterStyle = .list
            return DrinkMenuPoster(menu: menu, catalog: Sample.catalog)
        }
        + DrinkMenu.PosterStyle.allCases.filter(\.isPaged).flatMap { style in
            [0, 1].flatMap { index in
                GallerySheet.bilingual("menus-\(style.rawValue)-\(index + 1)") { page(style, evening(style), page: index) }
            }
        }
        // The smaller pages each template composes: a pair, three, and a drink alone.
        + GallerySheet.bilingual("menus-small") {
            HStack(alignment: .top, spacing: 24) {
                ForEach(DrinkMenu.PosterStyle.allCases.filter(\.isPaged), id: \.self) { style in
                    VStack(spacing: 24) {
                        page(style, menu(["gin_tonic"]), page: 0)
                        page(style, menu(["negroni", "daiquiri"]), page: 0)
                        page(style, menu([]), page: 0)
                    }
                }
            }.padding(30).background(InkTheme.day.paperShade)
        }
        + [GallerySheet("menus-style-overview") {
            HStack(alignment: .top, spacing: 24) {
                ForEach(DrinkMenu.PosterStyle.allCases.filter(\.isPaged), id: \.self) { style in
                    VStack(spacing: 18) {
                        Text(style.name).font(InkFont.headline(23)).foregroundStyle(InkTheme.day.ink)
                        page(style, evening(style), page: 0)
                    }
                }
            }.padding(30).background(InkTheme.day.paperShade)
        }]
        + [GallerySheet("menus-papers") {
            HStack(alignment: .top, spacing: 24) {
                ForEach(DrinkMenu.Paper.allCases, id: \.self) { paper in
                    VStack(spacing: 24) {
                        page(.signature, evening(.signature), page: 0, paper: paper)
                        page(.handwritten, evening(.handwritten), page: 0, paper: paper)
                        page(.gilded, evening(.gilded), page: 0, paper: paper)
                    }
                }
            }.padding(30).background(InkTheme.day.paperShade)
        }]
    }
}
