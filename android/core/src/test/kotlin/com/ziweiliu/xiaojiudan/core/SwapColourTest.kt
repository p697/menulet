package com.ziweiliu.xiaojiudan.core

import kotlin.math.abs
import kotlin.test.*

/** A swap that takes the colour away is told from one that only changes the taste, as iOS `SwapColourTests`. */
class SwapColourTest {
    private val catalog = Fixture.catalog
    private val builder = MenuBuilder(catalog)

    /** Everything the recipe asks for, but with `swap` where `missing` belongs. */
    private fun summary(id: String, missing: String, swap: String): DrinkSummary {
        val recipe = assertNotNull(catalog.recipe(id)); val asked = recipe.items.map { it.ingredient }.toSet()
        assertTrue(missing in asked)
        return builder.summary(recipe, Pantry(asked - missing + swap))
    }

    @Test fun blueDrinksAreNotBlueWithoutTheirBlue() {
        for (id in listOf("angelo_azzurro", "blue_lagoon", "blue_hawaii", "china_blue")) {
            val drink = summary(id, "blue_curacao", "triple_sec")
            assertTrue(drink.canMake && drink.losesColour, id)
        }
    }

    @Test fun aSwapOfTheSameColourKeepsIt() {
        assertFalse(summary("negroni", "campari", "aperol").losesColour)
        assertFalse(summary("mojito", "lime_juice", "lemon_juice").losesColour)
        // A few drops tint nothing, and a passion fruit's skin is not its juice.
        assertFalse(summary("sazerac", "peychauds_bitters", "angostura_bitters").losesColour)
        assertFalse(summary("hurricane", "passion_fruit_syrup", "passion_fruit").losesColour)
    }

    @Test fun nothingSwappedLosesNothing() {
        val recipe = assertNotNull(catalog.recipe("angelo_azzurro"))
        assertFalse(builder.summary(recipe, Pantry(recipe.items.map { it.ingredient }.toSet())).losesColour)
    }

    /** Whatever stands under the card, its drops keep their row and their column, and the sheet stays inside what is left. */
    @Test fun theSheetStepsBackAsOne() {
        for ((width, height) in listOf(350f to 670f, 291f to 590f, 700f to 900f)) {
            val full = ColourGrid.fit(393, 14f, 64f, width, height)
            assertEquals(full, ColourGrid.fit(393, full.columns, 14f, 64f, width, height))
            for (share in listOf(.85f, .5f, .35f)) {
                val less = ColourGrid.fit(393, full.columns, 14f, 64f, width, height * share)
                assertTrue(less.columns == full.columns && less.rows == full.rows && less.cell <= full.cell)
                assertTrue(less.x >= 13.99f && less.y >= 63.99f && less.y + less.rows * less.cell <= 64.01f + height * share)
                assertTrue(abs(less.x + less.columns * less.cell / 2 - full.x - full.columns * full.cell / 2) < .01f)
            }
        }
    }
}
