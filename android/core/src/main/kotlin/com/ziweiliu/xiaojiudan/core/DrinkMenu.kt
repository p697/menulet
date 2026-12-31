package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.*
import java.text.Collator
import java.time.Instant

/** Use MenuDocument for persistence: its lossless envelope retains future JSON fields. */
@Serializable
data class DrinkMenu(
    val id: String = menuUUID(), val title: String = "", val subtitle: String = "",
    val date: JsonElement? = null,
    /** Who it was poured for. Menus saved before evenings were kept have none. */
    val guests: List<String>? = null,
    val createdAt: JsonElement = JsonPrimitive(Instant.now().toString()),
    val modifiedAt: JsonElement = createdAt,
    val isPinned: Boolean = false, val isArchived: Boolean = false, val usesIngredients: Boolean = false,
    val ingredients: List<Ingredient> = emptyList(), val drinks: List<Drink> = emptyList(),
    val style: String = "paper", val posterStyle: String? = null, val paper: String? = null,
    val showsDescriptions: Boolean = true, val showsMeasures: Boolean = false, val design: MenuDesign? = null,
) {
    /** The same names, order and lists as iOS. Whether a style can be painted on this device is for `PaintedStyles` to say. */
    enum class PosterStyle(val sourceName: String, val pageCapacity: Int) {
        dusk("晚霞", 7), group("合影", 6), swatch("试色", 7), poem("诗笺", 7), cut("剪影", 6), light("长影", 6), window("彩窗", 6),
        lily("睡莲", 6), dots("点彩", 6), woodcut("木刻", 6), engraving("铜版", 9), crayon("蜡笔", 6), memphis("孟菲斯", 6),
        tower("叠罗汉", 6), mobile("悬", 6), impasto("一笔", 6), field("色域", 6), shape("几何", 6), ledger("长单", 9), night("夜场", 9), curtain("色幕", 6),
        signature("招牌", 5), signatureList("招牌·列表", 4), handwritten("手写双栏", 8),
        gilded("金框画廊", 9), cellar("酒窖手记", 6), list("列表", 8);
        /** Has a painter here, so it prints as a painted sheet. */
        val isPrint: Boolean get() = this in PaintedStyles
        val isPicture: Boolean get() = this in pictures
        val isPainting: Boolean get() = this == cut || this in paintings
        val isPaged: Boolean get() = this != list
        val defaultPaper: Paper get() = if (this == handwritten) Paper.kraft else Paper.ivory
        /** The next style in the deck. 剪影 is no longer in it and turns from where 几何 stands. */
        fun adjacentPainting(forward: Boolean): PosterStyle {
            val index = paintings.indexOf(if (this == cut) shape else this)
            return if (index < 0) { if (forward) dusk else paintings.last() } else paintings[(index + if (forward) 1 else paintings.size - 1) % paintings.size]
        }
        companion object {
            val scenes = listOf(dusk, group, swatch, light, window, lily, dots, woodcut, engraving, crayon, memphis, impasto, field)
            val plain = listOf(poem, tower, mobile, shape, ledger, night, curtain)
            /** The styles a menu can be printed in now: first the paintings, then the plain ones. */
            val paintings = scenes + plain
            /** Made from the pictures of the drinks. Each is a sheet of its own, whatever paper the menu has. */
            val pictures = listOf(window, lily, dots, woodcut, engraving, crayon, memphis, tower, mobile, impasto, field, shape, ledger, night, curtain)
            /** The four that are laid in wet paint. */
            val pigments = setOf(dusk, swatch, light, group)
            fun fromID(id: String?): PosterStyle = entries.firstOrNull { it.name == id } ?: when (id) {
                "notebook", "bistro" -> signature
                "gallery" -> gilded
                else -> list
            }
        }
    }
    enum class Paper(val sourceName: String) { ivory("米白"), kraft("牛皮纸"), chalkboard("黑板");
        companion object { fun fromID(id: String): Paper = entries.firstOrNull { it.name == id } ?: ivory }
    }
    @Serializable data class Drink(val id: String = menuUUID(), val snapshot: RecipeSnapshot) {
        fun strength(catalog: Catalog): Strength? {
            val resolved = snapshot.catalog(catalog)
            return StrengthEstimator(resolved).estimate(snapshot.recipe).takeIf { it.isKnown }
        }
        fun composition(catalog: Catalog, measures: Boolean = false, l10n: L10n = L10n(), separator: String = " · "): String {
            val resolved = snapshot.catalog(catalog)
            return snapshot.recipe.items.joinToString(separator) {
                val name = resolved[it.ingredient]?.let(l10n::ingredientName) ?: it.ingredient
                if (measures) "$name ${Serving.text(it.amount, ounces = l10n.ounces, l10n = l10n)}" else name
            }
        }
    }
    val designOptions: MenuDesign get() = design ?: MenuDesign()
    /** The style the reader chose, which is what is saved, sent and sold. */
    val selectedPosterStyle: PosterStyle get() = PosterStyle.fromID(posterStyle)
    /** The style it is drawn in on this device. */
    val shownPosterStyle: PosterStyle get() = PaintedStyles.shown(selectedPosterStyle)
    val selectedPaper: Paper get() = paperFor(selectedPosterStyle)
    fun paperFor(template: PosterStyle): Paper = paper?.let(Paper::fromID) ?: if (style == "chalkboard") Paper.chalkboard else template.defaultPaper
    fun withPaper(value: Paper): DrinkMenu = copy(paper = value.name, style = if (value == Paper.chalkboard) "chalkboard" else "paper")
    fun withPosterStyle(value: PosterStyle): DrinkMenu = copy(posterStyle = value.takeUnless { it == PosterStyle.list }?.name)
    fun displayTitle(l10n: L10n = L10n()): String = title.takeUnless(String::isBlank) ?: l10n.tr("未命名酒单")
    val isDraft: Boolean get() = drinks.isEmpty()
    val ingredientIDs: Set<String> get() = ingredients.map { it.id }.toSet()
    val pantry: Pantry get() = Pantry(ingredientIDs, includesStaples = false)
    fun catalog(current: Catalog): Catalog = Catalog(current.ingredients.values + ingredients + drinks.flatMap { it.snapshot.ingredients }, current.products, current.recipes, current.famous)
    fun adding(recipe: Recipe, catalog: Catalog): DrinkMenu {
        if (drinks.any { it.snapshot.recipe.id == recipe.id }) return this
        val saved = recipe.items.flatMap { catalog.lineage(it.ingredient) }.distinct().sorted().mapNotNull(catalog::ingredient)
        return copy(drinks = drinks + Drink(snapshot = RecipeSnapshot(recipe, ingredients = saved)))
    }
    fun candidates(current: Catalog, l10n: L10n = L10n()): List<DrinkSummary> {
        val catalog = catalog(current); val builder = MenuBuilder(catalog); val recommendations = builder.menu(pantry, includesNonAlcoholic = true)
        val best = (if (usesIngredients) recommendations.ready + recommendations.almost + recommendations.all else recommendations.all).distinctBy { it.recipe.cocktailID }
        val personal = catalog.recipes.filter { it.isPersonal && best.none { selected -> selected.id == it.id } }.map { builder.summary(it, pantry) }
        val collator = Collator.getInstance(l10n.locale)
        return (best + personal).sortedWith { a, b ->
            when {
                usesIngredients && a.neededCount != b.neededCount -> a.neededCount.compareTo(b.neededCount)
                a.usesSubstitute != b.usesSubstitute -> a.usesSubstitute.compareTo(b.usesSubstitute)
                else -> collator.compare(l10n.recipeName(a.recipe), l10n.recipeName(b.recipe))
            }
        }
    }
    val isValid: Boolean get() = title.length <= 120 && subtitle.length <= 500 && drinks.size <= 100 && ingredients.size <= 1000 &&
        guests.orEmpty().let { names -> names.size <= 200 && names.all { it.firstCharacters(60) == it } } &&
        (design?.isValid != false) && drinks.map { it.id.uppercase() }.distinct().size == drinks.size &&
        drinks.map { it.snapshot.recipe.id }.distinct().size == drinks.size && ingredients.distinctBy { it.id }.size == ingredients.size &&
        drinks.all { drink -> val recipe = drink.snapshot.recipe
            recipe.name.isNotEmpty() && recipe.name.length <= 2000 && recipe.items.size in 1..100 &&
                recipe.items.all { it.amount.value.isFinite() && it.amount.value > 0 && it.amount.value <= 1_000_000 } &&
                drink.snapshot.ingredients.size <= 1000 && drink.snapshot.ingredients.distinctBy { it.id }.size == drink.snapshot.ingredients.size
        }
    companion object {
        fun create(title: String = "", now: Instant = Instant.now()): DrinkMenu = DrinkMenu(title = title, createdAt = JsonPrimitive(now.toString()), posterStyle = "dusk", showsDescriptions = false)
        fun sorted(menus: List<DrinkMenu>, archived: Boolean = false): List<DrinkMenu> = menus.filter { it.isArchived == archived }
            .sortedWith(compareByDescending<DrinkMenu> { it.isPinned }.thenByDescending { instant(it.modifiedAt) }.thenBy { it.id })
        /** Swift's ordinary JSONEncoder uses seconds since 2001; archive export uses ISO 8601. */
        fun instant(value: JsonElement?): Instant = (value as? JsonPrimitive)?.let { primitive ->
            if (primitive.isString) runCatching { Instant.parse(primitive.content) }.getOrNull()
            else primitive.doubleOrNull?.takeIf(Double::isFinite)?.let { seconds ->
                runCatching { Instant.ofEpochSecond(978307200).plusMillis((seconds * 1000).toLong()) }.getOrNull()
            }
        } ?: Instant.EPOCH
    }
}

