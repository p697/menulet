package com.ziweiliu.xiaojiudan.core

class IngredientTerm(val item: Ingredient, words: L10n) {
    val name = words.ingredientName(item)
    private val terms = (listOf(name, item.nameEn, item.name, item.id) + item.aliases)
        .filter(String::isNotBlank).distinct().map(L10n::searchKey)

    /** Expects a normalized query. Keep a stable catalog order within each group. */
    fun rank(query: String): Int {
        if (query.isBlank()) return 0
        var rank = Int.MAX_VALUE
        for (term in terms) {
            if (term == query) return 0
            if (term.startsWith(query)) rank = 1
            else if (rank > 2 && query in term) rank = 2
        }
        return rank
    }
}

/** Search each version independently: two terms cannot be satisfied by two incompatible recipes. */
class RecipeSearch(val catalog: Catalog, val l10n: L10n = L10n()) {
    class Found internal constructor(
        val recipes: List<Recipe>, val terms: List<String>, private val catalog: Catalog,
        private val ingredients: Map<String, List<String>>,
    ) {
        fun mentions(ingredient: String, term: String): Boolean = catalog.lineage(ingredient).any { level -> ingredients[level].orEmpty().any { term in it } }
    }
    private data class Fields(val names: List<String>, val ingredients: List<String>, val tagline: String, val flavors: List<String>)
    internal val browseTerms by lazy { localizedBrowseTerms(l10n) }
    private val flavorNames = Flavor.entries.associateWith { L10n.searchKey(l10n.label(it)) }
    private val ingredientNames = catalog.ingredients.mapValues { (_, item) ->
        (listOf(l10n.ingredientName(item), item.name, item.nameEn) + item.aliases).distinct().map(L10n::searchKey)
    }
    private val words: Set<String> = buildSet {
        ingredientNames.values.flatten().filter { it.isNotEmpty() }.forEach { name ->
            add(name)
            if (name.length > 2 && name.none { it in 'a'..'z' || it in 'A'..'Z' }) (2 until name.length).forEach { add(name.take(it)) }
        }
    }
    private fun fields(recipe: Recipe): Fields = Fields(
        (listOf(l10n.recipeName(recipe), recipe.name, recipe.nameEn) + recipe.aliases).distinct().map(L10n::searchKey),
        recipe.items.flatMap { catalog.lineage(it.ingredient) }.flatMap { ingredientNames[it].orEmpty() },
        L10n.searchKey(l10n.recipeContent(recipe, recipe.tagline)),
        recipe.flavors.map(flavorNames::getValue),
    )
    private val groups = catalog.recipes.groupBy { it.cocktailID }.mapValues { (_, recipes) -> recipes.map(::fields) }
    private fun versions(recipe: Recipe): List<Fields> = groups[recipe.cocktailID] ?: listOf(fields(recipe))
    fun search(query: String, recipes: List<Recipe> = catalog.drinks): Found {
        val phrase = L10n.searchKey(query)
        if (phrase.isEmpty()) return Found(recipes, emptyList(), catalog, ingredientNames)
        val drinks = recipes.map { it to versions(it) }
        fun matches(term: String, minimum: Int = 1): Boolean = drinks.any { (_, fields) -> fields.any { score(term, it) >= minimum } }
        val terms = if (matches(phrase, 20)) listOf(phrase) else {
            val listed = phrase.split(Regex("[\\s,、+/&]+" )).filter { it.isNotEmpty() }
            val useful = listed.filterNot { it in joiners }.ifEmpty { listed }
            useful.flatMap { word -> if (!matches(word)) segment(word, words)?.takeIf { it.size > 1 } ?: listOf(word) else listOf(word) }.distinct()
        }
        if (terms.isEmpty()) return Found(emptyList(), terms, catalog, ingredientNames)
        val ranked = drinks.mapNotNull { (recipe, versions) ->
            versions.mapNotNull { fields ->
                val scores = terms.map { score(it, fields) }
                scores.sum().takeIf { scores.all { it > 0 } }
            }.maxOrNull()?.let { recipe to it }
        }.sortedByDescending { it.second }.map { it.first }
        return Found(ranked, terms, catalog, ingredientNames)
    }
    fun names(query: String, recipes: List<Recipe> = catalog.drinks): Boolean {
        val phrase = L10n.searchKey(query)
        return phrase.isNotEmpty() && recipes.any { versions(it).any { fields -> score(phrase, fields) >= 20 } }
    }
    companion object {
        private val joiners = setOf("and", "with", "plus", "n", "和", "加", "配", "跟", "与", "與", "及")
        private val joiningCharacters = setOf('和', '加', '配', '跟', '与', '與', '及')
        private fun score(term: String, fields: Fields): Int = when {
            term in fields.names -> 100
            fields.names.any { term in it } -> 50
            fields.ingredients.any { term in it } -> 20
            term in fields.tagline -> 10
            term in fields.flavors -> 10
            else -> 0
        }
        internal fun segment(text: String, words: Set<String>): List<String>? {
            val longest = words.maxOfOrNull { it.length } ?: 0
            val dead = mutableSetOf<Int>()
            fun cut(start: Int): List<String>? {
                if (start == text.length) return emptyList()
                if (start in dead) return null
                for (length in minOf(longest, text.length - start) downTo 1) {
                    val word = text.substring(start, start + length)
                    if (word in words) cut(start + length)?.let { return listOf(word) + it }
                }
                if (start > 0 && text[start] in joiningCharacters) cut(start + 1)?.takeIf { it.isNotEmpty() }?.let { return it }
                dead += start
                return null
            }
            return cut(0)?.takeIf { result -> result.any { it.length > 1 } }
        }
    }
}
