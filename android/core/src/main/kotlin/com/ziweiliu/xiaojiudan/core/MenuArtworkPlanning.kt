package com.ziweiliu.xiaojiudan.core

import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** Exact ordered least-squares partition used on iOS, including earlier-page tie breaking. */
object MenuPagination {
    fun boundaries(weights: List<Double>, pages: Int): List<Int> {
        val n = weights.size
        if (n == 0) return listOf(0)
        val count = pages.coerceIn(1, n)
        if (count == 1) return listOf(0, n)
        if (count == n) return (0..n).toList()
        val prefix = DoubleArray(n + 1)
        weights.forEachIndexed { i, weight -> prefix[i + 1] = prefix[i] + if (weight.isFinite()) max(1.0, weight) else 1.0 }
        val target = prefix[n] / count
        val cost = Array(count + 1) { DoubleArray(n + 1) { Double.POSITIVE_INFINITY } }
        val previous = Array(count + 1) { IntArray(n + 1) }
        cost[0][0] = 0.0
        for (page in 1..count) for (end in page..n) for (start in end - 1 downTo page - 1) {
            val difference = prefix[end] - prefix[start] - target
            val score = cost[page - 1][start] + difference * difference
            if (score < cost[page][end] - .000001) { cost[page][end] = score; previous[page][end] = start }
        }
        var end = n
        val result = mutableListOf(n)
        for (page in count downTo 1) { end = previous[page][end]; result += end }
        return result.reversed()
    }
}

/** Keep the same bounded row search and paper palette as MenuComposition.swift. */
object MenuComposition {
    /** See MenuComposition.Margins on iOS. Reserve 14% for the header and 17%
     * for floating actions, capped for scrolling long images. */
    class Margins(content: Double, coast: Boolean, cellar: Boolean) {
        private val body = min(900.0, content)
        private val minimumTop = if (coast) 144.0 else if (cellar) 120.0 else 76.0
        val top = max(minimumTop, ceil(body * 14 / 69))
        val bottom = max(if (coast) 128.0 else 78.0, ceil((top + body) * 17 / 83))
    }

    class Caption(name: String, detail: String, scale: Double, colors: List<String>) {
        private val lengths = listOf(name, detail).flatMapIndexed { index, field ->
            field.split('\n').map { line ->
                line.codePoints().toArray().sumOf { if (it < 0x2E80) .55 else 1.0 } * (if (index == 0) 18 else 13) * scale
            }
        }
        val pigment = colors.mapNotNull { it.removePrefix("#").toIntOrNull(16) }.maxByOrNull {
            val r = it shr 16 and 255; val g = it shr 8 and 255; val b = it and 255
            val high = maxOf(r, g, b)
            (high - minOf(r, g, b)).toDouble() / max(1, high)
        } ?: 0xE8D5A8
        val sunset: Boolean get() {
            val r = pigment shr 16 and 255; val g = pigment shr 8 and 255; val b = pigment and 255
            return r > g + 55 || (r < 145 && g < 110 && b < 110)
        }
        fun height(width: Int) = lengths.sumOf { ceil(it / width) }
    }

    fun landscape(copy: List<Caption>, paper: MenuPaper) = when {
        paper == MenuPaper.chalkboard -> "menu-moon"
        paper == MenuPaper.kraft || copy.count { it.sunset } * 2 > copy.size -> "menu-dusk"
        else -> "menu-cove"
    }

    fun rows(copy: List<Caption>, columns: Int): List<Int> {
        val n = copy.size
        val costs = DoubleArray(n + 1) { Double.POSITIVE_INFINITY }
        val steps = IntArray(n)
        costs[n] = 0.0
        for (i in n - 1 downTo 0) {
            for (size in 1..min(columns.coerceIn(1, 3), n - i)) {
                val row = copy.subList(i, i + size)
                val heights = row.map { it.height(when (size) { 1 -> 320; 2 -> 180; else -> 114 }) }
                val tallest = heights.max()
                var cost = costs[i + size] + 9 + tallest + 1.6 * (tallest - heights.average())
                if (size == 1 && n > 1) {
                    cost += 5 + kotlin.math.abs(2.0 * i + 1 - n) / n
                    if (i + 1 == n && n > 3) cost += 3
                }
                if (size == 3) cost += max(0.0, tallest - 6) * 2
                row.zipWithNext().forEach { (a, b) -> if (a.pigment == b.pigment) cost += .5 }
                if (cost <= costs[i]) { costs[i] = cost; steps[i] = size }
            }
        }
        return buildList {
            var i = 0
            while (i < n) { add(steps[i]); i += steps[i] }
        }
    }

    fun signatureRows(count: Int) = rows(List(count.coerceAtLeast(0)) { Caption("", "", 1.0, emptyList()) }, 2)
}

