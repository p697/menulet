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

    private static func page(_ style: DrinkMenu.PosterStyle, _ base: DrinkMenu, page: Int,
                             paper: DrinkMenu.Paper? = nil) -> DrinkMenuArtPage {
        var menu = base
        menu.selectedPosterStyle = style
        if let paper { menu.selectedPaper = paper }
        return DrinkMenuArtPage(menu: menu, catalog: Sample.catalog, page: page)
    }

    @MainActor static var all: [GallerySheet] {
        GallerySheet.bilingual("menus-library") {
            Phone {
                DrinkMenuLibrary(menus: [sample, DrinkMenu(title: L10n.isChinese ? "我的 Home Bar" : "My Home Bar", now: Sample.date)],
                                 actions: .init(open: { _ in }, create: {}, duplicate: { _ in }, pin: { _ in }, archive: { _ in }, delete: { _ in }))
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
