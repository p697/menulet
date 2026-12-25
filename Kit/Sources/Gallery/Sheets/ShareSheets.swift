import Catalog
import Engine
import Foundation
import ImageIO
import Ink
import Screens
import SwiftUI

enum ShareSheets {
    @MainActor static var all: [GallerySheet] {
        [
            GallerySheet("share-drink") { DrinkShareCard(recipe: recipe("negroni"), catalog: Sample.catalog, date: Sample.date) },
            GallerySheet("share-cuba-libre") { DrinkShareCard(recipe: recipe("cuba_libre"), catalog: Sample.catalog, date: Sample.date) },
            GallerySheet("share-drink-log") {
                DrinkShareCard(log: LogEntry(recipeID: "mojito", title: "莫吉托", date: Sample.date, rating: 4,
                                             note: "薄荷只拍不捣，香气一下就出来了。下次糖浆少放一点。"),
                               catalog: Sample.catalog)
            },
            // The most common entry: stars, no words. Gin & tonic also shows an optional ingredient.
            GallerySheet("share-drink-rated") {
                DrinkShareCard(log: LogEntry(recipeID: "gin_tonic", title: "金汤力", date: Sample.date, rating: 3, note: "  "),
                               catalog: Sample.catalog)
            },
            GallerySheet("share-drink-photo") {
                DrinkShareCard(log: LogEntry(recipeID: "old_fashioned", title: "古典", date: Sample.date, rating: 5,
                                             note: "周六晚上的第一杯。方糖化得很慢，正好陪我听完一张唱片。", photo: SamplePhoto.jpeg),
                               catalog: Sample.catalog, photo: SamplePhoto.image)
            },
            // Long ingredient names beside a photo.
            GallerySheet("share-drink-jasmine") {
                DrinkShareCard(log: LogEntry(recipeID: "jasmine_breeze", title: "茉莉晚风", date: Sample.date, rating: 4, photo: SamplePhoto.jpeg),
                               catalog: Sample.catalog, photo: SamplePhoto.image)
            },
            // More than the card has room for: eight ingredients, long names, a long note.
            GallerySheet("share-drink-long") {
                DrinkShareCard(log: LogEntry(recipeID: ShareEdge.longIsland.id, title: ShareEdge.longIsland.name, date: Sample.date, rating: 4,
                                             note: "朋友生日，一口气调了六杯 🎂 可乐少放了一点，结果比想象中烈得多，第二杯开始大家都在笑。下次一定先吃饭再喝，还要记得多备冰块。"),
                               catalog: ShareEdge.catalog)
            },
            GallerySheet("share-drink-long-recipe") {
                DrinkShareCard(recipe: ShareEdge.longIsland, catalog: ShareEdge.catalog, date: Sample.date)
            },
            // Drinks the catalog does not know: with words, with a photo, with nothing but a name, with a long name.
            GallerySheet("share-drink-free") {
                DrinkShareCard(log: LogEntry(recipeID: nil, title: "桂花乌龙嗨棒", date: Sample.date, rating: 4,
                                             note: "朋友带来的桂花乌龙，兑一点威士忌和苏打，像秋天的晚风。"),
                               catalog: Sample.catalog)
            },
            GallerySheet("share-drink-free-photo") {
                DrinkShareCard(log: LogEntry(recipeID: nil, title: "楼下小酒馆的特调", date: Sample.date,
                                             note: "名字没记住，杯沿有一圈盐。", photo: SamplePhoto.jpeg),
                               catalog: Sample.catalog, photo: SamplePhoto.image)
            },
            GallerySheet("share-drink-free-bare") {
                DrinkShareCard(log: LogEntry(recipeID: nil, title: "桂花乌龙嗨棒", date: Sample.date), catalog: Sample.catalog)
            },
            GallerySheet("share-drink-free-long") {
                DrinkShareCard(log: LogEntry(recipeID: nil, title: "外婆泡了十年的杨梅烧酒，今年开坛", date: Sample.date, rating: 5,
                                             note: "酸甜里带着一点点苦，像小时候的夏天。"),
                               catalog: Sample.catalog)
            },
        ] + GallerySheet.bilingual("share-recipe") {
            RecipeShareCard(recipe: recipe("margarita"), catalog: Sample.catalog)
        } + GallerySheet.bilingual("share-recipes") {
            // Few things and many, tall glasses and stemmed ones, hot drinks and a shot.
            Rows(items: ["margarita", "mojito", "negroni", "old_fashioned", "whiskey_sour", "espresso_martini", "pina_colada",
                         "bloody_mary", "gin_tonic", "long_island_iced_tea", "zombie", "b52", "irish_coffee", "mulled_wine",
                         "mai_tai", "dry_martini"], columns: 4, spacing: 20) { id in
                RecipeShareCard(recipe: recipe(id), catalog: Sample.catalog)
            }
            .padding(20)
            .background(InkTheme.day.paperShade)
        } + [
            GallerySheet("settings") { settings(.on) },
            GallerySheet("settings-signed-out") { settings(.signedOut) },
            GallerySheet("settings-exporting") { settings(.on, exporting: 0.42) },
            GallerySheet("settings-local-only") { settings(.localOnly) },
            GallerySheet("settings-unsaved") { settings(.unsaved) },
            GallerySheet("settings-alcohol-free") { settings(.on, includesNonAlcoholic: true) },
            GallerySheet("settings-restore") {
                Phone(height: 1080) {
                    DataRestoreScreen(date: Sample.date, rows: [
                        .init(id: "cabinet", title: L10n.tr("酒柜材料"), count: 12),
                        .init(id: "ingredients", title: L10n.tr("自建材料"), count: 2),
                        .init(id: "recipes", title: L10n.tr("个人配方"), count: 3),
                        .init(id: "journal", title: L10n.tr("酒记"), count: 28),
                        .init(id: "photos", title: L10n.tr("照片"), count: 15),
                    ], missingPhotos: false, restoring: false, restore: {})
                }
            },
        ]
    }

