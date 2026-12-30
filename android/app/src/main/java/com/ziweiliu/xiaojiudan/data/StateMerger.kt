package com.ziweiliu.xiaojiudan.data

import com.ziweiliu.xiaojiudan.core.Day
import java.time.Instant

data class ImportCounts(val cabinet: Int = 0, val ingredients: Int = 0, val shopping: Int = 0,
    val favorites: Int = 0, val recipes: Int = 0, val preferences: Int = 0, val journal: Int = 0,
    val photos: Int = 0, val menus: Int = 0, val defaultMenuDeletions: Int = 0,
    val pours: Int = 0) {
    val total get() = cabinet + ingredients + shopping + favorites + recipes + preferences + journal + menus + defaultMenuDeletions + pours
    companion object {
        fun of(state: AppState, photos: Int = 0) = ImportCounts(state.cabinet.size, state.customIngredients.size,
            state.shoppingList.size, state.favorites.size, state.personalRecipes.size, state.preferredVersions.size,
            state.journal.size, photos, state.drinkMenus.size, state.deletedDefaultMenuIDs.size, state.pours.size)
    }
}
data class MergeResult(val state: AppState, val counts: ImportCounts)

/** Additive by default. Updating dated recipes/menus requires an explicit choice at the import action. */
object StateMerger {
    fun merge(local: AppState, incoming: AppState, availablePhotos: Set<String> = emptySet(), updateNewer: Boolean = false): MergeResult {
        fun <T, K> append(a: List<T>, b: List<T>, key: (T) -> K): List<T> {
            val keys = a.mapTo(mutableSetOf(), key)
            return a + b.filter { keys.add(key(it)) }
        }
        fun <T, K> dated(a: List<T>, b: List<T>, key: (T) -> K, date: (T) -> String): List<T> {
            val rows = a.associateByTo(linkedMapOf(), key)
            b.forEach { row -> val old = rows[key(row)]; if (old == null || updateNewer && Instant.parse(date(row)) > Instant.parse(date(old))) rows[key(row)] = row }
            return rows.values.toList()
        }
        val custom = append(local.customIngredients, incoming.customIngredients) { it.id }
        BackupValidation.parents(custom.mapNotNull { row -> row.parent?.let { row.id to it } }.toMap())
        val incomingCabinet = incoming.cabinet.groupBy { it.ingredient to it.brand }.values.map { rows ->
            rows.minBy { Instant.parse(it.addedAt) }.copy(isRunningLow = rows.all { it.isRunningLow })
        }
        val recipes = dated(local.personalRecipes, incoming.personalRecipes, { it.id }, { it.modifiedAt })
        val preferences = dated(local.preferredVersions, incoming.preferredVersions, { it.cocktail }, { it.modifiedAt })
        val logs = local.journal.associateByTo(linkedMapOf()) { it.id.uppercase() }
        var logChanges = 0; var photoChanges = 0
        incoming.journal.forEach { row ->
            val key = row.id.uppercase(); val old = logs[key]
            val photo = row.photo?.takeIf { key in availablePhotos }?.let { "photos/${old?.id ?: row.id}.jpg" }
            val merged = old?.copy(recipeSnapshot = old.recipeSnapshot ?: row.recipeSnapshot, photo = old.photo ?: photo,
                photoRevision = if (old.photo != null) old.photoRevision else row.photoRevision?.takeIf { photo != null })
                ?: row.copy(photo = photo, photoRevision = row.photoRevision?.takeIf { photo != null })
            if (merged != old) { logs[key] = merged; logChanges++; if (old?.photo == null && merged.photo != null) photoChanges++ }
        }
        // A backup deletion receipt cannot erase an existing local menu.
        val deletions = append(local.deletedDefaultMenuIDs, incoming.deletedDefaultMenuIDs.filter { id -> local.drinkMenus.none { it.string("id").equals(id, true) } }) { it.uppercase() }
        val menus = dated(local.drinkMenus, incoming.drinkMenus.filter { menu -> deletions.none { it.equals(menu.string("id"), true) } }, { it.string("id").uppercase() }, { it.string("modifiedAt") })
        // A day already poured on this phone stays as it is.
        val pours = append(local.pours, incoming.pours.filter { Day.parse(it.day) != null }) { it.day }
        val state = local.copy(cabinet = append(local.cabinet, incomingCabinet) { it.ingredient to it.brand },
            customIngredients = custom, shoppingList = append(local.shoppingList, incoming.shoppingList) { it.ingredient },
            favorites = append(local.favorites, incoming.favorites) { it.recipe }, personalRecipes = recipes,
            preferredVersions = preferences, journal = logs.values.toList(), drinkMenus = menus, deletedDefaultMenuIDs = deletions, pours = pours)
        return MergeResult(state, ImportCounts(state.cabinet.size - local.cabinet.size, custom.size - local.customIngredients.size,
            state.shoppingList.size - local.shoppingList.size, state.favorites.size - local.favorites.size,
            recipes.count { it !in local.personalRecipes }, preferences.count { it !in local.preferredVersions },
            logChanges, photoChanges, menus.count { it !in local.drinkMenus }, deletions.size - local.deletedDefaultMenuIDs.size, pours.size - local.pours.size))
    }
}
