import Catalog
import Foundation
import SwiftData

/// "导出我的数据": everything the user made, as a zip holding `data.json` and `photos/`.
///
/// It runs off the main thread on contexts of its own, reading journal photos a few at a time so a large journal
/// neither stalls the app nor fills memory. Each export works in a folder of its own, so one cut short never touches
/// another. `data.json` lists what the app shows: rows that sync duplicated are folded the way `AppModel.reload` folds
/// them. Recipes and snapshots inside go out exactly as stored (see `Archive.Entry.recipeSnapshot`).
enum DataExport {
    /// Bump for incompatible changes; optional stable-label metadata remains readable as schema 1.
    static let schemaVersion = 1
    /// Journal photos read per context: each batch's photos are let go before the next is read.
    static let photoBatch = 8

    /// Writes the archive into a fresh folder under `directory` and returns the zip. However it ends short, cancelled
    /// included, it takes its folder with it. `names` maps ingredient ids to the names the app shows; `progress`
    /// (0…1) is called off the main thread.
    @concurrent
    static func archive(from container: ModelContainer, names: [String: String], app: String, now: Date = .now,
                        progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let root = directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        do {
            // Photos are most of the work; data.json and the zip get the last tenth.
            let folder = try writeFolder(into: root, from: container, names: names, app: app, now: now) { progress($0 * 0.9) }
            try Task.checkCancellation()
            let zip = try zipped(folder)
            // Zipping can't be stopped halfway; one finished after the page let go is not handed over.
            try Task.checkCancellation()
            progress(1)
            return zip
        } catch {
            try? FileManager.default.removeItem(at: root)
            throw error
        }
    }

    /// Where exports are written, one folder each.
    static var directory: URL { FileManager.default.temporaryDirectory.appending(path: "Export", directoryHint: .isDirectory) }

    /// Removes what every export left behind. Only for when none can be running: at launch, and in tests.
    static func clear() { try? FileManager.default.removeItem(at: directory) }

    /// Removes a finished archive and its folder once it has been handed over.
    static func discard(_ zip: URL) { try? FileManager.default.removeItem(at: zip.deletingLastPathComponent()) }

