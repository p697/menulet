package com.ziweiliu.xiaojiudan.core

/** Editorial membership follows the same facts as MenuCollections.swift, without a second curated catalog. */
enum class MenuCollection(val sourceTitle: String, val sourceNote: String) {
    starter("新手入门", "三样材料以内，倒进杯里就成。"),
    cornerStore("便利店调酒", "除了基酒，别的楼下便利店都买得到。"),
    party("朋友来了", "好做也好分，一次多调几杯也不慌。"),
    house("小酒单特调", "小酒单自己写的配方，别处喝不到。"),
    classics("经典必会", "国际调酒师协会认定的经典，先从这几杯练起。"),
    gentle("低度微醺", "酒精度不到 10%，适合慢慢喝。"),
    afterDinner("餐后一杯", "吃饱了，来一杯甜一点或浓一点的。"),
    winter("冬夜小酌", "天冷了，来一杯厚一点、暖一点的。"),
    alcoholFree("无酒精也好喝", "一滴酒都不放，味道一点不少。");

    fun contains(drink: DrinkSummary, catalog: Catalog): Boolean {
        val recipe = drink.recipe
        if (this in setOf(starter, cornerStore, party, gentle) && recipe.isNonAlcoholic) return false
        return when (this) {
            starter -> recipe.difficulty == 1 && recipe.method == Method.build && recipe.essentials.size <= 3
            cornerStore -> recipe.essentials.all { item -> catalog[item.ingredient]?.let { it.convenienceStore || it.kind == IngredientKind.spirit || item.ingredient == recipe.base } == true }
            party -> Occasion.party in recipe.occasions && recipe.difficulty == 1 && recipe.method in setOf(Method.build, Method.blend)
            house -> recipe.source == RecipeSource.original
            classics -> recipe.source == RecipeSource.iba && recipe.difficulty <= 2
            gentle -> drink.strength.isKnown && drink.strength.percent < 10
            afterDinner -> Flavor.coffee in recipe.flavors || Occasion.afterDinner in recipe.occasions
            winter -> Occasion.winter in recipe.occasions
            alcoholFree -> recipe.isNonAlcoholic
        }
    }
}

enum class DrinkFamily(val sourceName: String, private val lineages: Set<String>) {
    gin("金酒", setOf("gin")), vodka("伏特加", setOf("vodka", "citrus_vodka", "vanilla_vodka")),
    rum("朗姆", setOf("rum", "overproof_rum", "spiced_rum")), whiskey("威士忌", setOf("whiskey")),
    agave("龙舌兰", setOf("tequila", "mezcal")), brandy("白兰地", setOf("brandy", "cognac", "pisco")),
    aperitif("起泡与开胃", setOf("sparkling_wine", "vermouth", "sweet_vermouth", "dry_vermouth", "blanc_vermouth", "campari", "aperol", "lillet_blanc", "dry_sherry", "white_port")),
    liqueur("利口酒", emptySet()), other("其他", emptySet());
    companion object {
        fun of(recipe: Recipe, catalog: Catalog): DrinkFamily {
            val base = recipe.base ?: return other
            val lineage = catalog.lineage(base).toSet()
            return entries.firstOrNull { it.lineages.any(lineage::contains) } ?: if (catalog[base]?.kind == IngredientKind.liqueur) liqueur else other
        }
    }
}

