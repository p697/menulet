package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** Stable source data: translating presentation never changes what is saved or exported. */
@Serializable
data class Ingredient(
    val id: String,
    val name: String,
    val nameEn: String = "",
    val kind: IngredientKind,
    val parent: String? = null,
    val abv: Double? = null,
    val substitutes: List<Substitute> = emptyList(),
    val provides: List<String> = emptyList(),
    val aliases: List<String> = emptyList(),
    val convenienceStore: Boolean = false,
    val note: String? = null,
    val vessel: VesselShape = VesselShape.tallBottle,
    val color: String = "#DCE8E4",
    val yieldML: Double? = null,
) {
    val isCustom: Boolean get() = id.startsWith("custom_")
}

@Serializable
data class Substitute(val id: String, val note: String? = null)

@Serializable
data class Product(
    val id: String,
    val ingredient: String,
    val brand: String,
    val brandEn: String = "",
    val keywords: List<String> = emptyList(),
    val abv: Double? = null,
)

@Serializable
data class Amount(val value: Double, val unit: AmountUnit) {
    val millilitres: Double? get() = when (unit) {
        AmountUnit.ml, AmountUnit.topUp -> value
        AmountUnit.drop -> value * 0.05
        AmountUnit.dash -> value * 0.8
        AmountUnit.barspoon, AmountUnit.tsp -> value * 5
        else -> null
    }
}

val AmountUnit.isMillilitres: Boolean get() = this == AmountUnit.ml || this == AmountUnit.topUp

@Serializable
data class RecipeItem(val ingredient: String, val amount: Amount, val optional: Boolean = false, val note: String? = null)

@Serializable
data class DrinkLook(
    val colors: List<String>,
    val layered: Boolean = false,
    val opacity: Double = 0.85,
    val foam: Boolean = false,
    val bubbles: Boolean = false,
    val fill: Double = 0.8,
    val foamRise: Double = 0.0,
    val straw: Boolean = false,
    /** Optional bottom-to-top proportions. Old catalog data derives proportions in the renderer. */
    val layerWeights: List<Double>? = null,
    /** Hand-positioned garnishes, keyed by raw value. -1 is screen left, +1 screen right. */
    val garnishSides: Map<String, Int>? = null,
)

/** Optional replay annotation for a personal glass. Count distinct liquid doses, excluding solids. */
@Serializable
data class CoastMix(val technique: String = "", val mixedCount: Int = 0)

@Serializable
data class Recipe(
    val id: String,
    val name: String,
    val nameEn: String = "",
    val tagline: String = "",
    val story: String? = null,
    val base: String? = null,
    val items: List<RecipeItem>,
    val method: Method,
    val glass: Glassware,
    val ice: Ice,
    val garnish: List<Garnish> = emptyList(),
    val steps: List<String>,
    val tips: List<String> = emptyList(),
    val flavors: List<Flavor> = emptyList(),
    val occasions: List<Occasion> = emptyList(),
    val difficulty: Int = 1,
    val look: DrinkLook,
    val source: RecipeSource,
    val cocktailID: String = id,
    val versionName: String = "经典版",
    val versionLabelKey: String? = null,
    val versionWasAdjusted: Boolean? = null,
    val aliases: List<String> = emptyList(),
    val nonAlcoholic: Boolean? = null,
    val sourceURL: String? = null,
    val sourceNote: String? = null,
    val sourceRecipeID: String? = null,
    val coastMix: CoastMix? = null,
) {
    /** Reordering, replacing or omitting a liquid invalidates its old mixing boundary. */
    fun retainedMix(measures: List<RecipeItem>, technique: Method = method, instructions: List<String> = steps): CoastMix? =
        coastMix?.takeIf {
            isPersonal && technique == method && steps == instructions && items.size == measures.size &&
                items.indices.all { i ->
                    val before = items[i]
                    val after = measures[i]
                    before.ingredient == after.ingredient && before.optional == after.optional &&
                        (before.amount.unit == after.amount.unit || before.amount.unit.isMillilitres && after.amount.unit.isMillilitres)
                }
        }

    val isPersonal: Boolean get() = id.startsWith("personal_")
    val isNonAlcoholic: Boolean get() = nonAlcoholic == true
    val workingIce: Ice? get() {
        val working = if (ice == Ice.none && method in setOf(Method.shake, Method.stir)) Ice.cubes else ice
        return working.takeUnless { it == Ice.none || it == Ice.hot }
    }
    val essentials: List<RecipeItem> get() = items.filter { !it.optional && it.ingredient !in Catalog.stapleIDs }
}

@Serializable
data class RecipeBaseline(val recipe: Recipe, val brands: Map<String, String> = emptyMap(), val ingredients: List<Ingredient> = emptyList())

