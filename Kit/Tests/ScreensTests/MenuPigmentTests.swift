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

    @Test(arguments: [DrinkMenu.PosterStyle.dusk, .swatch, .light, .group, .window], DrinkMenu.Paper.allCases)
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

    /// A drink has one pigment, whatever stands beside it: the hue of what is in its glass, however pale.
    @Test func everyDrinkIsPaintedInItsOwnHue() {
        for recipe in Catalog.shared.recipes {
            let own = recipe.look.colors.map { DrinkVoice(RGB(hex: $0)) }
            // Under this a grey has no hue to speak of.
            for voice in own where voice.strength > 0.012 {
                let paint = DrinkVoice(MenuPigments.pigment(voice.rgb))
                #expect(DrinkVoice.turn(paint.hue, voice.hue) < 15, "\(recipe.id) \(voice.hue) \(paint.hue)")
                #expect(DrinkVoice.turn(FieldSheet.tone(voice).hue, voice.hue) < 15, "\(recipe.id)")
                #expect(!voice.pale || paint.strength > voice.strength, "\(recipe.id)")
            }
        }
    }

    /// Two clear drinks side by side: each keeps its own green, and the clearer one is the lighter.
    @Test func aMartiniIsNotTheGreenOfAMargarita() throws {
        let (martini, margarita) = try (#require(Catalog.shared.recipe("dry_martini")), #require(Catalog.shared.recipe("margarita")))
        let paint = [martini, margarita].map { recipe in DrinkVoice(MenuPigments.pigment(DrinkVoice(RGB(hex: recipe.look.colors[0])).rgb)) }
        #expect(paint[0].light > paint[1].light + 0.03)
        #expect(paint[0].hue > paint[1].hue + 8)
        #expect(paint[0].strength < paint[1].strength)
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

    /// The fields are deep where the drinks are pale, and the names stay clear on them.
    @Test func everyNameOnAFieldCanBeRead() throws {
        for (name, ids) in Self.evenings + [("two", ["dry_martini", "daiquiri"]), ("classics", ["gin_tonic", "margarita", "tequila_sunrise", "ramos_gin_fizz"]), ("one", ["daiquiri"])] {
            let menu = menu(ids, .field), entries = menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }
            let order = MenuPigments.Order(.field, entries, height: 1.45, mirrored: false, press: MenuPress(), paper: .ivory)
            let print = MenuPigments.print(order), sheet = try #require(print.sheet)
            for mark in print.marks {
                let under = sheet.light(under: CGRect(x: mark.center.x - mark.size.width / 2, y: mark.center.y - mark.size.height / 2, width: mark.size.width, height: mark.size.height), on: FieldSheet.ground).middle
                let own = mark.color.relativeLuminance
                #expect((max(under, own) + 0.05) / (min(under, own) + 0.05) > 3.6, "\(name) \(entries[mark.drink].name)")
            }
        }
    }

    /// Every way the window can be asked to print: other scripts, long names, extra lines, no title, one long image.
    @Test(arguments: ["en", "ar", "zh-Hans", "ja"]) func theWindowTakesAnyWording(_ language: String) throws {
        InkFonts.register()
        try L10n.$override.withValue(language) {
            var menu = menu(["negroni", "corpse_reviver_2", "whiskey_sour", "mojito", "espresso_martini"], .window)
            if language == "en" { menu.title = "The Bar Classics"; menu.subtitle = "From bright and sour to dark and slow." }
            try Self.keep(#require(renderShareImage(DrinkMenuArtPage(menu: menu, catalog: .shared, page: 0), theme: .day, scale: 2)), "wording-\(language)")
            guard language == "zh-Hans" else { return }
            menu.title = "把所有还没来得及说的话都留给今天晚上最后一杯酒"
            menu.showsMeasures = true
            menu.designOptions.showsStrength = true
            menu.designOptions.caption = "今晚不赶时间"
            menu.date = Date(timeIntervalSince1970: 1_798_600_000)
            try Self.keep(#require(renderShareImage(DrinkMenuArtPage(menu: menu, catalog: .shared, page: 0), theme: .day, scale: 2)), "wording-full")
            menu = self.menu(["negroni", "mojito", "daiquiri", "whiskey_sour", "spritz", "gin_tonic", "bramble", "pina_colada"], .window)
            menu.designOptions.longImage = true
            try Self.keep(#require(renderShareImage(DrinkMenuArtPage(menu: menu, catalog: .shared, page: 0), theme: .day, scale: 2)), "wording-long")
            menu.designOptions.showsTitle = false
            menu.designOptions.longImage = false
            try Self.keep(#require(renderShareImage(DrinkMenuArtPage(menu: menu, catalog: .shared, page: 0), theme: .day, scale: 2)), "wording-untitled")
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

    /// The window is made from the pictures themselves: a drink of the reader's own needs a still from the counter first,
    /// and a sheet printed without one is a stand-in that must not be kept.
    @Test func aPersonalDrinkIsCutFromItsOwnStill() async throws {
        InkFonts.register()
        _ = try #require(PigmentPress.shared)
        var own = try #require(Catalog.shared.recipe("negroni"))
        own.garnish = []
        var menu = menu(["mojito", "daiquiri"], .window)
        menu.add(own, catalog: .shared)
        let entries = menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }
        let order = MenuPigments.Order(.window, entries, height: 587.0 / 440, mirrored: false, press: MenuPress(width: 480), paper: .ivory, head: 0.2)
        #expect(order.drinks.map { $0.spec == nil } == [true, true, false])
        #expect(!MenuPigments.print(order).whole)
        #expect(MenuPigments.ready(order) == nil)
        let still = try #require(CupCutout.print("negroni", glass: .rocks)).image
        CupStills.serve { _, _ in still }
        let print = try #require(await MenuPigments.printed(order))
        #expect(print.whole && print.sheet != nil && print.marks.count == 3)
        #expect(MenuPigments.ready(order) != nil)
    }

    /// Whatever the wording, glasses keep one scale, stay apart, and stand between the title and the foot of the page.
    @Test func everyWindowHoldsItsGlassesAndNames() throws {
        for (name, ids) in Self.evenings {
            for title in ["海边的午后", "把所有还没来得及说的话都留给今天晚上最后一杯酒", "The long summer of nineteen seventy-nine"] {
                var menu = menu(ids, .window)
                menu.title = title
                let entries = menu.drinks.map { MenuEntry($0, in: menu, catalog: .shared) }
                let scene = MenuCompositionScene(entries: entries, style: .window, paper: .ivory, credit: MenuCredit(menu))
                let head = try #require(scene.sign).foot / 440, print = MenuPigments.print(scene.order(mirrored: false, press: MenuPress(width: 480)))
                #expect(print.marks.count == ids.count)
                for (mark, drink) in zip(print.marks, ids) {
                    let foot = mark.center.y + mark.size.height / 2
                    #expect(foot < scene.height / 440 - 0.02, "\(name) \(drink)")
                    #expect(mark.center.x - mark.size.width / 2 > 0.02 && mark.center.x + mark.size.width / 2 < 0.98)
                }
                for (plate, id) in zip(print.plates, ids) { #expect(plate.minY + PlateBox.of(id).top * plate.height > head, "\(name) \(id)") }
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
