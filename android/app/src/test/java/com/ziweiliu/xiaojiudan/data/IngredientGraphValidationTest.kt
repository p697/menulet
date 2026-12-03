package com.ziweiliu.xiaojiudan.data

import kotlinx.serialization.json.*
import org.junit.Assert.fail
import org.junit.Test

class IngredientGraphValidationTest {
    private val bundled = mapOf("london_dry_gin" to "gin")
    private fun chain(count: Int) = List(count) { index ->
        CustomIngredientRecord("custom_$index", "材料 $index", "spirit",
            parent = if (index == count - 1) "london_dry_gin" else "custom_${index + 1}")
    }
    private fun ingredient(id: String, parent: String?) = buildJsonObject {
        put("id", id); parent?.let { put("parent", it) }
    }
    private fun rejects(block: () -> Unit) {
        try { block(); fail("Invalid combined graph must be rejected") } catch (_: BackupException) { }
    }

    @Test fun bundledAncestorsCountTowardDepthLimit() {
        val invalid = AppState(customIngredients = chain(31))
        BackupValidation.validate(BackupArchive.from(invalid)) // Previously passed this check alone.
        rejects { BackupValidation.validateIngredientGraphs(invalid, bundled) }
        BackupValidation.validateIngredientGraphs(AppState(customIngredients = chain(30)), bundled)
    }

    @Test fun snapshotOverlayCannotCreateCycleThroughBundledOrCustomIngredient() {
        val snapshot = buildJsonObject { put("ingredients", JsonArray(listOf(ingredient("gin", "custom_0")))) }
        val state = AppState(customIngredients = chain(1), journal = listOf(JournalEntry(title = "Drink", recipeSnapshot = snapshot)))
        rejects { BackupValidation.validateIngredientGraphs(state, bundled) }
    }

    @Test fun menuAndBaselineOverlaysAreAlsoChecked() {
        val cyclic = JsonArray(listOf(ingredient("gin", "london_dry_gin")))
        rejects { BackupValidation.validateIngredientGraphs(AppState(drinkMenus = listOf(buildJsonObject { put("ingredients", cyclic) })), bundled) }
        val snapshot = buildJsonObject { put("baseline", buildJsonObject { put("ingredients", cyclic) }) }
        rejects { BackupValidation.validateIngredientGraphs(AppState(journal = listOf(JournalEntry(title = "Drink", recipeSnapshot = snapshot))), bundled) }
        val menu = buildJsonObject { put("drinks", JsonArray(listOf(buildJsonObject { put("snapshot", snapshot) }))) }
        rejects { BackupValidation.validateIngredientGraphs(AppState(drinkMenus = listOf(menu)), bundled) }
    }

    @Test fun snapshotWithNoParentReplacesBundledParentRatherThanKeepingOldEdge() {
        val snapshot = buildJsonObject { put("ingredients", JsonArray(listOf(ingredient("london_dry_gin", null), ingredient("gin", "london_dry_gin")))) }
        BackupValidation.validateIngredientGraphs(AppState(journal = listOf(JournalEntry(title = "Drink", recipeSnapshot = snapshot))), bundled)
    }
}