enum class SearchColor(val sourceName: String, val paint: String) {
    pale("浅色", "#EEE9D7"), golden("金黄", "#E8D069"), orange("橙", "#E69A46"), red("红", "#BB3841"),
    pink("粉", "#D98DAB"), green("绿", "#90B887"), blue("蓝紫", "#658EBB"), amber("琥珀与棕", "#B48048");
    companion object {
        fun of(hex: String): SearchColor {
            val value = hex.removePrefix("#").toLongOrNull(16) ?: return pale
            val r = (value shr 16 and 255) / 255.0; val g = (value shr 8 and 255) / 255.0; val b = (value and 255) / 255.0
            val high = maxOf(r, g, b); val low = minOf(r, g, b); val delta = high - low
            if (high < .3) return amber
            val saturation = if (high == 0.0) 0.0 else delta / high
            if (saturation < .14 || high > .88 && saturation < .24) return pale
            val raw = when (high) { r -> (g - b) / delta; g -> 2 + (b - r) / delta; else -> 4 + (r - g) / delta }
            val hue = (raw * 60 + 360) % 360
            return when {
                hue >= 70 && hue < 180 -> green
                hue >= 180 && hue < 320 -> blue
                hue >= 320 || hue < 12 -> if (low > .35 && high > .7) pink else red
                high < .78 -> amber
                hue < 43 -> orange
                else -> golden
            }
        }
    }
}

enum class SearchAvailability(val sourceName: String) {
    all("不限材料"), ready("今晚能调"), substitute("用替代材料"), oneAway("只差一样");
    fun contains(drink: DrinkSummary): Boolean = when (this) {
        all -> true
        ready -> drink.canMake && !drink.usesSubstitute
        substitute -> drink.canMake && drink.usesSubstitute
        oneAway -> drink.missing.size == 1 && drink.needsConfirmation.isEmpty()
    }
}

val Mood.sourceName: String get() = when (this) {
    Mood.refreshing -> "清爽"; Mood.sweetSour -> "酸甜"; Mood.bitter -> "微苦"; Mood.fruity -> "果香";
    Mood.creamy -> "奶香"; Mood.fizzy -> "有气泡"; Mood.tea -> "茶感"; Mood.gentle -> "低度"; Mood.strong -> "烈一点"
}

/** A screen searches the same localized labels on every keystroke and when counting choices. */
internal class BrowseTerm(val pattern: Regex, val written: Boolean, val predicate: (DrinkSummary) -> Boolean)

internal fun localizedBrowseTerms(l10n: L10n): List<BrowseTerm> {
    val meanings = Mood.entries.map { mood -> l10n.tr(mood.sourceName) to { d: DrinkSummary -> mood.matches(d.recipe, d.strength) } } +
        Occasion.entries.map { occasion -> l10n.label(occasion) to { d: DrinkSummary -> occasion in d.recipe.occasions } }
    return meanings.sortedByDescending { it.first.length }.mapNotNull { (label, predicate) ->
        val word = L10n.searchKey(label)
        if (word.isEmpty()) null else BrowseTerm(Regex(Regex.escape(word)), word.length > 1 && word.none { it in 'a'..'z' }, predicate)
    }
}

/** Treat localized mood/occasion words as facts unless the whole phrase names a drink or ingredient. */
fun RecipeSearch.browse(query: String, candidates: List<DrinkSummary>): List<DrinkSummary> {
    val whole = L10n.searchKey(query)
    if (whole.isEmpty()) return candidates
    var rest = whole
    val predicates = mutableListOf<(DrinkSummary) -> Boolean>()
    for (term in browseTerms) {
        val hit = term.pattern.findAll(rest).firstOrNull { result ->
            val start = result.range.first; val end = result.range.last + 1
            fun separator(c: Char) = c.isWhitespace() || c in ",、+/&"
            ((start == 0 || separator(rest[start - 1])) && (end == rest.length || separator(rest[end]))) || term.written && (start == 0 || end == rest.length)
        } ?: continue
        rest = rest.replaceRange(hit.range, " "); predicates += term.predicate
    }
    rest = rest.trim { it.isWhitespace() || it in ",、+/&" }
    if (predicates.isNotEmpty() && rest.isNotEmpty() && names(whole, candidates.map { it.recipe })) { predicates.clear(); rest = whole }
    val pool = candidates.filter { drink -> predicates.all { it(drink) } }
    if (rest.isEmpty()) return pool
    val byID = pool.associateBy { it.id }
    return search(rest, pool.map { it.recipe }).recipes.mapNotNull { byID[it.id] }
}