    static func recipe(_ id: String) -> Recipe { Sample.catalog.recipe(id)! }

    @MainActor static func settings(_ sync: SettingsScreen.Sync, exporting: Double? = nil, includesNonAlcoholic: Bool = false) -> some View {
        Phone(height: 1400) {
            SettingsScreen(model: .init(sync: sync, version: "1.0 (1)", recipeCount: Sample.catalog.recipes.count,
                                        includesNonAlcoholic: includesNonAlcoholic, exportProgress: exporting),
                           actions: .init(openPrivacy: {}, resetData: {}, contact: {}))
        }
    }
}

/// Longer drinks than the seed catalog has yet, as the full catalog will: many ingredients and long names.
enum ShareEdge {
    static let longIsland = Recipe(
        id: "long_island_deluxe", name: "长岛冰茶加强版", nameEn: "Long Island Iced Tea Deluxe",
        tagline: "五种烈酒各来一点，再用可乐盖住。喝起来像冰茶，其实一点也不温柔。", base: "vodka",
        items: [
            RecipeItem("vodka", Amount(15, .ml)), RecipeItem("gin", Amount(15, .ml)), RecipeItem("white_rum", Amount(15, .ml)),
            RecipeItem("tequila", Amount(15, .ml)), RecipeItem("triple_sec", Amount(15, .ml)), RecipeItem("lemon_juice", Amount(25, .ml)),
            RecipeItem("cola", Amount(60, .topUp)), RecipeItem("angostura_bitters", Amount(2, .dash), optional: true),
        ],
        method: .build, glass: .collins, ice: .cubes, garnish: [.lemonWedge], steps: [], flavors: [.strong],
        look: DrinkLook(colors: ["#7A3E22"], bubbles: true, fill: 0.85), source: .classic)

    static let catalog = Catalog(ingredients: Array(Sample.catalog.ingredients.values), products: [],
                                 recipes: Sample.catalog.recipes + [longIsland])

}

/// A stand-in for the user's own photo: a drink on a bar top in warm, low light, encoded as JPEG like the app stores it.
@MainActor
enum SamplePhoto {
    static let jpeg: Data = {
        let renderer = ImageRenderer(content: Scene().environment(\.inkTheme, .night).environment(\.isStaticRender, true))
        renderer.scale = 1
        let data = NSMutableData()
        guard let image = renderer.cgImage,
              let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return Data() }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        CGImageDestinationFinalize(destination)
        return data as Data
    }()

    /// Decoded once, as the app does off the main thread.
    static let image = SharePhoto.decode(jpeg)

    private struct Scene: View {
        var body: some View {
            ZStack {
                RadialGradient(colors: [Color(hex: "#5A3420"), Color(hex: "#1C110C")], center: .init(x: 0.45, y: 0.3), startRadius: 10, endRadius: 520)
                ForEach(0..<14, id: \.self) { index in
                    var random = InkRandom(seed: UInt64(index) + 40)
                    let size = random.value(40...120)
                    Circle()
                        .fill(Color(hex: index.isMultiple(of: 3) ? "#F7D08A" : "#E89A4A").opacity(Double(random.value(0.25...0.6))))
                        .frame(width: size, height: size)
                        .position(x: random.value(0...600), y: random.value(20...300))
                        .blur(radius: random.value(6...16))
                }
                LinearGradient(colors: [Color(hex: "#6B4428"), Color(hex: "#2E1C12")], startPoint: .top, endPoint: .bottom)
                    .frame(height: 210)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                Ellipse().fill(Color(hex: "#F2B562").opacity(0.35)).frame(width: 300, height: 40).blur(radius: 14).offset(y: 230)
                DrinkIllustration(Sample.catalog.recipe("old_fashioned")!)
                    .frame(width: 330, height: 462)
                    .offset(x: 10, y: 36)
                    .blur(radius: 0.6)
                RadialGradient(colors: [.clear, .black.opacity(0.55)], center: .center, startRadius: 200, endRadius: 440)
            }
            .frame(width: 600, height: 600)
            .clipped()
        }
    }
}
