package com.ziweiliu.xiaojiudan.data

/** Saves one personal recipe row, optionally as the preferred version of its cocktail. */
internal fun AppState.withPersonalRecipe(record: PersonalRecipeRecord, preferredFor: String?): AppState = copy(
    personalRecipes = personalRecipes.filterNot { it.id == record.id } + record,
    preferredVersions = if (preferredFor == null) preferredVersions
        else preferredVersions.filterNot { it.cocktail == preferredFor } + RecipePreferenceRecord(preferredFor, record.id, record.modifiedAt),
)
