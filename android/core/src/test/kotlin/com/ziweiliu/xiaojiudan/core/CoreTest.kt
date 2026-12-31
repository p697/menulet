package com.ziweiliu.xiaojiudan.core

import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

internal object Fixture {
    private val resources: File by lazy {
        generateSequence(File(System.getProperty("user.dir"))) { it.parentFile }
            .map { File(it, "Kit/Sources/Catalog/Resources") }.firstOrNull { it.isDirectory }
            ?: error("Tests require the repository's shared iOS catalog; do not substitute a reduced fixture.")
    }
    val catalog: Catalog by lazy { Catalog.load(
        File(resources, "ingredients.json").readText(), File(resources, "products.json").readText(),
        resources.listFiles()!!.filter { it.name.startsWith("recipes") && it.extension == "json" }.sortedBy { it.name }.map { it.readText() },
        File(resources, "famous.json").readText(),
    ) }
    fun resource(name: String): String = File(resources, name).readText()
    /** What was measured on the original prints. */
    val cuts: Map<String, PaintCut> by lazy { PaintCut.load(File(resources, "../../Ink/Resources/Coast/pour.json").readText(), File(resources, "../../../../android/app/src/main/assets/cups.json").readText()) }
    fun l10n(language: String): L10n = L10n(language, resources.listFiles()!!.filter { it.name.startsWith("locale-") }.associate {
        it.name.removePrefix("locale-").removeSuffix(".json") to Catalog.json.decodeFromString<Map<String, String>>(it.readText())
    })
}

class CoreTest {
    private val catalog get() = Fixture.catalog

    @Test fun fullSharedCatalogLoadsWithoutDroppingFields() {
        assertEquals(442, catalog.recipes.size)
        assertEquals(416, catalog.drinks.size)
        assertEquals(293, catalog.ingredients.size)
        assertEquals(444, catalog.products.size)
        assertEquals(40, catalog.famous.size)
        catalog.recipes.forEach { recipe ->
            assertTrue(recipe.items.all { catalog[it.ingredient] != null }, recipe.id)
            assertEquals(recipe, Catalog.json.decodeFromString<Recipe>(Catalog.json.encodeToString(Recipe.serializer(), recipe)))
        }
    }

    @Test fun genericBottleRequiresConfirmationButSpecificBottleCoversGeneric() {
        val matcher = Matcher(catalog)
        val generic = matcher.index(Pantry(setOf("gin")))
        val specific = matcher.index(Pantry(setOf("london_dry_gin")))
        assertIs<LineStatus.Uncertain>(matcher.status(RecipeItem("london_dry_gin", Amount(30.0, AmountUnit.ml)), generic))
        assertIs<LineStatus.Have>(matcher.status(RecipeItem("gin", Amount(30.0, AmountUnit.ml)), specific))
    }

    @Test fun fruitProvidesJuiceOnlyInTheCorrectDirection() {
        val matcher = Matcher(catalog)
        assertIs<LineStatus.Have>(matcher.status(RecipeItem("lime_juice", Amount(20.0, AmountUnit.ml)), matcher.index(Pantry(setOf("lime")))))
        assertIs<LineStatus.Missing>(matcher.status(RecipeItem("lime", Amount(1.0, AmountUnit.piece)), matcher.index(Pantry(setOf("lime_juice")))))
        assertIs<LineStatus.OptionalMissing>(matcher.status(RecipeItem("lime", Amount(1.0, AmountUnit.piece), optional = true), matcher.index(Pantry())))
    }

    @Test fun zeroProofNeverUsesAnAlcoholicSubstitute() {
        val target = Ingredient("zero", "零度", kind = IngredientKind.soda, substitutes = listOf(Substitute("spirit")))
        val alcohol = Ingredient("spirit", "酒", kind = IngredientKind.spirit, abv = 0.4)
        val matcher = Matcher(Catalog(listOf(target, alcohol), emptyList(), emptyList()))
        val item = RecipeItem("zero", Amount(30.0, AmountUnit.ml)); val index = matcher.index(Pantry(setOf("spirit")))
        assertIs<LineStatus.Substitute>(matcher.status(item, index))
        assertIs<LineStatus.Missing>(matcher.status(item, index, alcoholFree = true))
    }

