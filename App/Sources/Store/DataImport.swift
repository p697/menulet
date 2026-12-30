import Catalog
import Engine
import Foundation
import ImageIO
import SwiftData

/// Validates an archive before offering any write. A preparation owns a temporary directory containing only
/// validated photos, named by journal UUID; ZIP member paths are never used as filesystem destinations.
enum DataImport {
    enum Failure: Error, LocalizedError {
        case invalid, unsupported, tooLarge, unsavedStore
        var errorDescription: String? {
            switch self {
            case .invalid: L10n.tr("这份备份不完整或已损坏，请重新选择小酒单导出的文件。")
            case .unsupported: L10n.tr("暂不支持这份备份的格式，请更新小酒单后再试。")
            case .tooLarge: L10n.tr("备份过大。文件及解压后的总大小不能超过 256 MB，单张照片不能超过 16 MB。")
            case .unsavedStore: L10n.tr("当前无法保存数据，请重新打开小酒单后再恢复。")
            }
        }
    }

    struct Prepared: Identifiable, Sendable {
        let id: UUID
        let archive: DataExport.Archive
        let folder: URL
        let recipes: [String: Data]
        let snapshots: [UUID: Data]
        let photos: Set<UUID>
        let missingPhotos: Int
        var counts: Counts { Counts(cabinet: archive.cabinet.count, ingredients: archive.customIngredients.count,
                                   shopping: archive.shoppingList.count, favorites: archive.favorites.count,
                                   recipes: archive.personalRecipes.count, preferences: archive.preferredVersions.count,
                                   journal: archive.journal.count, photos: photos.count, menus: archive.drinkMenus?.count ?? 0,
                                   defaultMenuDeletions: archive.deletedDefaultMenuIDs?.count ?? 0,
                                   pours: archive.pours?.count ?? 0) }
        func photoURL(_ id: UUID) -> URL { folder.appending(path: id.uuidString + ".photo") }
        func thumbnailURL(_ id: UUID) -> URL { folder.appending(path: id.uuidString + ".thumb") }
        func discard() { try? FileManager.default.removeItem(at: folder) }
    }

    struct Counts: Sendable, Equatable {
        var cabinet = 0, ingredients = 0, shopping = 0, favorites = 0, recipes = 0, preferences = 0, journal = 0, photos = 0, menus = 0, defaultMenuDeletions = 0, pours = 0
        var total: Int { cabinet + ingredients + shopping + favorites + recipes + preferences + journal + menus + defaultMenuDeletions + pours }
    }

