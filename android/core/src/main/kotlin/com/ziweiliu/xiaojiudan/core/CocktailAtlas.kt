package com.ziweiliu.xiaojiudan.core

/** An entry is one illustrated recipe. A trial stamp belongs to the family, like the trial album. */
enum class AtlasTopic(val label: String) {
    all("全部"), variants("一酒多调"), bubbles("气泡"), citrus("柑橘"), herbal("草本"), tropical("热带"),
    cream("奶香"), coffee("咖啡"), zero("无酒精"), tried("已试调"), favorites("我的收藏"),
}

class CocktailAtlas(
    catalog: Catalog, showNonAlcoholic: Boolean, hasPlus: Boolean, tried: Set<String>, favorites: Set<String>,
) {
    data class Plate(val recipe: Recipe, val figure: Int, val versioned: Boolean, val stamped: Boolean)
    private val chapters: Map<AtlasTopic, List<Plate>>
    val topics: List<AtlasTopic> get() = chapters.keys.toList()
    fun plates(topic: AtlasTopic): List<Plate> = chapters[topic].orEmpty()

    init {
        // Run only on opening the atlas. The source is the bundled catalog, never the journal or user recipes.
        val sources = catalog.recipes.filter { recipe ->
            !recipe.isPersonal && recipe.versionWasAdjusted != true &&
                (showNonAlcoholic || !recipe.isNonAlcoholic && catalog.recipe(recipe.cocktailID)?.isNonAlcoholic != true)
        }
        val counts = sources.groupingBy { it.cocktailID }.eachCount()
        val famous = catalog.famous.withIndex().associate { it.value to it.index }
        val ordered = sources.sortedWith(compareBy<Recipe> { first[it.id] ?: Int.MAX_VALUE }
            .thenBy { it.id != it.cocktailID }.thenBy { famous[it.cocktailID] ?: Int.MAX_VALUE }.thenBy { it.id })
        val plates = ordered.mapIndexed { i, r -> Plate(r, i + 1, counts.getValue(r.cocktailID) > 1, r.cocktailID in tried) }
        val variants = plates.filter { it.versioned }.groupBy { it.recipe.cocktailID }.values.sortedBy { it.size }.flatten()
        chapters = buildMap {
            for (topic in AtlasTopic.entries) {
                val entries = when (topic) {
                    AtlasTopic.all -> plates
                    AtlasTopic.variants -> variants
                    AtlasTopic.zero -> if (hasPlus) plates.filter { it.recipe.isNonAlcoholic } else emptyList()
                    AtlasTopic.tried -> plates.filter { it.stamped }
                    AtlasTopic.favorites -> plates.filter { it.recipe.id in favorites }
                    else -> plates.filter {
                        val r = it.recipe
                        when (topic) {
                            AtlasTopic.bubbles -> Flavor.fizzy in r.flavors || r.look.bubbles
                            AtlasTopic.citrus -> Flavor.citrus in r.flavors
                            AtlasTopic.herbal -> Flavor.herbal in r.flavors || Flavor.floral in r.flavors
                            AtlasTopic.tropical -> Flavor.tropical in r.flavors
                            AtlasTopic.cream -> Flavor.creamy in r.flavors
                            AtlasTopic.coffee -> Flavor.coffee in r.flavors
                            else -> false
                        }
                    }
                }
                if (entries.isNotEmpty()) put(topic, entries)
            }
        }
    }

    /** Keep versions together, including the one three-way comparison at the end. */
    fun pages(topic: AtlasTopic, capacity: Int): List<List<Plate>> {
        val entries = plates(topic)
        if (topic != AtlasTopic.variants) return entries.chunked(capacity)
        val groups = entries.groupBy { it.recipe.cocktailID }.values
        return buildList {
            val pending = mutableListOf<Plate>()
            for (group in groups) {
                if (pending.isNotEmpty() && pending.size + group.size > capacity) {
                    add(pending.toList())
                    pending.clear()
                }
                pending.addAll(group)
            }
            if (pending.isNotEmpty()) add(pending)
        }
    }

    companion object {
        private val first = listOf("tequila_sunrise", "mojito", "espresso_martini", "blue_hawaiian", "negroni",
            "moscow_mule", "gin_tonic", "lava_flow", "margarita", "ramos_gin_fizz", "pina_colada", "old_fashioned",
            "daiquiri", "bloody_mary", "b52").withIndex().associate { it.value to it.index }

        /** Prefer a technique change. Otherwise compare actual ingredients, then amounts in the chosen unit. */
        fun difference(recipe: Recipe, family: List<Recipe>, catalog: Catalog, words: L10n): String {
            if (family.any { it.method != recipe.method }) return words.label(recipe.method)
            if (family.any { it.glass != recipe.glass }) return words.label(recipe.glass)
            if (family.any { it.ice != recipe.ice }) return words.label(recipe.ice)
            val rest = family.filter { it.id != recipe.id }
            val lines = recipe.items.filterNot(RecipeItem::optional)
            val item = lines.firstOrNull { candidate -> rest.all { other -> other.items.none { it.ingredient == candidate.ingredient } } }
                ?: lines.firstOrNull { candidate -> rest.any { other -> other.items.any {
                    it.ingredient == candidate.ingredient && it.amount != candidate.amount
                } } }
            val ingredient = item?.let { catalog[it.ingredient] }
            if (item != null && ingredient != null) {
                return words.ingredientName(ingredient) + " " + Serving.text(item.amount, ounces = words.ounces, l10n = words)
            }
            return recipe.garnish.firstOrNull { garnish -> rest.any { garnish !in it.garnish } }?.let(words::label)
                ?: words.recipeContent(recipe, recipe.tagline)
        }
    }
}
