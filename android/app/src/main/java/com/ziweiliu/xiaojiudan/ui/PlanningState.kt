package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import kotlinx.serialization.json.*
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** A local editable draft; all amounts and allocation stay in PartyPrep. */
internal data class PlanningPartyDraft(
    val date: String = LocalDate.now().toString(), val guests: Int = 4, val perGuest: Int = 1,
    val recipeIDs: List<String> = emptyList(), val alcoholFreeID: String? = null,
    val alcoholFreeGuests: Int = 0, val checked: Set<String> = emptySet(),
) {
    fun sanitized(catalog: Catalog): PlanningPartyDraft {
        val valid = recipeIDs.mapNotNull(catalog::recipe).filterNot { it.isNonAlcoholic }.distinctBy { it.cocktailID }.take(3).map { it.id }
        val zero = alcoholFreeID?.let(catalog::recipe)?.takeIf { it.isNonAlcoholic }?.id
        val count = guests.coerceIn(1, 200)
        return copy(date = runCatching { LocalDate.parse(date).also { require(it.year in 1900..2100) }.toString() }.getOrDefault(LocalDate.now().toString()),
            guests = count, perGuest = perGuest.coerceIn(1, 3), recipeIDs = valid, alcoholFreeID = zero,
            alcoholFreeGuests = if (zero == null) 0 else alcoholFreeGuests.coerceIn(1, count), checked = checked.take(2000).toSet())
    }
    fun changed(next: PlanningPartyDraft): PlanningPartyDraft = if (copy(checked = emptySet()) == next.copy(checked = emptySet())) next else next.copy(checked = emptySet())
    fun recipes(catalog: Catalog) = (recipeIDs + listOfNotNull(alcoholFreeID)).mapNotNull(catalog::recipe)
    val encoded: String get() = buildJsonObject {
        put("date", date); put("guests", guests); put("perGuest", perGuest)
        put("recipeIDs", JsonArray(recipeIDs.map(::JsonPrimitive))); alcoholFreeID?.let { put("alcoholFreeID", it) }
        put("alcoholFreeGuests", alcoholFreeGuests); put("checked", JsonArray(checked.sorted().map(::JsonPrimitive)))
    }.toString()
    companion object {
        fun decode(text: String?): PlanningPartyDraft? = runCatching {
            if (text == null || text.length > 100_000) return null
            val obj = Json.parseToJsonElement(text).jsonObject
            PlanningPartyDraft(obj["date"]?.jsonPrimitive?.content ?: LocalDate.now().toString(),
                obj["guests"]?.jsonPrimitive?.int ?: 4, obj["perGuest"]?.jsonPrimitive?.int ?: 1,
                obj["recipeIDs"]?.jsonArray?.map { it.jsonPrimitive.content }.orEmpty(), obj["alcoholFreeID"]?.jsonPrimitive?.contentOrNull,
                obj["alcoholFreeGuests"]?.jsonPrimitive?.int ?: 0, obj["checked"]?.jsonArray?.map { it.jsonPrimitive.content }?.toSet().orEmpty())
        }.getOrNull()
    }
}

internal data class PlanningNoteRow(val title: String, val detail: String? = null, val checkID: String? = null, val heading: Boolean = false)
internal data class PlanningNote(val title: String, val subtitle: String, val rows: List<PlanningNoteRow>, val checked: Set<String> = emptySet()) {
    val text: String get() = (listOf(title, subtitle) + rows.map { row ->
        (if (row.checkID != null) if (row.checkID in checked) "☑ " else "☐ " else "") + row.title + row.detail?.let { " · $it" }.orEmpty()
    }).joinToString("\n")
}

