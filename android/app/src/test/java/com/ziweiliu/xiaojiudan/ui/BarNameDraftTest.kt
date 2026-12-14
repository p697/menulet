package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.coast.BarDraft
import com.ziweiliu.xiaojiudan.ui.coast.BarLog
import org.junit.Assert.*
import org.junit.Test

class BarNameDraftTest {
    private val ingredient = Ingredient("soda_water", "苏打水", "Soda", IngredientKind.soda)
    private val catalog = Catalog(listOf(ingredient), emptyList(), emptyList())
    private val first = BarRound(cup = BarCup(doses = listOf(Dose("soda_water", 60.0))))
    private val name = "Violet Tide ".repeat(5)
    private val log = BarLog(BarDraft(first, name = name))
    private val adjusted = first.copy(cup = requireNotNull(first.cup.pour("soda_water", 15.0)))

    @Test fun unsavedNamesSurviveEditingAndUndoButNeverCrossTablesOrAnEmptyGlass() {
        assertEquals(60, name.length)
        val edited = log.edited(adjusted, catalog)
        assertEquals(name, edited.name)
        assertNotEquals(log.saveID, edited.saveID)
        val undone = edited.edited(edited.undo.last(), catalog, undoing = true)
        assertEquals(first, undone.round)
        assertTrue(undone.undo.isEmpty())
        assertEquals(name, undone.name)
        assertTrue(edited.edited(BarRound(), catalog).name.isEmpty())
        assertTrue(edited.edited(adjusted.copy(letterID = "indigo"), catalog).name.isEmpty())
        assertTrue(edited.current.changed(adjusted).name.isEmpty())
    }

    @Test fun previouslySavedDrinksStillGetIndependentNames() {
        val saved = requireNotNull(first.cup.recipe(log.saveID, name, catalog, L10n()))
        val published = catalog.withUserContent(emptyList(), listOf(saved))
        assertEquals("", log.edited(adjusted, published).name)
        assertEquals(1, published.recipes.size)
    }
}
