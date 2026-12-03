package com.ziweiliu.xiaojiudan.data

/** Existing over-limit or missing-photo data can be repaired without allowing mixed-in additions. */
internal object StateRecoveryPolicy {
    fun permits(old: AppState, next: AppState): Boolean {
        if (next.settings.language !in setOf("system", "zh-Hans", "zh-Hant", "en", "ja", "ko", "de", "es", "tr", "fr-FR", "pt-BR", "ru-RU", "uk-UA", "vi-VN", "th-TH", "hi-IN", "es-419", "it-IT", "pt-PT", "ar") ||
            next.settings.theme !in setOf("system", "light", "dark") || next.settings.volumeUnit !in setOf("auto", "ml", "oz") ||
            next.settings.artStyle !in setOf("handdrawn", "watercolor")) return false
        fun <T> subset(before: List<T>, after: List<T>) = before.groupingBy { it }.eachCount().let { counts ->
            after.groupingBy { it }.eachCount().all { (value, count) -> count <= counts.getOrDefault(value, 0) }
        }
        if (!subset(old.cabinet, next.cabinet) || !subset(old.customIngredients, next.customIngredients) ||
            !subset(old.shoppingList, next.shoppingList) || !subset(old.favorites, next.favorites) ||
            !subset(old.personalRecipes, next.personalRecipes) || !subset(old.preferredVersions, next.preferredVersions) ||
            !subset(old.drinkMenus, next.drinkMenus)) return false
        val logs = old.journal.associateBy { it.id.uppercase() }
        if (!next.journal.all { entry ->
            val original = logs[entry.id.uppercase()] ?: return@all false
            entry == original || entry == original.copy(photo = null, photoRevision = null)
        }) return false
        // Removing a built-in menu also writes its bounded deletion receipt; it does not add content.
        val removedDefaults = old.drinkMenus.filterNot { it in next.drinkMenus }.map { it.string("id").uppercase() }
            .filter { it in BackupValidation.defaultMenuIDs }
        return next.deletedDefaultMenuIDs.all { id -> old.deletedDefaultMenuIDs.any { it.equals(id, true) } || id.uppercase() in removedDefaults }
    }
}
