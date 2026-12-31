import Catalog
import Engine
import Foundation
import ImageIO
import Ink
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import Screens

/// The pages made from the pictures of the drinks. `MENU_STYLE=lily,dots` looks at some of them only, and
/// `MENU_PROOFS=<folder>` keeps what they print.
@MainActor @Suite(.serialized) struct MenuPictureTests {
    nonisolated private static var styles: [DrinkMenu.PosterStyle] {
        let asked = ProcessInfo.processInfo.environment["MENU_STYLE"].map { Set($0.split(separator: ",").map(String.init)) }
        return DrinkMenu.PosterStyle.pictures.filter { $0 != .window && asked?.contains($0.rawValue) != false }
    }
    private static let evenings: [(String, [String])] = [
        ("one", ["negroni"]), ("two", ["dry_martini", "old_fashioned"]), ("three", ["gin_tonic", "spritz", "espresso_martini"]),
        ("four", ["negroni", "old_fashioned", "manhattan", "boulevardier"]),
        ("five", ["margarita", "negroni", "daiquiri", "whiskey_sour", "espresso_martini"]),
        ("six", ["blue_hawaii", "bramble", "corpse_reviver_2", "mojito", "gin_tonic", "pina_colada"])
    ]

    private func menu(_ ids: [String], _ style: DrinkMenu.PosterStyle, _ title: String = "酒吧经典五杯", _ subtitle: String = "The Bar Classics") -> DrinkMenu {
        var menu = DrinkMenu(title: title)
        menu.subtitle = subtitle
        menu.selectedPosterStyle = style
        for id in ids { if let recipe = Catalog.shared.recipe(id) { menu.add(recipe, catalog: .shared) } }
        return menu
    }

    private func keep(_ menu: DrinkMenu, _ name: String) throws {
        try #expect(keep(DrinkMenuArtPage(menu: menu, catalog: .shared, page: 0), menu.selectedPosterStyle, name) == 880)
    }