object MenuArtworkPlanning {
    fun recommendedPageCount(menu: DrinkMenu): Int = max(1, (menu.drinks.size + menu.selectedPosterStyle.pageCapacity - 1) / menu.selectedPosterStyle.pageCapacity)
    fun pages(menu: DrinkMenu, catalog: Catalog, l10n: L10n = L10n()): List<List<MenuDrink>> {
        if (menu.drinks.isEmpty()) return emptyList()
        if (menu.designOptions.longImage) return listOf(menu.drinks)
        val count = (menu.designOptions.pageCount ?: recommendedPageCount(menu)).coerceIn(1, menu.drinks.size)
        val cuts = MenuPagination.boundaries(menu.drinks.map { weight(it, menu, catalog, l10n) }, count)
        return cuts.zipWithNext { from, until -> menu.drinks.subList(from, until) }
    }
    fun weight(drink: MenuDrink, menu: DrinkMenu, catalog: Catalog, l10n: L10n = L10n()): Double {
        val copy = menu.designOptions.copyFor(drink.id)
        val recipe = drink.snapshot.recipe
        val name = copy?.name ?: l10n.recipeName(recipe)
        val note = if (menu.showsDescriptions) copy?.note ?: l10n.recipeContent(recipe, recipe.tagline) else ""
        val words = lines(note, 20.0) + if (menu.showsMeasures) lines(drink.composition(catalog, true, l10n), 25.0) else 0.0
        return 8 + lines(name, 14.0) + words * menu.designOptions.textScale
    }
    private fun lines(value: String, width: Double): Double = ceil(value.codePoints().toArray().sumOf { if (Character.isIdeographic(it)) 1.0 else .55 } / width)
    fun stickers(menu: DrinkMenu, catalog: Catalog, l10n: L10n = L10n()): List<MenuDesign.Sticker> {
        val count = pages(menu, catalog, l10n).size
        if (count == 0) return emptyList()
        return menu.designOptions.stickers.orEmpty().filter { MenuStickerAsset.fromID(it.asset) != null }
            .map { it.copy(page = it.page.coerceIn(0, count - 1)) }
    }
    /** Explicit user action only. A newly created menu has no automatic/manual stickers. */
    fun arrangeStickers(menu: DrinkMenu, catalog: Catalog, l10n: L10n = L10n(), newID: () -> String = ::menuUUID): List<MenuDesign.Sticker> =
        pages(menu, catalog, l10n).flatMapIndexed { page, drinks ->
            MenuStickerMatcher.ranked(drinks, catalog, l10n).take(2).mapIndexed { index, asset ->
                MenuDesign.Sticker(newID(), asset.name, page, if (index == 0) .88 else .12, if (index == 0) .08 else .92, .14, if (index == 0) 12.0 else -12.0)
            }
        }.take(MenuDesign.maximumStickers)
    fun newSticker(asset: MenuStickerAsset, page: Int, countOnPage: Int): MenuDesign.Sticker {
        val positions = listOf(.12 to .08, .88 to .9, .9 to .06, .12 to .9)
        val position = positions[Math.floorMod(countOnPage, positions.size)]
        return MenuDesign.Sticker(asset = asset.name, page = page, x = position.first, y = position.second)
    }
    /** First base wins a usage tie; snapshot-only custom bottles remain renderable. */
    fun base(drinks: List<MenuDrink>, catalog: Catalog): Ingredient? {
        val bases = drinks.mapNotNull { drink -> drink.snapshot.recipe.base?.let { drink.snapshot.catalog(catalog)[it] } }
        val counts = bases.groupingBy { it.id }.eachCount()
        return bases.maxByOrNull { counts.getValue(it.id) }
    }
}

object MenuStickerMatcher {
    private val terms = linkedMapOf(
        MenuStickerAsset.lime to listOf("lime", "青柠", "青檸"), MenuStickerAsset.lemon to listOf("lemon", "柠檬", "檸檬"),
        MenuStickerAsset.orange to listOf("orange", "橙", "triple_sec", "curacao"), MenuStickerAsset.grapefruit to listOf("grapefruit", "西柚", "葡萄柚"),
        MenuStickerAsset.mint to listOf("mint", "menthe", "薄荷"), MenuStickerAsset.olive to listOf("olive", "橄榄", "橄欖"),
        MenuStickerAsset.salt to listOf("salt", "saline", "盐", "鹽"), MenuStickerAsset.cherry to listOf("cherry", "cherries", "樱桃", "櫻桃"),
        MenuStickerAsset.pineapple to listOf("pineapple", "菠萝", "鳳梨", "凤梨"), MenuStickerAsset.rosemary to listOf("rosemary", "迷迭香"),
        MenuStickerAsset.cinnamon to listOf("cinnamon", "肉桂", "桂皮"), MenuStickerAsset.coffee to listOf("coffee", "espresso", "咖啡"),
    )
    fun ranked(drinks: List<MenuDrink>, catalog: Catalog, l10n: L10n = L10n()): List<MenuStickerAsset> {
        val scores = mutableMapOf<MenuStickerAsset, Int>()
        drinks.forEach { drink ->
            val resolved = drink.snapshot.catalog(catalog); val matches = mutableSetOf<MenuStickerAsset>()
            val garnish = drink.snapshot.recipe.garnish.map { it.name.lowercase() }
            terms.forEach { (asset, terms) -> if (garnish.any { value -> terms.any(value::contains) }) matches += asset }
            drink.snapshot.recipe.items.forEach { item -> resolved.lineage(item.ingredient).forEach { id ->
                val ingredient = resolved[id]
                val words = (listOf(id) + ingredient?.let { listOf(it.name, it.nameEn, l10n.ingredientName(it)) + it.aliases }.orEmpty()).joinToString(" ").lowercase()
                terms.forEach { (asset, terms) ->
                    val limeWithoutLemon = (words.contains("青柠") || words.contains("lime")) && !words.contains("lemon")
                    if (!(asset == MenuStickerAsset.lemon && limeWithoutLemon) && terms.any(words::contains)) matches += asset
                }
            } }
            matches.forEach { scores[it] = (scores[it] ?: 0) + 1 }
        }
        return scores.keys.sortedWith(compareByDescending<MenuStickerAsset> { scores[it] }.thenBy { it.name })
    }
}
