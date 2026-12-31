package com.ziweiliu.xiaojiudan.data

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assert.*
import org.junit.Test

class PersonalRecipesTest {
    private fun recipe(id: String, cocktail: String = "daiquiri") =
        PersonalRecipeRecord(id, "2026-11-05T00:00:00Z", JsonObject(mapOf("id" to JsonPrimitive(id), "cocktailID" to JsonPrimitive(cocktail))))
    private val two = AppState(personalRecipes = listOf(recipe("personal_a"), recipe("personal_b")))

    @Test fun anyNumberOfRecipesFits() {
        val many = (1..50).fold(two) { state, i -> state.withPersonalRecipe(recipe("personal_$i"), preferredFor = null) }
        assertEquals(52, many.personalRecipes.size)
        val edited = many.withPersonalRecipe(recipe("personal_3").copy(modifiedAt = "2026-11-06T00:00:00Z"), null)
        assertEquals(52, edited.personalRecipes.size)
        assertEquals("2026-11-06T00:00:00Z", edited.personalRecipes.single { it.id == "personal_3" }.modifiedAt)
    }

    @Test fun savedVersionBecomesPreferred() {
        val next = two.withPersonalRecipe(recipe("personal_b", cocktail = "mojito"), preferredFor = "mojito")
        assertEquals(listOf(RecipePreferenceRecord("mojito", "personal_b", "2026-11-05T00:00:00Z")), next.preferredVersions)
        assertEquals(listOf("personal_a", "personal_b"), next.personalRecipes.map { it.id })
    }

    @Test fun keptTweaksAndTheirEntryAreOneWrite() {
        val entry = JournalEntry(title = "Daiquiri")
        val kept = LocalRepository.journalWrite(two, entry, recipe("personal_c"))
        assertEquals(listOf(entry), kept.journal)
        assertEquals(listOf("personal_a", "personal_b", "personal_c"), kept.personalRecipes.map { it.id })
        assertEquals("personal_c", kept.preferredVersions.single { it.cocktail == "daiquiri" }.recipe)
        assertEquals(two.copy(journal = listOf(entry)), LocalRepository.journalWrite(two, entry, keeping = null))
    }
}
