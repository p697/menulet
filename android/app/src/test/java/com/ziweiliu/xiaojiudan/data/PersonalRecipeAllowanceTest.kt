package com.ziweiliu.xiaojiudan.data

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.*
import org.junit.Test

class PersonalRecipeAllowanceTest {
    private fun recipe(id: String, cocktail: String = "daiquiri") =
        PersonalRecipeRecord(id, "2026-11-05T00:00:00Z", JsonObject(mapOf("id" to JsonPrimitive(id), "cocktailID" to JsonPrimitive(cocktail))))
    private val two = AppState(personalRecipes = listOf(recipe("personal_a"), recipe("personal_b")))

    @Test fun thirdNewRecipeExceedsTheFreeAllowance() {
        val one = AppState(personalRecipes = listOf(recipe("personal_a")))
        assertFalse(exceedsFreeRecipeAllowance(one, two))
        assertTrue(exceedsFreeRecipeAllowance(two, two.withPersonalRecipe(recipe("personal_c"), preferredFor = "daiquiri")))
    }

    @Test fun existingRecipesStayEditableOverTheLimitAndDeletingFreesASlot() {
        val imported = AppState(personalRecipes = (1..4).map { recipe("personal_$it") })
        assertFalse(exceedsFreeRecipeAllowance(imported, imported.withPersonalRecipe(recipe("personal_3").copy(modifiedAt = "2026-11-06T00:00:00Z"), null)))
        assertTrue(exceedsFreeRecipeAllowance(imported, imported.withPersonalRecipe(recipe("personal_5"), null)))
        val deleted = two.copy(personalRecipes = two.personalRecipes.drop(1))
        assertFalse(exceedsFreeRecipeAllowance(deleted, deleted.withPersonalRecipe(recipe("personal_c"), null)))
    }

    @Test fun newRecipesInOneWriteCountInOrder() {
        val empty = AppState()
        val next = empty.withPersonalRecipe(recipe("personal_a"), null).withPersonalRecipe(recipe("personal_b"), null)
        assertFalse(exceedsFreeRecipeAllowance(empty, next))
        assertTrue(exceedsFreeRecipeAllowance(empty, next.withPersonalRecipe(recipe("personal_c"), null)))
    }

    @Test fun savedVersionBecomesPreferred() {
        val next = two.withPersonalRecipe(recipe("personal_b", cocktail = "mojito"), preferredFor = "mojito")
        assertEquals(listOf(RecipePreferenceRecord("mojito", "personal_b", "2026-11-05T00:00:00Z")), next.preferredVersions)
        assertEquals(listOf("personal_a", "personal_b"), next.personalRecipes.map { it.id })
    }

    @Test fun keptTweaksAndTheirEntryAreOneWrite() {
        val entry = JournalEntry(title = "Daiquiri")
        val kept = LocalRepository.journalWrite(two, entry, recipe("personal_c"))
        // The repository refuses this whole state, so the entry is not saved without its version.
        assertTrue(exceedsFreeRecipeAllowance(two, kept))
        assertEquals(listOf(entry), kept.journal)
        assertEquals("personal_c", kept.preferredVersions.single { it.cocktail == "daiquiri" }.recipe)
        val plain = LocalRepository.journalWrite(two, entry, keeping = null)
        assertFalse(exceedsFreeRecipeAllowance(two, plain))
    }
}
