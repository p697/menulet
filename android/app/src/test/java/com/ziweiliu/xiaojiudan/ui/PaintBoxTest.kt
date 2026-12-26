package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.data.*
import org.junit.Assert.*
import org.junit.Test

class PaintBoxTest {
    @Test fun wetAndDryAreReversibleAndNeverChangeOtherBottles() {
        val before = AppState(cabinet = listOf(CabinetItem("vodka", brand = "Original")),
            shoppingList = listOf(ShoppingItemRecord("gin", reason = "A birthday")))
        val wet = before.togglePaint("gin")
        assertEquals(setOf("gin", "vodka"), wet.cabinetIngredientIDs)
        assertEquals(before.shoppingList, wet.shoppingList)
        assertEquals(before, wet.togglePaint("gin"))
        assertSame(before, before.togglePaint("water"))
    }

    @Test fun aTapNeverRemovesAnAnnotatedOrMultiBottleStock() {
        for (rows in listOf(listOf(CabinetItem("gin", brand = "London")), listOf(CabinetItem("gin", name = "Gift")),
            listOf(CabinetItem("gin", isRunningLow = true)), listOf(CabinetItem("gin"), CabinetItem("gin", brand = "A")))) {
            val before = AppState(cabinet = rows)
            assertSame(before, before.togglePaint("gin"))
        }
    }
}
