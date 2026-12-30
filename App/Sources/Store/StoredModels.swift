import Foundation
import SwiftData

// Persistent user data. Every property has a default and there are no unique constraints,
// so the schema stays compatible with CloudKit sync. Duplicates that sync may create are
// collapsed when the app reads the data (see `AppModel.reload`, `DataExport`).

extension Sequence {
    /// The first element for each key, in order: how duplicated rows are folded on reading.
    func uniqued<Key: Hashable>(by key: (Element) -> Key) -> [Element] {
        var seen = Set<Key>()
        return filter { seen.insert(key($0)).inserted }
    }
}

/// An ingredient the user has at home.
@Model
final class StoredItem {
    var ingredientID: String = ""
    var brand: String?
    var productID: String?
    var isRunningLow: Bool = false
    var addedAt: Date = Date.now

    init(ingredientID: String, brand: String? = nil, addedAt: Date = .now, productID: String? = nil) {
        self.ingredientID = ingredientID
        self.brand = brand
        self.productID = productID
        self.addedAt = addedAt
    }
}

/// A user-defined ingredient. `parentID` says what catalog ingredient it counts as.
@Model
final class StoredCustomIngredient {
    var identifier: String = ""
    var name: String = ""
    var kind: String = "spirit"
    var parentID: String?
    var abv: Double?
    var createdAt: Date = Date.now

    init(identifier: String, name: String, kind: String, parentID: String?, abv: Double? = nil) {
        self.identifier = identifier
        self.name = name
        self.kind = kind
        self.parentID = parentID
        self.abv = abv
    }
}

@Model
final class StoredShoppingItem {
    var ingredientID: String = ""
    /// A versioned ShoppingReason string, or a legacy sentence. No schema migration is required.
    var reason: String?
    var addedAt: Date = Date.now

    init(ingredientID: String, reason: String?) {
        self.ingredientID = ingredientID
        self.reason = reason
    }
}

@Model
final class StoredFavorite {
    var recipeID: String = ""
    var addedAt: Date = Date.now

    init(recipeID: String) { self.recipeID = recipeID }
}

@Model
final class StoredLog {
    var identifier: UUID = UUID()
    var recipeID: String?
    var title: String = ""
    var date: Date = Date.now
    var rating: Int = 0
    var note: String = ""
    /// Versioned JournalTag strings; legacy labels remain readable by the same decoder.
    var tags: [String] = []
    @Attribute(.externalStorage) var photo: Data?
    /// A small JPEG of `photo` for lists, written whenever the photo changes.
    var thumbnail: Data?
    var recipeSnapshot: Data?

    init(identifier: UUID = UUID(), recipeID: String?, title: String, date: Date) {
        self.identifier = identifier
        self.recipeID = recipeID
        self.title = title
        self.date = date
    }
}

@Model
final class StoredRecipe {
    var identifier: String = ""
    var payload: Data = Data()
    var modifiedAt: Date = Date.now
    init(identifier: String, payload: Data) { self.identifier = identifier; self.payload = payload }
}

@Model
final class StoredRecipePreference {
    var cocktailID: String = ""
    var recipeID: String = ""
    var modifiedAt: Date = Date.now
    init(cocktailID: String, recipeID: String) { self.cocktailID = cocktailID; self.recipeID = recipeID }
}

/// The drink poured on a day. One row a day is meant; where sync leaves two, the later pour stands.
@Model
final class StoredPour {
    /// "2026-12-30", in the reader's own time.
    var day: String = ""
    var recipeID: String = ""
    var title: String = ""
    /// The drink's colours, so the day keeps them when a recipe is changed or gone.
    var colors: [String] = []
    var pouredAt: Date = Date.now

    init(day: String, recipeID: String, title: String, colors: [String], pouredAt: Date = .now) {
        self.day = day; self.recipeID = recipeID; self.title = title; self.colors = colors; self.pouredAt = pouredAt
    }
}

/// A saved menu payload; model defaults keep the new entity compatible with private CloudKit.
@Model
final class StoredDrinkMenu {
    var identifier: UUID = UUID()
    var payload: Data = Data()
    var modifiedAt: Date = Date.now
    init(identifier: UUID, payload: Data, modifiedAt: Date) {
        self.identifier = identifier; self.payload = payload; self.modifiedAt = modifiedAt
    }
}

enum Store {
    static let schema = Schema([StoredItem.self, StoredCustomIngredient.self, StoredShoppingItem.self, StoredFavorite.self, StoredLog.self, StoredRecipe.self, StoredRecipePreference.self, StoredDrinkMenu.self, StoredPour.self])

    /// Where this session's data lives.
    enum Mode: Sendable {
        /// In the store file, synced through the user's iCloud when the account allows.
        case synced
        /// In the store file on this device only: the iCloud-backed store could not be opened this time.
        case localOnly
        /// In memory only: the store file itself could not be opened, so nothing from this session outlives it.
        case unsaved
    }

    nonisolated(unsafe) private(set) static var mode = Mode.synced

    /// The app's container. Syncs through the user's private iCloud database when available.
    /// If CloudKit cannot be set up, the same store file opens without sync, so nothing the user made is hidden.
    static func makeContainer(inMemory: Bool) -> ModelContainer {
        if inMemory {
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            return try! ModelContainer(for: schema, configurations: configuration)
        }
        // A fresh install has no Application Support directory yet; Core Data will not create it.
        let support = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        let url = support.appending(path: "default.store")
        do {
            return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .automatic))
        } catch {
            print("iCloud store unavailable, opening the same store without sync: \(error)")
        }
        if let container = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)) {
            mode = .localOnly
            return container
        }
        // The file itself is unreadable. Keep the app usable for this session rather than crash on every launch.
        print("Store file unreadable; running in memory for this session")
        mode = .unsaved
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try! ModelContainer(for: schema, configurations: configuration)
    }
}