    @Test fun searchPreservesWholeNamesAndSegmentsChineseIngredientLists() {
        val search = RecipeSearch(catalog, Fixture.l10n("en"))
        assertEquals("gin_tonic", search.search("Gin & Tonic").recipes.first().id)
        assertEquals(listOf("金酒", "青柠"), search.search("金酒加青柠").terms)
        val results = search.search("gin and lime").recipes
        assertTrue(results.any { it.cocktailID == "gimlet" })
        assertTrue(search.search("+++ ").recipes.isEmpty())
        assertEquals(catalog.drinks, search.search("").recipes)
    }

    @Test fun translationsRespectUserContentAndSinglePassPlaceholders() {
        val english = Fixture.l10n("en")
        assertEquals("Gin", english.ingredientName(assertNotNull(catalog["gin"])))
        assertEquals("{1} / B", L10n().tr("{0} / {1}", "{1}", "B"))
        val personal = assertNotNull(catalog.recipe("gin_tonic")).copy(id = "personal_test", name = "金酒")
        assertEquals("金酒", english.recipeName(personal))
        assertEquals("zh-Hant", L10n.resolve(listOf("zh-HK")))
        assertEquals("es-419", L10n.resolve(listOf("es-MX")))
        assertEquals("few", L10n.pluralCategory(23.0, "ru-RU"))
        assertEquals(12.5, L10n.decimal("١٢٫٥"))
    }

    @Test fun amountFormattingScalesBeforeRoundingAndShowsSmallChanges() {
        assertEquals("1½ oz", Serving.text(Amount(45.0, AmountUnit.ml), ounces = true))
        assertEquals("3 oz", Serving.text(Amount(45.0, AmountUnit.ml), servings = 2, ounces = true))
        assertEquals("½ 个", Serving.text(Amount(0.5, AmountUnit.piece)))
        assertTrue(Serving.comparison(Amount(16.0, AmountUnit.ml), Amount(15.0, AmountUnit.ml), ounces = true).contains("16 ml"))
        assertEquals("500 ml，½ oz", Serving.inline("500 ml，15 ml", ounces = true))
    }

    @Test fun arabicKeepsLatinMeasuresTogetherAndLocalUnitsOutsideTheNumber() {
        val ar = L10n("ar", mapOf("ar" to mapOf("{0} 茶匙" to "{0} ملعقة صغيرة")))
        val ounce = "\u20661½ oz\u2069"
        assertEquals(ounce, Serving.text(Amount(45.0, AmountUnit.ml), ounces = true, l10n = ar))
        assertEquals("\u2066100 ml\u2069", Serving.volume(100.0, l10n = ar))
        assertEquals("\u20661½\u2069 ملعقة صغيرة", Serving.text(Amount(1.5, AmountUnit.tsp), l10n = ar))
        assertEquals("2 ملعقة صغيرة", Serving.text(Amount(2.0, AmountUnit.tsp), l10n = ar))
        assertEquals("صبّ $ounce", Serving.inline("صبّ 45 مل", true, ar))
        val mixed = "صبّ \u206645 ml\u2069 أو \u20662 oz\u2069"
        assertEquals(mixed, Serving.inline("صبّ 45 ml أو 2 oz", l10n = ar))
        assertEquals(mixed, Serving.inline(mixed, l10n = ar))
        assertEquals("1½ oz", BarMeasure.text(45.0, L10n("ar", ounces = true)))
    }

    @Test fun strengthUsesDilutionAndIgnoresSpoonsOfSugarAsLiquid() {
        val recipe = assertNotNull(catalog.recipe("gin_tonic"))
        val estimator = StrengthEstimator(catalog)
        val result = estimator.estimate(recipe)
        assertTrue(result.abv > 0 && result.abv < 0.4)
        assertEquals(result, estimator.estimate(recipe.copy(items = recipe.items + RecipeItem("sugar", Amount(3.0, AmountUnit.tsp)))))
        assertEquals(0.0, StrengthEstimator.dilution(Method.build, Ice.hot, 0.1))
        catalog.recipes.filter { it.isNonAlcoholic }.forEach { assertEquals(0.0, estimator.estimate(it).alcoholGrams, it.id) }
    }
}
