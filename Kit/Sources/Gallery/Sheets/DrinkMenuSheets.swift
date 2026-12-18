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

    @MainActor static var all: [GallerySheet] {
        proofs + GallerySheet.bilingual("menus-library") {
            // The starter menus, a pinned evening with guests' drinks waiting, and an empty draft.
            var pinned = sample; pinned.isPinned = true
            var actions = DrinkMenuLibrary.Actions(open: { _ in }, create: {}, duplicate: { _ in }, pin: { _ in }, archive: { _ in }, delete: { _ in })
            actions.order = { _ in }
            let menus = [pinned] + DefaultDrinkMenus.allCases.compactMap { $0.make(catalog: Sample.catalog, now: Sample.date) }
                + [DrinkMenu(title: L10n.isChinese ? "我的 Home Bar" : "My Home Bar", now: Sample.date)]
            return Phone(height: 1460) {
                DrinkMenuLibrary(menus: menus, catalog: Sample.catalog, pending: [pinned.id: 3], actions: actions)
            }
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