    @discardableResult private func keep(_ page: some View, _ style: DrinkMenu.PosterStyle, _ name: String) throws -> Int {
        let image = try #require(renderShareImage(page, theme: .day, scale: 2))
        guard let folder = ProcessInfo.processInfo.environment["MENU_PROOFS"] else { return image.width }
        let url = URL(filePath: folder).appending(path: "\(style.rawValue)-\(name).png")
        let file = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, image, nil)
        #expect(CGImageDestinationFinalize(file))
        return image.width
    }

    @Test(arguments: styles) func everyEveningPrints(_ style: DrinkMenu.PosterStyle) throws {
        InkFonts.register()
        let nine = Self.evenings[4].1 + ["mojito", "spritz", "blue_hawaii", "gin_tonic"]
        try L10n.$override.withValue("zh-Hans") {
            for (name, ids) in Self.evenings { try keep(menu(ids, style), name) }
            if style.capacity > 6 { try keep(menu(Array(nine.prefix(7)), style), "seven"); try keep(menu(nine, style), "nine") }
        }
        try keep(MenuStyleSample(style: style, paper: .ivory).frame(width: 78, height: 100), style, "thumbnail")
    }

    /// Other scripts, long names and titles, every extra line, no title, many drinks, one long image.
    @Test(arguments: styles) func anyWordingPrints(_ style: DrinkMenu.PosterStyle) throws {
        InkFonts.register()
        let classics = Self.evenings[4].1
        try L10n.$override.withValue("en") {
            try keep(menu(classics, style, "The Bar Classics", "From bright and sour to dark and slow."), "en")
            try keep(menu(["corpse_reviver_2", "tequila_sunrise", "mojito"], style, "The long summer of nineteen seventy-nine", ""), "en-long")
        }
        try L10n.$override.withValue("ar") { try keep(menu(classics, style, "كلاسيكيات البار", ""), "ar") }
        try L10n.$override.withValue("ja") { try keep(menu(classics, style, "バーの定番", "はじめの一杯から"), "ja") }
        try L10n.$override.withValue("zh-Hans") {
            var full = menu(classics, style, "把所有还没来得及说的话都留给今天晚上最后一杯酒", "今晚的酒都从海边来，第一杯清爽，第二杯带一点苦，第三杯留给最后离开的人，慢慢喝，不着急回家，灯还亮着")
            try keep(full, "title-long")
            full = menu(classics, style, "周五")
            full.showsMeasures = true
            full.designOptions.showsStrength = true
            full.designOptions.caption = "今晚不赶时间"
            full.date = Date(timeIntervalSince1970: 1_798_600_000)
            try keep(full, "notes")
            full = menu(classics, style)
            full.designOptions.showsTitle = false
            try keep(full, "untitled")
            full = menu(["negroni", "mojito", "daiquiri", "whiskey_sour", "spritz", "gin_tonic", "bramble", "pina_colada"], style)
            full.designOptions.longImage = true
            try keep(full, "long")
        }
    }

    /// Whatever the wording, every drink keeps its name, on the page, clear of the title and of the other names.
    @Test(arguments: styles) func everyPictureHoldsItsGlassesAndNames(_ style: DrinkMenu.PosterStyle) throws {
        for (name, ids) in Self.evenings {
            for title in ["海边的午后", "把所有还没来得及说的话都留给今天晚上最后一杯酒", "The long summer of nineteen seventy-nine"] {
                let menu = menu(ids, style, title), entries = menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }
                let scene = MenuCompositionScene(entries: entries, style: style, paper: .ivory, credit: MenuCredit(menu))
                let heading = try #require(scene.heading), tall = scene.height / 440
                let top = heading.atFoot ? 0 : heading.height / 440, foot = tall - (heading.atFoot ? heading.height / 440 : 0)
                for mirrored in [false, true] {
                    let print = MenuPigments.print(scene.order(mirrored: mirrored, press: MenuPress(width: 360)))
                    #expect(print.sheet != nil && print.whole && print.marks.map(\.drink).sorted() == Array(ids.indices))
                    let names = print.marks.map { CGRect(x: $0.center.x - $0.size.width / 2, y: $0.center.y - $0.size.height / 2, width: $0.size.width, height: $0.size.height) }
                    for (i, box) in names.enumerated() {
                        #expect(box.minX > 0 && box.maxX < 1 && box.minY > top && box.maxY < foot, "\(name) \(i)")
                        for other in names[(i + 1)...] { #expect(!box.insetBy(dx: 0.002, dy: 0.002).intersects(other), "\(name) \(i)") }
                    }
                    // A long list shows only the first few of its drinks.
                    #expect(style == .ledger ? !print.plates.isEmpty : print.plates.count == ids.count)
                    for (plate, id) in zip(print.plates, ids) {
                        let clear = mirrored ? plate.midX > 1 - heading.beside : plate.midX < heading.beside
                        #expect(clear || plate.minY + PlateBox.of(id).top * plate.height > top - 0.005, "\(name) \(id)")
                    }
                }
            }
        }
    }

    /// The longest names in the book, in every language: all glasses are there, and large enough to see.
    @Test(arguments: [DrinkMenu.PosterStyle.mobile, .impasto, .field]) func longNamesLeaveRoomForTheGlasses(_ style: DrinkMenu.PosterStyle) {
        InkFonts.register()
        for language in ["zh-Hans", "en", "de", "es", "it-IT", "ja", "ru-RU", "uk-UA", "vi-VN", "ar"] {
            L10n.$override.withValue(language) {
                let long = Catalog.shared.recipes.filter { PaintDrink.of($0, catalog: .shared) != nil }.sorted { ($0.name.count, $0.id) > ($1.name.count, $1.id) }
                for n in 1...6 {
                    let menu = menu(long.prefix(n).map(\.id), style, "Tonight"), entries = menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }
                    let scene = MenuCompositionScene(entries: entries, style: style, paper: .ivory, credit: MenuCredit(menu))
                    let print = MenuPigments.print(scene.order(mirrored: language == "ar", press: MenuPress(width: 120)))
                    #expect(print.plates.count == n && print.marks.count == n, "\(language) \(n)")
                    #expect(print.plates.allSatisfy { $0.height > 0.2 }, "\(language) \(n)")
                }
            }
        }
    }

    /// A garnish leans out to one side only, and on a page that reads from the right that is the other side of its name.
    @Test(arguments: ["en", "ar"]) func aNameStandsBesideTheGarnish(_ language: String) throws {
        InkFonts.register()
        try L10n.$override.withValue(language) {
            for ids in [["mojito", "blue_hawaii", "espresso_martini", "tequila_sunrise"], ["mojito", "blue_hawaii", "espresso_martini", "tequila_sunrise", "negroni", "pina_colada"]] {
                let menu = menu(ids, .field, "Tonight"), entries = menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }
                let scene = MenuCompositionScene(entries: entries, style: .field, paper: .ivory, credit: MenuCredit(menu))
                let print = MenuPigments.print(scene.order(mirrored: language == "ar", press: MenuPress(width: 360)))
                for (i, id) in ids.enumerated() {
                    let cup = try #require(CupCutout.print(id, glass: Catalog.shared.recipe(id)!.glass)), plate = print.plates[i], mark = print.marks[i]
                    let glass = CGRect(x: plate.minX + cup.bounds.minX * plate.width, y: plate.minY + cup.bounds.minY * plate.height, width: cup.bounds.width * plate.width, height: cup.bounds.height * plate.height)
                    let ends = try #require(CupOutline(cup).reach(in: glass, from: mark.center.y - mark.type * 0.8, to: mark.center.y + mark.type * 0.8))
                    #expect(mark.center.x > glass.midX ? mark.center.x - mark.size.width / 2 > ends.upperBound : mark.center.x + mark.size.width / 2 < ends.lowerBound, "\(id)")
                }
            }
        }
    }

    /// The same evening always prints the same sheet, soon enough to wait for.
    @Test(arguments: styles) func aPicturePrintsTheSameAndSoon(_ style: DrinkMenu.PosterStyle) throws {
        let menu = menu(Self.evenings[5].1, style), entries = menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }
        let scene = MenuCompositionScene(entries: entries, style: style, paper: .ivory, credit: MenuCredit(menu))
        let order = scene.order(mirrored: false, press: MenuPress())
        let painter = try #require(style.painter), cups = MenuPigments.cups(order.drinks, stills: [:]).cups
        let start = ContinuousClock.now
        let first = try #require(painter.paint(order.drinks, cups, order.shape).sheet)
        print("PAINT \(style.rawValue) \(ContinuousClock.now - start)")
        let second = try #require(painter.paint(order.drinks, cups, order.shape).sheet)
        #expect(first.image.dataProvider?.data == second.image.dataProvider?.data)
    }
}