internal fun planningPartyNote(plan: PartyPrep.Plan, draft: PlanningPartyDraft, catalog: Catalog, words: L10n, pounds: Boolean): PlanningNote {
    val rows = buildList {
        plan.drinks.forEach { add(PlanningNoteRow(words.recipeName(it.recipe), words.count("{0} 杯", it.servings))) }
        if (draft.recipeIDs.isEmpty() && draft.alcoholFreeGuests < draft.guests)
            add(PlanningNoteRow(words.count("还有 {0} 位朋友未分配饮品。", draft.guests - draft.alcoholFreeGuests)))
        fun section(source: String) { add(PlanningNoteRow(words.tr(source), heading = true)) }
        fun ingredient(line: PartyPrep.Line) { add(PlanningNoteRow(words.ingredientName(line.ingredient),
            ShoppingReason.forParty(line).text(words, pounds) + if (line.runningLow) " · " + words.tr("可能不够") else "", line.id)) }
        section("要买"); plan.shopping.forEach(::ingredient)
        if (plan.iceKG > 0) add(PlanningNoteRow(words.tr("冰块"), ShoppingReason.PartyAmount.Ice(plan.iceKG, plan.icePounds).text(words, pounds), "ice"))
        val stocked = plan.ingredients.filterNot { it.shouldBuy }
        if (stocked.isNotEmpty()) { section("酒柜"); stocked.forEach(::ingredient) }
        add(PlanningNoteRow(words.tr("数量是估算，已给水果多留 20%。酒柜只记有无，不推测剩余量。")))
        if (plan.ingredients.any { it.substituted }) add(PlanningNoteRow(words.tr("替代材料请先核对原配方。")))
        section("前一天"); add(PlanningNoteRow(words.tr("准备干净容器、杯子和冰。"), checkID = "prepare"))
        if (plan.syrupWaterML > 0) add(PlanningNoteRow(words.tr("等量白糖和水，化开后冷藏。"), words.tr("加水") + " · " + Serving.volume(plan.syrupWaterML, words.ounces, words)))
        fun batchEntries(fresh: Boolean) { plan.drinks.filter { drink -> drink.recipe.items.any { catalog[it.ingredient]?.kind == IngredientKind.juice } == fresh }.forEach { drink ->
            if (Batch.plan(drink.recipe, Batch.Container.Servings(drink.servings), catalog).canBatch) add(PlanningNoteRow(words.tr("整瓶预调"), words.recipeName(drink.recipe)))
        } }
        batchEntries(false)
        section("开门前"); add(PlanningNoteRow(words.tr("现挤果汁并冷藏；气泡饮料上桌前再开。"), checkID = "fresh"))
        batchEntries(true)
        add(PlanningNoteRow(words.tr("全程冷藏在 4°C 以下；易腐材料室温超过 2 小时（高于 32°C 时 1 小时）要丢弃。")))
        section("客人到了"); add(PlanningNoteRow(words.tr("按配方现调，杯子不够就洗后再用。"), checkID = "serve"))
        plan.drinks.forEach { add(PlanningNoteRow(words.label(it.recipe.glass), words.count("{0} 个", it.servings)))
            if (it.recipe.garnish.isNotEmpty()) add(PlanningNoteRow(it.recipe.garnish.joinToString(words.listSeparator, transform = words::label))) }
    }
    val date = runCatching { LocalDate.parse(draft.date).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(words.locale)) }.getOrDefault(draft.date)
    return PlanningNote(words.tr("朋友要来"), date + " · " + words.count("{0} 位朋友", plan.guests), rows, draft.checked)
}

internal fun planningBatchNote(plan: Batch.Plan, catalog: Catalog, words: L10n): PlanningNote {
    val rows = buildList {
        add(PlanningNoteRow(words.count("{0} 杯", plan.servings), Serving.volume(plan.totalML, words.ounces, words)))
        plan.lines.forEach { add(PlanningNoteRow(catalog[it.ingredient]?.let(words::ingredientName) ?: it.ingredient,
            Serving.text(it.amount, ounces = words.ounces, l10n = words) + " · " + words.tr("倒到 {0}", Serving.volume(it.cumulativeML, words.ounces, words)))) }
        if (plan.waterML > 0) add(PlanningNoteRow(words.tr("加水"), words.tr("约 {0}", Serving.volume(plan.waterML, words.ounces, words)) + " · " + words.tr("倒到 {0}", Serving.volume(plan.totalML, words.ounces, words))))
        add(PlanningNoteRow(words.tr("每杯倒 {0}", words.tr("约 {0}", Serving.volume(plan.perGlassML, words.ounces, words))), heading = true))
        add(PlanningNoteRow(words.tr("水量是估算，先试调一杯。")))
        add(PlanningNoteRow(words.tr(if (plan.shakeAtServing) "上桌时加冰摇匀，再滤入杯中。" else "按原配方的冰和杯饰上桌。")))
        if (plan.addAtServing.isNotEmpty() || plan.recipe.garnish.isNotEmpty()) {
            add(PlanningNoteRow(words.tr("上桌再加"), words.tr("每杯"), heading = true))
            plan.addAtServing.forEach { add(PlanningNoteRow(catalog[it.ingredient]?.let(words::ingredientName) ?: it.ingredient, Serving.text(it.amount, ounces = words.ounces, l10n = words))) }
            if (plan.recipe.garnish.isNotEmpty()) add(PlanningNoteRow(plan.recipe.garnish.joinToString(words.listSeparator, transform = words::label)))
            if (plan.addAtServing.any { Batch.sparkling(it.ingredient, catalog) }) add(PlanningNoteRow(words.tr("每杯照原配方补气泡和杯饰。")))
        }
        add(PlanningNoteRow(words.tr("冷藏，不冷冻。预计酒精度不能保证不结冰。")))
        if (plan.hasFreshJuice) add(PlanningNoteRow(words.tr("含果汁的当天调好、当天用完。")))
        add(PlanningNoteRow(words.tr("全程冷藏在 4°C 以下；易腐材料室温超过 2 小时（高于 32°C 时 1 小时）要丢弃。")))
    }
    return PlanningNote(words.tr("整瓶预调"), words.recipeName(plan.recipe), rows)
}