@Serializable
data class RecipeSnapshot(
    val recipe: Recipe,
    val servings: Int = 1,
    val brands: Map<String, String> = emptyMap(),
    val ingredients: List<Ingredient> = emptyList(),
    val baseline: RecipeBaseline? = null,
    /** Only needed if a skipped optional line shifted the original ingredient indices. */
    val followSlots: List<Int>? = null,
) {
    fun catalog(merging: Catalog): Catalog = Catalog(ingredients + merging.ingredients.values, merging.products, listOf(recipe), merging.famous)
}

/** No Android dependencies: bundled JSON, imported backups and unit tests all use the same decoder. */
class Catalog(
    ingredients: Collection<Ingredient>,
    val products: List<Product>,
    val recipes: List<Recipe>,
    val famous: List<String> = emptyList(),
) {
    val ingredients: Map<String, Ingredient> = (ingredients + staples).distinctBy { it.id }.associateBy { it.id }
    private val recipeIndex = recipes.withIndex().associate { it.value.id to it.index }
    private val groups = recipes.groupBy { it.cocktailID }
    private val lineages: Map<String, List<String>> = this.ingredients.keys.associateWith { id ->
        val chain = mutableListOf(id)
        var next = this.ingredients[id]?.parent
        while (next != null && next !in chain) {
            require(chain.size < 32) { "Ingredient lineage is too deep: $id" }
            chain += next
            next = this.ingredients[next]?.parent
        }
        require(next == null) { "Ingredient parent cycle: $id" }
        chain
    }
    private val descendants: Map<String, List<String>> = buildMap<String, MutableList<String>> {
        lineages.forEach { (id, chain) -> chain.drop(1).forEach { getOrPut(it) { mutableListOf() }.add(id) } }
    }.mapValues { it.value.sorted() }
    val drinks: List<Recipe> = groups.keys.sorted().mapNotNull { id -> groups[id]?.firstOrNull { it.id == id } ?: groups[id]?.firstOrNull() }

    fun ingredient(id: String): Ingredient? = ingredients[id]
    operator fun get(id: String): Ingredient? = ingredient(id)
    fun recipe(id: String): Recipe? = recipeIndex[id]?.let(recipes::get)
    fun versions(cocktailID: String): List<Recipe> = groups[cocktailID].orEmpty().sortedWith(compareBy<Recipe> { it.id != cocktailID }.thenBy { it.id })
    fun lineage(id: String): List<String> = lineages[id] ?: listOf(id)
    fun descendants(id: String): List<String> = descendants[id].orEmpty()
    fun children(id: String): List<String> = ingredients.values.filter { it.parent == id }.map { it.id }.sorted()
    fun root(id: String): String = lineage(id).last()
    fun containsAlcohol(id: String): Boolean = lineage(id).any { level -> ingredients[level]?.let { (it.abv ?: 0.0) > 0 || it.kind == IngredientKind.bitters } == true }
    fun famousRank(id: String): Int = famous.indexOf(id).takeIf { it >= 0 } ?: Int.MAX_VALUE
    fun withUserContent(customIngredients: List<Ingredient>, personalRecipes: List<Recipe>): Catalog {
        if (customIngredients.isEmpty() && personalRecipes.isEmpty()) return this
        val personalIDs = personalRecipes.mapTo(hashSetOf()) { it.id }
        return Catalog(customIngredients + ingredients.values, products,
            personalRecipes + recipes.filterNot { it.id in personalIDs }, famous)
    }
    fun preferredRecipe(cocktailID: String, preferredVersions: Map<String, String> = emptyMap()): Recipe? =
        preferredVersions[cocktailID]?.let(::recipe)?.takeIf { it.cocktailID == cocktailID }
            ?: recipe(cocktailID) ?: versions(cocktailID).firstOrNull()

    companion object {
        val json: Json = Json { ignoreUnknownKeys = true; explicitNulls = false; encodeDefaults = true }
        val stapleIDs: Set<String> = setOf("water", "ice")
        val staples: List<Ingredient> = listOf(
            Ingredient("water", "水", "Water", IngredientKind.pantry, vessel = VesselShape.jar, color = "#DCEBF0"),
            Ingredient("ice", "冰块", "Ice", IngredientKind.pantry, vessel = VesselShape.jar, color = "#E6F2F5"),
        )
        fun load(ingredientsJson: String, productsJson: String, recipeJsons: List<String>, famousJson: String? = null): Catalog = Catalog(
            json.decodeFromString<List<Ingredient>>(ingredientsJson),
            json.decodeFromString<List<Product>>(productsJson),
            recipeJsons.flatMap { json.decodeFromString<List<Recipe>>(it) },
            famousJson?.let { json.decodeFromString<List<String>>(it) }.orEmpty(),
        )
    }
}
