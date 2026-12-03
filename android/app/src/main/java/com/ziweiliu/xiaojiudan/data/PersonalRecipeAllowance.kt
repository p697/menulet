package com.ziweiliu.xiaojiudan.data

import com.ziweiliu.xiaojiudan.core.PlusAccess

/** A save the free tier cannot hold. Nothing was written; the screen keeps its draft and offers Menulet Plus. */
class PlusRequiredException : Exception("Menulet Plus is required to keep another personal recipe")

/**
 * Whether one write adds a personal recipe row beyond the free allowance, counting new rows in the order added. Rows
 * already saved always fit, so recipes over the limit (after a refund or an import) stay editable, and deleting one
 * frees a slot. Imports merge without this check, as on iOS.
 */
internal fun exceedsFreeRecipeAllowance(old: AppState, next: AppState): Boolean {
    val saved = old.personalRecipes.mapTo(mutableSetOf()) { it.id }
    for (record in next.personalRecipes) {
        if (!PlusAccess.freeTierCanSaveRecipe(record.id, saved)) return true
        saved += record.id
    }
    return false
}

/** Saves one personal recipe row, optionally as the preferred version of its cocktail. */
internal fun AppState.withPersonalRecipe(record: PersonalRecipeRecord, preferredFor: String?): AppState = copy(
    personalRecipes = personalRecipes.filterNot { it.id == record.id } + record,
    preferredVersions = if (preferredFor == null) preferredVersions
        else preferredVersions.filterNot { it.cocktail == preferredFor } + RecipePreferenceRecord(preferredFor, record.id, record.modifiedAt),
)
