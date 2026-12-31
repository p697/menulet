import Catalog
import Ink
import Screens
import SwiftUI

/// Every glass, ice and garnish a recipe of one's own can have, to hold beside the finished plates.
enum OwnPlateSheets {
    private struct Wall: View {
        let across: Int, drinks: [Recipe], side: CGFloat
        @Environment(\.inkTheme) private var theme
        var body: some View {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: 0), count: across), spacing: 0) {
                ForEach(drinks.indices, id: \.self) { FolioPlate(drinks[$0]).frame(width: side, height: side) }
            }
            .padding(12)
            .background(theme.paper)
        }
    }

    private static func drink(_ index: Int, _ glass: Glassware, _ ice: Ice, _ colors: [String], layered: Bool = false, opacity: Double = 0.4, foam: Bool = false, bubbles: Bool = false,
                              fill: Double = 0.8, rise: Double = 0, straw: Bool = false, _ garnish: [Garnish] = []) -> Recipe {
        var recipe = Sample.catalog.recipe("screwdriver")!.personalVersion(basedOn: "House")
        recipe.id = "personal_plate_\(index)"
        recipe.glass = glass
        recipe.ice = ice
        recipe.garnish = garnish
        recipe.look = DrinkLook(colors: colors, layered: layered, opacity: opacity, foam: foam, bubbles: bubbles, fill: fill, foamRise: rise, straw: straw)
        return recipe
    }

    private static let tones = [["#E8A33D"], ["#C8102E"], ["#F1F1E6"], ["#5A2A14"], ["#F0A8B4"], ["#7FB069"], ["#2E6FBF"], ["#F4E3C1"], ["#D9480F", "#F6C445"]]

    /// Six drinks of one's own that have little in common, among three finished plates.
    private static let mixed: DrinkMenu = {
        func own(_ index: Int, _ name: String, _ glass: Glassware, _ ice: Ice, _ colors: [String], layered: Bool = false, opacity: Double = 0.7, foam: Bool = false, straw: Bool = false, _ garnish: [Garnish]) -> Recipe {
            var recipe = drink(index, glass, ice, colors, layered: layered, opacity: opacity, foam: foam, straw: straw, garnish)
            recipe.name = name
            return recipe
        }
        let own = [
            own(101, "Moss", .highball, .none, ["#8E9A4B"], [.cherry]),
            own(102, "外婆的桂花奶茶酒", .rocks, .cubes, ["#D9B48A"], opacity: 0.9, [.jasmine]),
            own(103, "日落之前", .collins, .cubes, ["#7B5BC4", "#E9D27A"], layered: true, [.lemonWheel]),
            own(104, "夜里的莓", .coupe, .none, ["#4A1826"], foam: true, [.berries]),
            own(105, "清", .martini, .none, ["#F1F1E6"], [.olive, .lemonTwist]),
            own(106, "粉红假期", .hurricane, .crushed, ["#F06A8A"], straw: true, [.pineapple, .cherry]),
        ]
        var menu = DrinkMenu(title: "今晚，来喝一杯", now: Sample.date)
        menu.designOptions.showsTitle = true
        let book = ["negroni", "clover_club", "tequila_sunrise"].compactMap(Sample.catalog.recipe)
        for recipe in [own[0], book[0], own[1], own[2], book[1], own[3], own[4], book[2], own[5]] { menu.add(recipe, catalog: Sample.catalog) }
        return menu
    }()

    @MainActor private static var styles: [GallerySheet] {
        DrinkMenu.PosterStyle.allCases.map { style in
            GallerySheet("own-style-\(style.rawValue)") {
                var menu = mixed
                menu.selectedPosterStyle = style
                return DrinkMenuArtPage(menu: menu, catalog: Sample.catalog, page: 0)
            }
        }
    }

    @MainActor static var sheets: [GallerySheet] {
        styles + [
            GallerySheet("own-glasses") {
                Wall(across: 6, drinks: [Ice.none, .cubes, .bigCube, .sphere, .crushed, .hot].enumerated().flatMap { row, ice in
                    Glassware.allCases.enumerated().map { drink($0 + row * 20, $1, ice, tones[($0 + row * 2) % tones.count], opacity: $0 % 4 == 3 ? 0.9 : 0.4, foam: row == 0 && $0 % 5 == 1) }
                }, side: 170)
            },
            GallerySheet("own-garnishes") {
                Wall(across: 6, drinks: Garnish.allCases.enumerated().map { index, item in
                    drink(index, [.rocks, .highball, .coupe, .collins, .martini, .wine][index % 6], [.cubes, .none, .none, .crushed][index % 4], tones[index % tones.count], [item])
                }, side: 170)
            },
        ]
    }
}
