package com.ziweiliu.xiaojiudan.core

data class ListReading(val matches: List<LabelMatch> = emptyList(), val unread: List<String> = emptyList())

/** Recipe lines retain their order and repeats; headings/captions are only a cabinet-list concern. */
fun LabelMatcher.matchRecipeIngredients(lines: List<String>): List<List<LabelMatch>> {
    LabelMatcher.checkInput(lines)
    return lines.map { ingredientMatches(it) }
}

private fun LabelMatcher.ingredientMatches(item: String, text: FoldedText = fold(item)): List<LabelMatch> {
    val named = listWords.ingredient(text)
    val found = match(listOf(item))
    if (found.isEmpty() && named != null) return listOf(LabelMatch(named, null, item, 1.0))
    val isName = named != null || listWords.isBrand(text)
    return found.map { if (isName) it.copy(score = maxOf(it.score, 0.6)) else it }
}

fun LabelMatcher.matchList(lines: List<String>): ListReading {
    LabelMatcher.checkInput(lines)
    val rows = mutableListOf<List<LabelMatch>>(); val unread = mutableListOf<String>(); val unreadKeys = mutableSetOf<String>()
    for (raw in lines) {
        val item = PastedList.itemText(raw); val text = fold(item)
        if (text.characters.isEmpty() || listWords.isNoise(text) && !listWords.isOwnName(text)) continue
        val found = ingredientMatches(item, text)
        if (found.isEmpty()) { if (unreadKeys.add(text.characters)) unread += item } else rows += found
    }
    fun namedAlike(ingredient: String, category: String): Boolean {
        val named = FoldedText(catalog[category]?.nameEn.orEmpty()).words.toSet()
        return named.isNotEmpty() && FoldedText(catalog[ingredient]?.nameEn.orEmpty()).words.toSet().containsAll(named)
    }
    val withoutCaptions = rows.indices.flatMap { i ->
        val neighbours = listOf(i - 1, i + 1).filter { it in rows.indices }.flatMap { rows[it] }
        rows[i].filter { match -> match.product != null || !match.isConfident || neighbours.none { other ->
            if (other.product != null) related(other.ingredient, match.ingredient) || namedAlike(other.ingredient, match.ingredient)
            else other.ingredient != match.ingredient && match.ingredient in catalog.lineage(other.ingredient)
        } }
    }
    val branded = withoutCaptions.filter { it.product != null }.map { it.ingredient }.toSet()
    val products = mutableSetOf<String>(); val categories = mutableSetOf<String>()
    return ListReading(withoutCaptions.filter { match ->
        match.product?.let { products.add(it.id) } ?: (match.ingredient !in branded && categories.add(match.ingredient))
    }, unread)
}

object PastedList {
    fun lines(text: String): List<String> {
        val lines = text.split(Regex("[,，、;；|\\r\\n\\u0085\\u2028\\u2029]+" )).map { it.trim() }.filter { it.isNotEmpty() }
        LabelMatcher.checkInput(lines)
        return lines
    }
    private val bullet = Regex("^(?:[•·\\-–—*+○●◦▪☐☑☒✓✔✗✘›>]|\\d{1,3}[.)、:]|\\(\\d{1,3}\\))\\s*")
    private val count = Regex("\\s*(?:[x×]\\s?\\d{1,3}|\\(\\d{1,3}\\))$")
    internal fun itemText(line: String): String = line.trim()
        .replace(bullet, "")
        .replace(count, "").trim()
}

