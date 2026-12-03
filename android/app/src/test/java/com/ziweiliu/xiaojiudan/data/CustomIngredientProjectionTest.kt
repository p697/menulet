package com.ziweiliu.xiaojiudan.data

import com.ziweiliu.xiaojiudan.core.*
import org.junit.Assert.*
import org.junit.Test

class CustomIngredientProjectionTest {
    @Test fun importedChildInheritsParentKindDrawingAndAlcoholWithoutChangingSavedData() {
        val parent = Ingredient("bourbon", "Bourbon", kind = IngredientKind.spirit, abv = .45, vessel = VesselShape.squareBottle, color = "#B8661E")
        val catalog = Catalog(listOf(parent), emptyList(), emptyList())
        val records = listOf(CustomIngredientRecord("custom_child", "My bottle", "juice", parent = "custom_parent"),
            CustomIngredientRecord("custom_parent", "House blend", "wine", parent = "bourbon", abv = .4))
        val projected = projectCustomIngredients(records, catalog)
        assertEquals(IngredientKind.spirit, projected.first().kind)
        assertEquals(.4, projected.first().abv!!, 0.0)
        assertEquals(VesselShape.squareBottle, projected.first().vessel)
        assertEquals("#B8661E", projected.first().color)
        assertEquals("juice", records.first().kind)
        assertNull(records.first().abv)
    }
    @Test fun explicitZeroAlcoholIsNotOverwrittenByTheParent() {
        val catalog = Catalog(listOf(Ingredient("gin", "Gin", kind = IngredientKind.spirit, abv = .4)), emptyList(), emptyList())
        val value = projectCustomIngredients(listOf(CustomIngredientRecord("custom_zero", "Zero", "spirit", parent = "gin", abv = 0.0)), catalog).single()
        assertEquals(0.0, value.abv!!, 0.0)
        assertEquals("gin", value.parent)
    }
}
