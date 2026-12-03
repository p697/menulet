import Foundation
import CoreGraphics
import ImageIO

@main
enum IOSBackupContract {
    static func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        if !condition() { throw NSError(domain: "SchemaContract", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
    }

    static func jsonValue<T: Encodable>(_ value: T) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))
    }

    static func makeJPEG() throws -> Data {
        let colors: [UInt8] = [33, 100, 74, 255, 245, 199, 83, 255, 155, 47, 47, 255, 240, 232, 207, 255]
        let provider = CGDataProvider(data: Data(colors) as CFData)!
        let image = CGImage(width: 2, height: 2, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let bytes = NSMutableData()
        let output = CGImageDestinationCreateWithData(bytes, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        try require(CGImageDestinationFinalize(output), "Could not encode fixture JPEG")
        return bytes as Data
    }

    static func generate(_ destination: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: destination, withIntermediateDirectories: true)
        let date = ISO8601DateFormatter().date(from: "2026-10-23T10:20:30Z")!
        let catalog = try Catalog.bundled()
        let baseline = catalog.recipe("negroni")!
        var personal = baseline
        personal.id = "personal_schema_interop"
        personal.name = "家里的尼格罗尼 🍊"
        personal.versionName = "我的历史版本"
        personal.sourceRecipeID = baseline.id
        personal.sourceURL = "https://example.com/personal-schema-fixture"
        personal.sourceNote = "测试来源备注，保留扩展字段"
        personal.story = "双向备份测试：中文、日本語、العربية、emoji 🍸"
        personal.items[0] = RecipeItem("custom_interop_gin", Amount(35, .ml), note: "历史材料")
        personal.tips = ["这是夹具提示，不改用户配方。"]
        let custom = Ingredient(id: "custom_interop_gin", name: "家酿金酒", nameEn: "House gin", kind: .spirit, parent: "gin", abv: 0.43, vessel: .tallBottle, color: "#DCE8E4")
        let ingredients = [custom] + baseline.items.compactMap { catalog[$0.ingredient] }
        let snapshot = RecipeSnapshot(recipe: personal, servings: 3, brands: ["custom_interop_gin": "House Batch 23"],
            ingredients: ingredients, baseline: RecipeBaseline(recipe: baseline, brands: ["gin": "Original brand"], ingredients: baseline.items.compactMap { catalog[$0.ingredient] }))
        let journalID = UUID(uuidString: "11111111-2222-4333-8444-555555555555")!
        let drinkID = UUID(uuidString: "22222222-3333-4444-8555-666666666666")!
        var menu = DrinkMenu(id: UUID(uuidString: "33333333-4444-4555-8666-777777777777")!, title: "相聚 · Interop", now: date)
        menu.subtitle = "完整酒单设计和历史快照"
        menu.date = date
        menu.isPinned = true
        menu.usesIngredients = true
        menu.ingredients = ingredients
        menu.drinks = [DrinkMenu.Drink(id: drinkID, snapshot: snapshot)]
        menu.posterStyle = .gilded
        menu.paper = .kraft
        menu.showsMeasures = true
        var design = MenuDesign()
        design.artStyle = .watercolor
        design.showsTitle = false
        design.longImage = true
        design.pageCount = 2
        design.textScale = 1.1
        design.spacing = 1.2
        design.showsStrength = true
        design.layout = .right
        design.caption = "今晚有你 · Cheers"
        design.text = [drinkID.uuidString: .init(name: "House special", note: "仅酒单文案", illustrationOnRight: false)]
        design.stickers = [.init(id: UUID(uuidString: "44444444-5555-4666-8777-888888888888")!, asset: "orange", page: 1, x: 0.25, y: 0.75, size: 0.2, rotation: -15)]
        menu.design = design
        let tags = [JournalTag.preset(.makeAgain), .custom("自己写的标签 🍸")]
        let reason = ShoppingReason.forRecipe(baseline)
        let archive = DataExport.Archive(schemaVersion: 1, exportedAt: date, app: "Menulet iOS schema fixture",
            cabinet: [.init(ingredient: "custom_interop_gin", name: custom.name, brand: "House Batch 23", isRunningLow: true, addedAt: date)],
            customIngredients: [.init(id: custom.id.rawValue, name: custom.name, kind: "spirit", parent: "gin", createdAt: date, abv: 0.43)],
            shoppingList: [.init(ingredient: "campari", name: "金巴利", reason: reason.text, addedAt: date, storedReason: reason.stored)],
            favorites: [.init(recipe: personal.id, addedAt: date)],
            personalRecipes: [.init(id: personal.id, modifiedAt: date, recipe: try jsonValue(personal))],
            preferredVersions: [.init(cocktail: baseline.id, recipe: personal.id, modifiedAt: date)],
            journal: [.init(id: journalID, recipe: personal.id, title: personal.name, date: date, rating: 4,
                note: "原始手帐不改写\nsecond line", tags: tags.map(\.text), photo: "photos/\(journalID.uuidString).jpg", recipeSnapshot: try jsonValue(snapshot), storedTags: tags.map(\.stored)),
                .init(id: UUID(uuidString: "55555555-6666-4777-8888-999999999999")!, recipe: baseline.id, title: "无快照的旧记录", date: date, rating: 0, note: "保持历史缺失状态", tags: [], photo: nil, recipeSnapshot: nil)],
            drinkMenus: [menu], deletedDefaultMenuIDs: [UUID(uuidString: "DC27A301-6373-4E04-983D-38A8A0B2D103")!])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(archive)
        try data.write(to: destination.appending(path: "ios-schema1-data.json"), options: .atomic)
        let package = destination.appending(path: "Menulet-iOS-schema1")
        try files.createDirectory(at: package.appending(path: "photos"), withIntermediateDirectories: true)
        try data.write(to: package.appending(path: "data.json"), options: .atomic)
        try makeJPEG().write(to: package.appending(path: "photos/\(journalID.uuidString).jpg"), options: .atomic)
        let archiveURL = try DataExport.zipped(package)
        let target = destination.appending(path: "ios-schema1-complete.zip")
        if files.fileExists(atPath: target.path) { try files.removeItem(at: target) }
        try files.moveItem(at: archiveURL, to: target)
        try validate(target, reference: nil)
        print("GENERATED_IOS_SCHEMA1 \(target.path)")
    }

    static func validate(_ url: URL, reference: URL?) throws {
        let prepared = try DataImport.read(url)
        defer { prepared.discard() }
        let counts = prepared.counts
        try require(counts.cabinet == 1 && counts.ingredients == 1 && counts.shopping == 1 && counts.favorites == 1 && counts.recipes == 1 && counts.preferences == 1 && counts.journal == 2 && counts.menus == 1 && counts.defaultMenuDeletions == 1, "Eight entity collections or default-deletion receipt changed")
        try require(counts.photos == 1 && prepared.missingPhotos == 0, "Photo did not survive ZIP round trip")
        let journal = prepared.archive.journal.first { $0.recipeSnapshot != nil }!
        let snapshot = try JSONDecoder().decode(RecipeSnapshot.self, from: prepared.snapshots[journal.id]!)
        try require(snapshot.servings == 3 && snapshot.baseline?.recipe.id == "negroni" && snapshot.brands["custom_interop_gin"] == "House Batch 23", "Historical recipe context changed")
        try require(prepared.archive.journal.contains { $0.recipeSnapshot == nil }, "Legacy nil snapshot was fabricated")
        try require(prepared.archive.drinkMenus?.first?.design?.stickers?.first?.page == 1, "Menu design changed")
        if let reference {
            let expected = try DataImport.read(reference)
            defer { expected.discard() }
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let left = try JSONSerialization.jsonObject(with: encoder.encode(prepared.archive), options: .mutableContainers) as! NSMutableDictionary
            let right = try JSONSerialization.jsonObject(with: encoder.encode(expected.archive), options: .mutableContainers) as! NSMutableDictionary
            for key in ["app", "exportedAt"] { left.removeObject(forKey: key); right.removeObject(forKey: key) }
            try require(left == right, "Decoded iOS DTO fields differ after Android round trip")
            for id in expected.photos {
                let actualPhoto = try Data(contentsOf: prepared.photoURL(id)), expectedPhoto = try Data(contentsOf: expected.photoURL(id))
                try require(actualPhoto == expectedPhoto, "Photo bytes changed")
            }
        }
        print("SWIFT_ORIGINAL_IMPORT_VALIDATED eightEntities=true journal=2 photos=1 menus=1 historicalBaseline=true referenceEqual=\(reference != nil)")
    }

    static func main() throws {
        let arguments = CommandLine.arguments
        guard arguments.count >= 3 else { throw NSError(domain: "SchemaContract", code: 2) }
        let target = URL(fileURLWithPath: arguments[2])
        if arguments[1] == "generate" { try generate(target) }
        else { try validate(target, reference: arguments.count > 3 ? URL(fileURLWithPath: arguments[3]) : nil) }
    }
}
