package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class CocktailAtlasTest {
    private val catalog = Fixture.catalog
    private fun atlas(includeZero: Boolean) = CocktailAtlas(catalog, includeZero,
        setOf("mojito", "personal_alias", "virgin_mojito"), setOf("mojito_sugar", "personal_alias"))

    @Test fun fullBookUsesUniqueRecipeIdsAndOnlyTheChaptersAskedFor() {
        val all = atlas(true)
        val ids = all.plates(AtlasTopic.all).map { it.recipe.id }
        assertEquals(listOf("tequila_sunrise", "mojito", "espresso_martini", "blue_hawaiian", "negroni"), ids.take(5))
        assertEquals(442, ids.size)
        assertEquals(catalog.recipes.map(Recipe::id).toSet(), ids.toSet())
        assertTrue(all.plates(AtlasTopic.zero).isNotEmpty())
        assertTrue(all.plates(AtlasTopic.zero).all { it.recipe.isNonAlcoholic })
        assertEquals(listOf("mojito_sugar"), all.plates(AtlasTopic.favorites).map { it.recipe.id })
        assertTrue(all.plates(AtlasTopic.tried).all { it.stamped })
        val visible = atlas(false)
        assertFalse(AtlasTopic.zero in visible.topics, "Left out because the reader hid it, never because it is sold")
        assertTrue(visible.topics.all { topic -> visible.plates(topic).none { it.recipe.isNonAlcoholic || it.recipe.isPersonal } })
        assertEquals(setOf("mojito", "mojito_sugar"), visible.plates(AtlasTopic.tried).map { it.recipe.id }.toSet())
    }

    @Test fun editionsStayTogetherAndCompareRealMeasuresOnSmallAndLargePages() {
        val book = atlas(true)
        for (capacity in listOf(2, 4)) {
            val pages = book.pages(AtlasTopic.variants, capacity)
            assertEquals(book.plates(AtlasTopic.variants), pages.flatten())
            assertTrue(pages.all { it.size <= maxOf(capacity, 3) })
            assertEquals(3, pages.last().size)
            val families = pages.flatMap { page -> page.map { it.recipe.cocktailID }.distinct() }
            assertEquals(families.distinct(), families)
            assertEquals(listOf("mojito", "lava_flow"), families.take(2))
        }
        val family = catalog.versions("mojito")
        val differences = family.map { CocktailAtlas.difference(it, family, catalog, L10n()) }
        assertTrue(differences.first().contains("15 ml"), differences.toString())
        assertTrue(differences.last().contains("茶匙"), differences.toString())
        assertTrue(CocktailAtlas.difference(family.first(), family, catalog, L10n(ounces = true)).contains("oz"))
        for (n in listOf(1, 3, 5)) assertEquals(book.plates(AtlasTopic.all), book.pages(AtlasTopic.all, n).flatten())
    }
}