    /// "Menulet-2026-10-11/" in `root`, with `data.json` and `photos/` in it. `progress` (0…1) follows the photos.
    static func writeFolder(into root: URL, from container: ModelContainer, names: [String: String], app: String, now: Date,
                            progress: (Double) -> Void) throws -> URL {
        let day = now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        let folder = root.appending(path: "Menulet-\(day)", directoryHint: .isDirectory)
        let photos = folder.appending(path: "photos", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)

        // Photos first, batch by batch, so the journal can say which entries have one.
        var byDate = FetchDescriptor<StoredLog>(sortBy: [SortDescriptor(\.date)])
        byDate.propertiesToFetch = [\.identifier]
        let ids = try ModelContext(container).fetch(byDate).map(\.identifier).uniqued(by: \.self)
        var photographed = Set<UUID>()
        for start in stride(from: 0, to: ids.count, by: photoBatch) {
            try Task.checkCancellation()
            let batch = Array(ids[start..<min(start + photoBatch, ids.count)])
            let context = ModelContext(container)
            for log in try context.fetch(FetchDescriptor<StoredLog>(predicate: #Predicate { batch.contains($0.identifier) })) {
                guard let photo = log.photo, photographed.insert(log.identifier).inserted else { continue }
                try photo.write(to: photos.appending(path: Self.photoName(log.identifier)))
            }
            progress(Double(start + batch.count) / Double(ids.count))
        }

        try Task.checkCancellation()
        let context = ModelContext(container)
        let storedMenus = try context.fetch(FetchDescriptor<StoredDrinkMenu>())
        // One row per thing, chosen as `AppModel.reload` chooses it; newest-first fetches are put back in order.
        let archive = Archive(
            schemaVersion: schemaVersion, exportedAt: now, app: app,
            cabinet: try context.fetch(FetchDescriptor<StoredItem>(sortBy: [SortDescriptor(\.addedAt)])).map {
                .init(ingredient: $0.ingredientID, name: names[$0.ingredientID], brand: $0.brand, isRunningLow: $0.isRunningLow,
                      addedAt: $0.addedAt, productID: $0.productID)
            },
            customIngredients: try context.fetch(FetchDescriptor<StoredCustomIngredient>(sortBy: [SortDescriptor(\.createdAt)]))
                .uniqued(by: \.identifier).map {
                    .init(id: $0.identifier, name: $0.name, kind: $0.kind, parent: $0.parentID, createdAt: $0.createdAt, abv: $0.abv)
                },
            shoppingList: try context.fetch(FetchDescriptor<StoredShoppingItem>(sortBy: [SortDescriptor(\.addedAt)]))
                .uniqued(by: \.ingredientID).map {
                    .init(ingredient: $0.ingredientID, name: names[$0.ingredientID], reason: $0.reason.map { ShoppingReason(stored: $0).text }, addedAt: $0.addedAt, storedReason: $0.reason)
                },
            favorites: try context.fetch(FetchDescriptor<StoredFavorite>(sortBy: [SortDescriptor(\.addedAt)]))
                .uniqued(by: \.recipeID).map { .init(recipe: $0.recipeID, addedAt: $0.addedAt) },
            personalRecipes: try context.fetch(FetchDescriptor<StoredRecipe>(sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)]))
                .uniqued(by: \.identifier).reversed().map {
                    .init(id: $0.identifier, modifiedAt: $0.modifiedAt, recipe: JSONValue(stored: $0.payload))
                },
            preferredVersions: try context.fetch(FetchDescriptor<StoredRecipePreference>(sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)]))
                .uniqued(by: \.cocktailID).reversed().map { .init(cocktail: $0.cocktailID, recipe: $0.recipeID, modifiedAt: $0.modifiedAt) },
            journal: try context.fetch(Self.entriesWithoutPhotos).uniqued(by: \.identifier).reversed().map {
                .init(id: $0.identifier, recipe: $0.recipeID, title: $0.title, date: $0.date, rating: $0.rating, note: $0.note, tags: $0.tags.map { JournalTag(stored: $0).text },
                      photo: photographed.contains($0.identifier) ? "photos/" + Self.photoName($0.identifier) : nil,
                      recipeSnapshot: $0.recipeSnapshot.flatMap(JSONValue.init(stored:)), storedTags: $0.tags)
            },
            drinkMenus: try StoredDrinkMenu.visible(in: storedMenus).map { try JSONDecoder().decode(DrinkMenu.self, from: $0.payload) },
            deletedDefaultMenuIDs: StoredDrinkMenu.deletedDefaultIDs(in: storedMenus).sorted { $0.uuidString < $1.uuidString },
            pours: try context.fetch(FetchDescriptor<StoredPour>(sortBy: [SortDescriptor(\.pouredAt, order: .reverse)])).uniqued(by: \.day).reversed().map {
                .init(day: $0.day, recipe: $0.recipeID, title: $0.title, colors: $0.colors, pouredAt: $0.pouredAt)
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(archive).write(to: folder.appending(path: "data.json"))
        return folder
    }

    private static func photoName(_ id: UUID) -> String { id.uuidString + ".jpg" }

    /// Every journal entry, newest first, leaving the photo and its thumbnail unread.
    private static var entriesWithoutPhotos: FetchDescriptor<StoredLog> {
        var descriptor = FetchDescriptor<StoredLog>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.propertiesToFetch = [\.identifier, \.recipeID, \.title, \.date, \.rating, \.note, \.tags, \.recipeSnapshot]
        return descriptor
    }

    /// The folder as a zip beside it: the system zips a folder it is asked to read "for uploading", and the zip is moved
    /// out before the system deletes it.
    static func zipped(_ folder: URL) throws -> URL {
        let target = folder.deletingLastPathComponent().appending(path: folder.lastPathComponent + ".zip")
        var coordination: NSError?
        var moving: Error?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordination) { zip in
            do { try FileManager.default.moveItem(at: zip, to: target) } catch { moving = error }
        }
        if let error = coordination ?? moving { throw error }
        try? FileManager.default.removeItem(at: folder)
        return target
    }

    /// `data.json`.
    struct Archive: Codable, Sendable {
        let schemaVersion: Int
        let exportedAt: Date
        let app: String
        let cabinet: [Bottle]
        let customIngredients: [CustomIngredient]
        let shoppingList: [ShoppingItem]
        let favorites: [Favorite]
        let personalRecipes: [PersonalRecipe]
        let preferredVersions: [Preference]
        let journal: [Entry]
        var drinkMenus: [DrinkMenu]? = nil
        /// Optional for schema-1 compatibility. Deletion receipts keep defaults from returning after restore.
        var deletedDefaultMenuIDs: [UUID]? = nil
        /// What was poured each day; absent from backups made before it was kept.
        var pours: [Pour]? = nil

        struct Bottle: Codable, Sendable {
            let ingredient: String; let name: String?; let brand: String?; let isRunningLow: Bool; let addedAt: Date
            var productID: String? = nil
        }
        struct CustomIngredient: Codable, Sendable { let id: String; let name: String; let kind: String; let parent: String?; let createdAt: Date; var abv: Double? = nil }
        /// Raw stable labels are optional additions to schema 1; older exports still restore via their readable text.
        struct ShoppingItem: Codable, Sendable { let ingredient: String; let name: String?; let reason: String?; let addedAt: Date; var storedReason: String? = nil }
        struct Favorite: Codable, Sendable { let recipe: String; let addedAt: Date }
        struct PersonalRecipe: Codable, Sendable { let id: String; let modifiedAt: Date; let recipe: JSONValue? }
        struct Pour: Codable, Sendable { let day: String; let recipe: String; let title: String; let colors: [String]; let pouredAt: Date }
        struct Preference: Codable, Sendable { let cocktail: String; let recipe: String; let modifiedAt: Date }
        struct Entry: Codable, Sendable {
            let id: UUID
            let recipe: String?
            let title: String
            let date: Date
            let rating: Int
            let note: String
            let tags: [String]
            /// The photo's path inside the archive.
            let photo: String?
            /// What was actually made, as recorded: built-in text in the catalog's own words (Simplified Chinese, with
            /// `nameEn` and ids beside it), so it reads the same in any language; `title` is the name the app showed.
            let recipeSnapshot: JSONValue?
            var storedTags: [String]? = nil
        }
    }
}

/// Any JSON, kept as it was stored.
enum JSONValue: Codable, Sendable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    init?(stored data: Data) {
        guard let value = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        self = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}