internal class ListWords(private val matcher: LabelMatcher) {
    private val names = mutableMapOf<String, String?>()
    private val ownNames: Set<String>
    private val brands: Set<String>
    private val drinks: Set<String>
    init {
        val catalog = matcher.catalog; val l10n = matcher.l10n
        val ingredients = catalog.ingredients.values.sortedBy { it.id }
        val own = mutableSetOf<String>()
        ingredients.forEach { ingredient ->
            (listOf(l10n.ingredientName(ingredient), ingredient.name, ingredient.nameEn) + ingredient.aliases).distinct().forEach { raw ->
                val text = matcher.fold(raw)
                if (raw == ingredient.name || raw == ingredient.nameEn) own += text.characters
                if (text.length >= 2) {
                    val key = text.characters
                    if (!names.containsKey(key)) names[key] = ingredient.id else if (names[key] != ingredient.id) names[key] = null
                }
            }
        }
        ownNames = own
        brands = catalog.products.flatMap { listOf(l10n.tr(it.brand), it.brand, it.brandEn) }.distinct().map { matcher.fold(it).characters }.toSet()
        drinks = catalog.recipes.filterNot { it.isPersonal }.flatMap { listOf(l10n.recipeName(it), it.name, it.nameEn) }.distinct().map { matcher.fold(it).characters }.toSet()
    }
    fun ingredient(text: FoldedText): String? {
        val words = text.words.filterNot { it in describing }.ifEmpty { text.words }
        val keys = mutableListOf(text.characters, words.joinToString(""))
        val last = words.lastOrNull()
        if (last != null && !FoldedText.isCJK(last.first())) {
            val stem = words.dropLast(1).joinToString("")
            listOf("ies" to "y", "es" to "", "s" to "").filter { (ending, _) -> last.length > ending.length + 2 && last.endsWith(ending) }
                .forEach { (ending, replacement) -> keys += stem + last.dropLast(ending.length) + replacement }
        }
        return keys.firstNotNullOfOrNull { names[it] }
    }
    fun isOwnName(text: FoldedText): Boolean = text.characters in ownNames
    fun isBrand(text: FoldedText): Boolean = text.characters in brands
    fun isNoise(text: FoldedText): Boolean {
        val key = text.characters
        if (key.none { it.isLetter() } || key in drinks || text.words.all { it in interfaceWords }) return true
        if (text.words.count { !FoldedText.isCJK(it.first()) } > 7 || key.count(FoldedText::isCJK) > 16) return true
        if (text.words.size == 1 && key.length <= 3 && key.any { it.isDigit() }) return true
        fun isNumber(word: String) = word.all { it.isDigit() }
        return text.words.any(::isNumber) && text.words.all { isNumber(it) || it in counting }
    }
    companion object {
        private val describing = setOf("fresh", "organic", "homemade", "house", "whole", "bottled", "leaves", "leaf", "sprigs")
        private val interfacePhrases = listOf(
            "my bar", "home bar", "my cabinet", "my shelf", "my ingredients", "ingredient", "inventory", "my bottles", "items",
            "my collection", "library", "edit", "done", "save", "search", "add", "add ingredients", "add bottle", "cancel",
            "back", "close", "settings", "home", "menu", "cocktails", "drinks", "recipes", "favorites", "favourites",
            "shopping list", "all", "filters", "sort", "select", "selected", "more", "browse", "explore", "discover", "profile",
            "account", "share", "import", "export", "today", "tonight", "for you", "new", "popular", "see all", "show all",
            "view all", "clear", "remove", "delete", "tap to add", "you can make", "missing", "in stock", "out of stock",
            "running low", "owned", "need", "buy", "next", "pro", "upgrade", "premium", "subscribe", "sign in",
            "spirits", "spirit", "liqueurs", "liqueur", "cordials", "mixers", "mixer", "bitters", "bitter", "juices", "juice",
            "syrups", "syrup", "garnishes", "garnish", "fresh", "produce", "dairy", "other", "others", "fruits", "fruit",
            "wines", "wine", "vermouth", "aperitif", "sodas", "pantry", "fridge", "essentials", "basics", "beer & wine",
            "tools", "glassware", "lte", "am", "pm",
        ) + "我的酒柜 酒柜 我的吧台 吧台 我的材料 材料 库存 编辑 完成 保存 搜索 添加 取消 返回 关闭 设置 首页 主页 酒单 鸡尾酒 配方 收藏 购物清单 全部 筛选 排序 选择 更多 发现 我的 分享 导入 导出 今天 基酒 烈酒 利口酒 调和饮料 果汁 装饰 其他 其它 水果 葡萄酒 汽水 厨房 冰箱 工具 杯具 能调 可调 缺少 快用完 已有".split(' ')
        private val interfaceWords = interfacePhrases.flatMap { FoldedText(it).words }.toSet()
        private val counting = (listOf("item", "items", "ingredient", "ingredients", "bottle", "bottles", "cocktail", "cocktails", "drink", "drinks", "recipe",
            "recipes", "can", "make", "you", "available", "total", "in", "my", "bar", "of", "selected", "missing", "need", "owned",
            "result", "results", "found", "x") + "样 瓶 杯 款 种 个 项 共 能调 可调 已选 缺".split(' ')).map { FoldedText(it).characters }.toSet()
    }
}