    @concurrent
    static func prepare(_ url: URL) async throws -> Prepared {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        var coordination: NSError?
        var result: Result<Prepared, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordination) { coordinated in
            result = Result { try read(coordinated) }
        }
        if let coordination { throw coordination }
        guard let result else { throw Failure.invalid }
        let prepared = try result.get()
        do { try Task.checkCancellation(); return prepared }
        catch { prepared.discard(); throw error }
    }

    static func read(_ url: URL) throws -> Prepared {
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true else { throw Failure.invalid }
        guard let size = values.fileSize, size <= BackupZIP.maximumBytes else { throw Failure.tooLarge }
        let bytes = try Data(contentsOf: url, options: .mappedIfSafe)
        let zip: BackupZIP?, json: Data, prefix: String
        do {
            if bytes.prefix(2) == Data("PK".utf8) {
                let reader = try BackupZIP(data: bytes)
                let candidates = reader.entries.filter { $0.path == "data.json" || $0.path.hasSuffix("/data.json") }
                guard candidates.count == 1, let entry = candidates.first else { throw Failure.invalid }
                prefix = String(entry.path.dropLast("data.json".count))
                guard prefix.isEmpty || prefix.split(separator: "/").count == 1 else { throw Failure.invalid }
                json = try reader.read(entry, limit: 16 * 1_024 * 1_024)
                zip = reader
            } else {
                guard bytes.count <= 16 * 1_024 * 1_024 else { throw Failure.tooLarge }
                json = bytes; zip = nil; prefix = ""
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            // Check the version before decoding rows so a future format gives an actionable error.
            struct Header: Decodable { let schemaVersion: Int }
            guard try decoder.decode(Header.self, from: json).schemaVersion == 1 else { throw Failure.unsupported }
            let archive = try decoder.decode(DataExport.Archive.self, from: json)
            let payload = try validate(archive)
            let id = UUID()
            let folder = FileManager.default.temporaryDirectory.appending(path: "Restore-" + id.uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var photos = Set<UUID>(), missing = 0
            do {
                let entries = Dictionary(uniqueKeysWithValues: (zip?.entries ?? []).map { ($0.path, $0) })
                for row in archive.journal {
                    try Task.checkCancellation()
                    guard let path = row.photo else { continue }
                    guard path == "photos/" + row.id.uuidString + ".jpg" else { throw Failure.invalid }
                    guard let zip else { missing += 1; continue }
                    guard let entry = entries[prefix + path] else { throw Failure.invalid }
                    let data = try zip.read(entry, limit: 16 * 1_024 * 1_024)
                    let thumbnail = try thumbnail(data)
                    try data.write(to: folder.appending(path: row.id.uuidString + ".photo"), options: .atomic)
                    try thumbnail.write(to: folder.appending(path: row.id.uuidString + ".thumb"), options: .atomic)
                    photos.insert(row.id)
                }
                return Prepared(id: id, archive: archive, folder: folder, recipes: payload.recipes, snapshots: payload.snapshots,
                                photos: photos, missingPhotos: missing)
            } catch { try? FileManager.default.removeItem(at: folder); throw error }
        } catch let error as BackupZIP.Failure {
            switch error { case .invalid: throw Failure.invalid; case .unsupported: throw Failure.unsupported; case .tooLarge: throw Failure.tooLarge }
        } catch is DecodingError { throw Failure.invalid }
    }

    private static func validate(_ archive: DataExport.Archive) throws -> (recipes: [String: Data], snapshots: [UUID: Data]) {
        let total = archive.cabinet.count + archive.customIngredients.count + archive.shoppingList.count + archive.favorites.count
            + archive.personalRecipes.count + archive.preferredVersions.count + archive.journal.count + (archive.drinkMenus?.count ?? 0)
            + (archive.pours?.count ?? 0)
        guard total <= 20_000 else { throw Failure.tooLarge }
        func identifier(_ value: String) -> Bool { !value.isEmpty && value.utf8.count <= 256 && !value.contains("\0") }
        func unique<T: Hashable>(_ values: [T]) -> Bool { Set(values).count == values.count }
        guard unique(archive.customIngredients.map(\.id)), unique(archive.personalRecipes.map(\.id)),
              unique(archive.preferredVersions.map(\.cocktail)), unique(archive.journal.map(\.id)),
              unique(archive.shoppingList.map(\.ingredient)), unique(archive.favorites.map(\.recipe)) else { throw Failure.invalid }
        guard archive.cabinet.allSatisfy({ identifier($0.ingredient) && ($0.brand?.utf8.count ?? 0) <= 1_000 }),
              archive.customIngredients.allSatisfy({ identifier($0.id) && $0.id.hasPrefix(IngredientID.customPrefix)
                  && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.name.utf8.count <= 1_000
                  && ($0.abv.map { $0.isFinite && (0...1).contains($0) } ?? true)
                  && IngredientKind(rawValue: $0.kind) != nil && ($0.parent.map(identifier) ?? true) && $0.parent != $0.id }),
              archive.shoppingList.allSatisfy({ identifier($0.ingredient) && ($0.reason?.utf8.count ?? 0) <= 20_000 && ($0.storedReason?.utf8.count ?? 0) <= 20_000 }),
              archive.favorites.allSatisfy({ identifier($0.recipe) }),
              archive.preferredVersions.allSatisfy({ identifier($0.cocktail) && identifier($0.recipe) }),
              archive.journal.allSatisfy({ ($0.recipe.map(identifier) ?? true) && $0.title.utf8.count <= 2_000
                  && $0.note.utf8.count <= 100_000 && (0...5).contains($0.rating) && $0.tags.count <= 100
                  && $0.tags.allSatisfy { $0.utf8.count <= 2_000 } && ($0.storedTags?.count ?? 0) <= 100
                  && ($0.storedTags?.allSatisfy { $0.utf8.count <= 2_000 } ?? true) }) else { throw Failure.invalid }
        guard (archive.pours ?? []).allSatisfy({ $0.day.utf8.count <= 16 && identifier($0.recipe) && $0.title.utf8.count <= 2_000
            && $0.colors.count <= 8 && $0.colors.allSatisfy { $0.utf8.count <= 16 } }) else { throw Failure.invalid }
        // Avoid parent cycles: the matcher walks ingredient ancestry when deciding what a bottle can make.
        let parents = Dictionary(uniqueKeysWithValues: archive.customIngredients.compactMap { row in row.parent.map { (row.id, $0) } })
        try validateParents(parents)
        guard unique((archive.drinkMenus ?? []).map(\.id)), (archive.drinkMenus ?? []).allSatisfy(\.isValid) else { throw Failure.invalid }
        let deletedDefaults = archive.deletedDefaultMenuIDs ?? []
        guard unique(deletedDefaults), Set(deletedDefaults).isSubset(of: DefaultDrinkMenus.ids),
              Set(deletedDefaults).isDisjoint(with: (archive.drinkMenus ?? []).map(\.id)) else { throw Failure.invalid }
        for menu in archive.drinkMenus ?? [] {
            let snapshots = menu.drinks.map(\.snapshot)
            guard snapshots.allSatisfy({ valid($0.recipe) }) else { throw Failure.invalid }
            let ingredients = menu.ingredients + snapshots.flatMap(\.ingredients)
            guard ingredients.allSatisfy({ identifier($0.id.rawValue) && ($0.abv.map { $0.isFinite && (0...1).contains($0) } ?? true) }) else { throw Failure.invalid }
            try validateParents(Dictionary(ingredients.compactMap { item in item.parent.map { (item.id.rawValue, $0.rawValue) } }, uniquingKeysWith: { first, _ in first }))
        }
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        var recipes: [String: Data] = [:], snapshots: [UUID: Data] = [:]
        for row in archive.personalRecipes {
            guard identifier(row.id), let value = row.recipe else { throw Failure.invalid }
            let data = try encoder.encode(value), recipe = try decoder.decode(Recipe.self, from: data)
            guard recipe.id == row.id, recipe.isPersonal, valid(recipe) else { throw Failure.invalid }
            recipes[row.id] = data
        }
        for row in archive.journal {
            guard let value = row.recipeSnapshot else { continue }
            let data = try encoder.encode(value), snapshot = try decoder.decode(RecipeSnapshot.self, from: data)
            guard valid(snapshot.recipe), (1...1_000).contains(snapshot.servings), snapshot.ingredients.count <= 200,
                  unique(snapshot.ingredients.map(\.id)), snapshot.baseline.map({ valid($0.recipe) && unique($0.ingredients.map(\.id)) }) ?? true else { throw Failure.invalid }
            snapshots[row.id] = data
        }
        return (recipes, snapshots)
    }

    /// Catalog builds ancestor and descendant indexes. Bound their depth before accepting persistent input,
    /// including acyclic chains which would otherwise expand quadratically on every launch.
    static func validateParents(_ parents: [String: String]) throws {
        for start in parents.keys {
            var visited = Set<String>(), next: String? = start
            while let current = next {
                guard visited.insert(current).inserted, visited.count <= 32 else { throw Failure.invalid }
                next = parents[current]
            }
        }
    }

    private static func valid(_ recipe: Recipe) -> Bool {
        !recipe.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && recipe.name.utf8.count <= 2_000
            && !recipe.items.isEmpty && recipe.items.count <= 100 && !recipe.steps.isEmpty && recipe.steps.count <= 100
            && recipe.items.allSatisfy { !$0.ingredient.rawValue.isEmpty && $0.amount.value.isFinite && $0.amount.value > 0 && $0.amount.value <= 1_000_000 }
            && recipe.steps.allSatisfy { $0.utf8.count <= 20_000 }
    }

    private static func thumbnail(_ data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 64_000_000 / height,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 360] as CFDictionary) else { throw Failure.invalid }
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result, "public.jpeg" as CFString, 1, nil) else { throw Failure.invalid }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Failure.invalid }
        return result as Data
    }
}