typealias MenuDrink = DrinkMenu.Drink
typealias MenuPosterStyle = DrinkMenu.PosterStyle
typealias MenuPaper = DrinkMenu.Paper

/** Reconciles only edited known values. Nested future fields, enum IDs and date representations survive round trips. */
class MenuDocument private constructor(val menu: DrinkMenu, private val original: JsonObject, private val baseline: JsonObject) {
    fun withMenu(value: DrinkMenu): MenuDocument = MenuDocument(value, original, baseline)
    fun encode(): JsonObject = reconcile(original, baseline, serialized(menu)).jsonObject
    fun duplicate(now: Instant = Instant.now(), l10n: L10n = L10n(), newID: () -> String = ::menuUUID): MenuDocument {
        val data = encode(); val oldDrinks = data["drinks"]!!.jsonArray
        val ids = menu.drinks.associate { it.id to newID() }
        val suffix = l10n.tr("{0} · 副本", "")
        val title = l10n.tr("{0} · 副本", menu.displayTitle(l10n).take((120 - suffix.length).coerceAtLeast(0)))
        val design = data["design"] as? JsonObject
        val text = design?.get("text") as? JsonObject
        val copied = data.toMutableMap().apply {
            put("id", JsonPrimitive(newID())); put("title", JsonPrimitive(title)); put("createdAt", JsonPrimitive(now.toString())); put("modifiedAt", JsonPrimitive(now.toString()))
            put("isPinned", JsonPrimitive(false)); put("isArchived", JsonPrimitive(false))
            // A copy has not been poured for anybody yet.
            remove("guests")
            put("drinks", JsonArray(oldDrinks.map { raw -> JsonObject(raw.jsonObject + ("id" to JsonPrimitive(ids.getValue(raw.jsonObject.getValue("id").jsonPrimitive.content)))) }))
            if (design != null) put("design", JsonObject(design + ("text" to JsonObject(text.orEmpty().mapNotNull { (key, value) -> ids.entries.firstOrNull { it.key.equals(key, true) }?.value?.let { it to value } }.toMap()))))
        }
        return decode(JsonObject(copied))
    }
    companion object {
        private val documentJson = Json(Catalog.json) { coerceInputValues = true }
        fun decode(value: JsonObject): MenuDocument {
            val menu = documentJson.decodeFromJsonElement(DrinkMenu.serializer(), value)
            return MenuDocument(menu, value, serialized(menu))
        }
        fun decode(value: String): MenuDocument = decode(Catalog.json.parseToJsonElement(value).jsonObject)
        fun create(menu: DrinkMenu): MenuDocument { val data = serialized(menu); return MenuDocument(menu, data, data) }
        private fun serialized(menu: DrinkMenu): JsonObject = Catalog.json.encodeToJsonElement(DrinkMenu.serializer(), menu).jsonObject
        private fun reconcile(original: JsonElement?, before: JsonElement?, after: JsonElement): JsonElement {
            if (after == before) return original ?: after
            if (after is JsonObject && before is JsonObject && original is JsonObject) {
                val result = original.toMutableMap()
                (before.keys - after.keys).forEach(result::remove)
                after.forEach { (key, value) -> result[key] = reconcile(original[key], before[key], value) }
                return JsonObject(result)
            }
            if (after is JsonArray && before is JsonArray && original is JsonArray) {
                val key = listOf("id", "ingredient").firstOrNull { field ->
                    (before + after).all { it is JsonObject && it[field] is JsonPrimitive } &&
                        before.map { it.jsonObject[field] }.distinct().size == before.size && after.map { it.jsonObject[field] }.distinct().size == after.size
                }
                return JsonArray(after.mapIndexed { index, item ->
                    val oldIndex = if (key != null) before.indexOfFirst { it.jsonObject[key] == item.jsonObject[key] } else if (after.size == before.size) index else -1
                    reconcile(original.getOrNull(oldIndex), before.getOrNull(oldIndex), item)
                })
            }
            return after
        }
    }
}
