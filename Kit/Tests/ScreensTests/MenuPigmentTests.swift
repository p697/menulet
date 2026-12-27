import Catalog
import Foundation
import ImageIO
import Ink
import SwiftUI
import Testing
import UniformTypeIdentifiers
@testable import Screens

/// Prints the painted menus as an export does. `MENU_PROOFS=<folder>` keeps the sheets to look at.
@MainActor @Suite(.serialized) struct MenuPigmentTests {
    private static let evenings: [(String, [String])] = [
        ("one", ["negroni"]), ("three", ["gin_tonic", "spritz", "espresso_martini"]),
        ("sea", ["spritz", "mojito", "tequila_sunrise", "gin_tonic", "daiquiri"]),
        ("dark", ["negroni", "old_fashioned", "manhattan", "boulevardier"]),
        ("clear", ["gin_tonic", "dry_martini", "tom_collins", "moscow_mule", "ranch_water"]),
        ("six", ["blue_hawaii", "bramble", "whiskey_sour", "mojito", "negroni", "pina_colada"])
    ]

    private func menu(_ ids: [String], _ style: DrinkMenu.PosterStyle, on paper: DrinkMenu.Paper = .ivory) -> DrinkMenu {
        var menu = DrinkMenu(title: "海边的午后")
        menu.paper = paper
        menu.subtitle = "An afternoon by the sea"
        menu.selectedPosterStyle = style
        for id in ids { if let recipe = Catalog.shared.recipe(id) { menu.add(recipe, catalog: .shared) } }
        return menu
    }

    @Test(arguments: [DrinkMenu.PosterStyle.dusk, .swatch, .light, .group], DrinkMenu.Paper.allCases)
    func aSheetPrintsOnEveryPaper(_ style: DrinkMenu.PosterStyle, _ paper: DrinkMenu.Paper) throws {
        InkFonts.register()
        _ = try #require(PigmentPress.shared)
        try L10n.$override.withValue("zh-Hans") {
            for (name, ids) in Self.evenings where paper == .ivory || name == "sea" || name == "clear" || name == "dark" {
                let menu = menu(ids, style, on: paper)
                let image = try #require(renderShareImage(DrinkMenuArtPage(menu: menu, catalog: .shared, page: 0), theme: paper.theme, scale: 2))
                #expect(image.width == 880)
                try Self.keep(image, "\(style.rawValue)-\(name)-\(paper.rawValue)")
            }
        }
    }

    /// Read off the paint: the ink of each name against what lies under it, on every paper.
    @Test(arguments: DrinkMenu.Paper.allCases)
    func everyNameOnASkyCanBeRead(_ paper: DrinkMenu.Paper) throws {
        _ = try #require(PigmentPress.shared)
        for (name, ids) in Self.evenings {
            let menu = menu(ids, .dusk, on: paper), entries = menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }
            let order = MenuPigments.Order(.dusk, entries, height: 744.0 / 440, mirrored: false, press: MenuPress(), paper: paper)
            let print = MenuPigments.print(order), sheet = try #require(print.sheet)
            #expect(print.marks.count == ids.count)
            for mark in print.marks {
                let area = CGRect(x: mark.center.x - mark.size.width / 2, y: mark.center.y - mark.type * 0.46, width: mark.size.width, height: mark.type * 0.92)
                let board = paper == .chalkboard ? RGB(hex: "#1A1A1A") : order.shape.under
                let under = sheet.light(under: area, on: board).middle, own = mark.color.relativeLuminance
                #expect((max(under, own) + 0.05) / (min(under, own) + 0.05) > 4, "\(name) \(entries[mark.drink].name) \(paper)")
            }
        }
    }

    @Test func aSheetIsSharedOnlyByMenusThatPrintAlike() throws {
        let negroni = try #require(Catalog.shared.recipe("negroni"))
        func key(_ style: DrinkMenu.PosterStyle, _ paper: DrinkMenu.Paper = .ivory, _ change: (inout Recipe) -> Void = { _ in }) -> String {
            var menu = menu(["mojito"], style, on: paper), recipe = negroni
            change(&recipe)
            menu.add(recipe, catalog: .shared)
            let entries = menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }
            return MenuPigments.Order(style, entries, height: 1.6, mirrored: false, press: MenuPress(), paper: paper).key
        }
        #expect(key(.dusk) == key(.dusk))
        #expect(key(.dusk) != key(.dusk, .chalkboard))
        #expect(key(.group) != key(.group) { $0.glass = .highball })
        #expect(key(.light) != key(.light) { $0.ice = .crushed })
    }

    /// A subtitle of any length is printed whole, in each place a style puts it.
    @Test(arguments: DrinkMenu.PosterStyle.allCases.filter(\.isPainting))
    func aLongSubtitleWraps(_ style: DrinkMenu.PosterStyle) throws {
        InkFonts.register()
        try L10n.$override.withValue("zh-Hans") {
            for (name, subtitle) in [("14", "海风吹过来的时候我们正在喝酒"), ("50", "今晚的酒都从海边来，第一杯清爽，第二杯带一点苦，第三杯留给最后离开的人，慢慢喝，不着急回家，灯还亮着")] {
                var menu = menu(["negroni", "mojito", "cuba_libre", "whiskey_sour"], style)
                menu.subtitle = subtitle
                let image = try #require(renderShareImage(DrinkMenuArtPage(menu: menu, catalog: .shared, page: 0), theme: .day, scale: 2))
                try Self.keep(image, "\(style.rawValue)-subtitle\(name)")
            }
        }
    }

    private static func keep(_ image: CGImage, _ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["MENU_PROOFS"] else { return }
        let file = try #require(CGImageDestinationCreateWithURL(URL(filePath: folder).appending(path: name + ".png") as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(file, image, nil)
        #expect(CGImageDestinationFinalize(file))
    }
}
