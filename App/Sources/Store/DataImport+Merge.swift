import Catalog
import Engine
import Foundation
import SwiftData

extension DataImport {
    /// Only this import is rolled back on failure. Existing pending changes are saved before taking the baseline;
    /// if that save fails, no import edits begin. No await inside this transaction lets another app action interleave.
    @MainActor
    static func merge(_ prepared: Prepared, into context: ModelContext, persist: (() throws -> Void)? = nil) throws -> Counts {
        if context.hasChanges { try context.save() }
        let autosave = context.autosaveEnabled
        context.autosaveEnabled = false
        defer { context.autosaveEnabled = autosave }
        do {
            let archive = prepared.archive
            var result = Counts()
            let custom = try context.fetch(FetchDescriptor<StoredCustomIngredient>())
            var ingredientIDs = Set(custom.map(\.identifier))
            // Include kept local parents in the cycle check, not just those in the backup.
            var parents = Dictionary(custom.compactMap { row in row.parentID.map { (row.identifier, $0) } }, uniquingKeysWith: { first, _ in first })
            for row in archive.customIngredients where !ingredientIDs.contains(row.id) { parents[row.id] = row.parent }
            try validateParents(parents)
            for row in archive.customIngredients where ingredientIDs.insert(row.id).inserted {
                let stored = StoredCustomIngredient(identifier: row.id, name: row.name, kind: row.kind, parentID: row.parent, abv: row.abv)
                stored.createdAt = row.createdAt; context.insert(stored); result.ingredients += 1
            }
            let personal = try context.fetch(FetchDescriptor<StoredRecipe>(sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)])).uniqued(by: \.identifier)
            let recipes = Dictionary(uniqueKeysWithValues: personal.map { ($0.identifier, $0) })
            for row in archive.personalRecipes {
                guard let payload = prepared.recipes[row.id] else { throw Failure.invalid }
                if let stored = recipes[row.id] {
                    guard row.modifiedAt > stored.modifiedAt else { continue }
                    stored.payload = payload; stored.modifiedAt = row.modifiedAt
                } else {
                    let stored = StoredRecipe(identifier: row.id, payload: payload)
                    stored.modifiedAt = row.modifiedAt; context.insert(stored)
                }
                result.recipes += 1
            }
            struct BottleKey: Hashable { let ingredient: String; let brand: String? }
            var bottles = Set(try context.fetch(FetchDescriptor<StoredItem>()).map { BottleKey(ingredient: $0.ingredientID, brand: $0.brand) })
            let incomingBottles = Dictionary(grouping: archive.cabinet, by: { BottleKey(ingredient: $0.ingredient, brand: $0.brand) })
            for (key, rows) in incomingBottles where bottles.insert(key).inserted {
                guard let row = rows.min(by: { $0.addedAt < $1.addedAt }) else { continue }
                let stored = StoredItem(ingredientID: row.ingredient, brand: row.brand, addedAt: row.addedAt, productID: row.productID)
                stored.isRunningLow = rows.allSatisfy(\.isRunningLow); context.insert(stored); result.cabinet += 1
            }
            var shopping = Set(try context.fetch(FetchDescriptor<StoredShoppingItem>()).map(\.ingredientID))
            for row in archive.shoppingList where shopping.insert(row.ingredient).inserted {
                let stored = StoredShoppingItem(ingredientID: row.ingredient, reason: row.storedReason ?? row.reason.map { ShoppingReason(stored: $0).stored })
                stored.addedAt = row.addedAt; context.insert(stored); result.shopping += 1
            }
            var favorites = Set(try context.fetch(FetchDescriptor<StoredFavorite>()).map(\.recipeID))
            for row in archive.favorites where favorites.insert(row.recipe).inserted {
                let stored = StoredFavorite(recipeID: row.recipe)
                stored.addedAt = row.addedAt; context.insert(stored); result.favorites += 1
            }
            let existingPreferences = try context.fetch(FetchDescriptor<StoredRecipePreference>(sortBy: [SortDescriptor(\.modifiedAt, order: .reverse)])).uniqued(by: \.cocktailID)
            let preferences = Dictionary(uniqueKeysWithValues: existingPreferences.map { ($0.cocktailID, $0) })
            for row in archive.preferredVersions {
                if let stored = preferences[row.cocktail] {
                    guard row.modifiedAt > stored.modifiedAt else { continue }
                    stored.recipeID = row.recipe; stored.modifiedAt = row.modifiedAt
                } else {
                    let stored = StoredRecipePreference(cocktailID: row.cocktail, recipeID: row.recipe)
                    stored.modifiedAt = row.modifiedAt; context.insert(stored)
                }
                result.preferences += 1
            }
            let existingLogs = try context.fetch(FetchDescriptor<StoredLog>(sortBy: [SortDescriptor(\.date, order: .reverse)])).uniqued(by: \.identifier)
            let logs = Dictionary(uniqueKeysWithValues: existingLogs.map { ($0.identifier, $0) })
            for row in archive.journal {
                if let stored = logs[row.id] {
                    // A data.json-only restore can be completed later with its ZIP. Never replace a local photo,
                    // note or other editable field; snapshots describe the immutable original preparation.
                    var completed = false
                    if stored.recipeSnapshot == nil, let snapshot = prepared.snapshots[row.id] {
                        stored.recipeSnapshot = snapshot; completed = true
                    }
                    if prepared.photos.contains(row.id), stored.photo == nil {
                        stored.photo = try Data(contentsOf: prepared.photoURL(row.id))
                        stored.thumbnail = try Data(contentsOf: prepared.thumbnailURL(row.id))
                        result.photos += 1; completed = true
                    }
                    if completed { result.journal += 1 }
                    continue
                }
                let stored = StoredLog(identifier: row.id, recipeID: row.recipe, title: row.title, date: row.date)
                stored.rating = row.rating; stored.note = row.note
                stored.tags = row.storedTags ?? row.tags.map { JournalTag(stored: $0).stored }
                stored.recipeSnapshot = prepared.snapshots[row.id]
                if prepared.photos.contains(row.id) {
                    stored.photo = try Data(contentsOf: prepared.photoURL(row.id))
                    stored.thumbnail = try Data(contentsOf: prepared.thumbnailURL(row.id))
                    result.photos += 1
                }
                context.insert(stored); result.journal += 1
            }
            let menuRows = try context.fetch(FetchDescriptor<StoredDrinkMenu>())
            let existingMenus = StoredDrinkMenu.visible(in: menuRows)
            let menus = Dictionary(uniqueKeysWithValues: existingMenus.map { ($0.identifier, $0) })
            var deleted = StoredDrinkMenu.deletedDefaultIDs(in: menuRows)
            for id in archive.deletedDefaultMenuIDs ?? [] where !deleted.contains(id) {
                // Restore merges must not erase a locally edited menu. An untouched starter can be suppressed,
                // so restoring onto a fresh install still respects the deletion recorded in the backup.
                if let local = menus[id], let preset = DefaultDrinkMenus.allCases.first(where: { $0.id == id }),
                   local.modifiedAt > preset.initialRevision { continue }
                context.insert(StoredDrinkMenu.deletion(ofDefault: id)); deleted.insert(id); result.defaultMenuDeletions += 1
            }
            for menu in archive.drinkMenus ?? [] where !deleted.contains(menu.id) {
                let payload = try JSONEncoder().encode(menu)
                if let stored = menus[menu.id] {
                    guard menu.modifiedAt > stored.modifiedAt else { continue }
                    stored.payload = payload; stored.modifiedAt = menu.modifiedAt
                } else {
                    context.insert(StoredDrinkMenu(identifier: menu.id, payload: payload, modifiedAt: menu.modifiedAt))
                }
                result.menus += 1
            }
            // A day already poured on this phone stays as it is.
            var pours = Set(try context.fetch(FetchDescriptor<StoredPour>()).map(\.day))
            for row in archive.pours ?? [] where Day(row.day) != nil && pours.insert(row.day).inserted {
                context.insert(StoredPour(day: row.day, recipeID: row.recipe, title: row.title, colors: row.colors, pouredAt: row.pouredAt))
                result.pours += 1
            }
            if let persist { try persist() } else { try context.save() }
            return result
        } catch {
            context.rollback()
            throw error
        }
    }
}
