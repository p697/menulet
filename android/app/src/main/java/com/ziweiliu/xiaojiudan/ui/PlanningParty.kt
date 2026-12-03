@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.platform.LanguageController
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

@Composable fun PartyScreen(recipes: List<Recipe>, catalog: Catalog, state: AppState, model: MenuletViewModel, onBack: () -> Unit,
    onFollow: (Recipe, Int) -> Unit = { _, _ -> }, seedServings: Int? = null) {
    val words = LocalWords.current
    val context = LocalContext.current
    val preferences = remember(context) { context.getSharedPreferences("party_planning", 0) }
    var encoded by rememberSaveable { mutableStateOf((if (seedServings != null) null else PlanningPartyDraft.decode(preferences.getString("draft", null)))?.sanitized(catalog)?.encoded
        ?: PlanningPartyDraft(guests = seedServings?.coerceIn(1, 200) ?: 4,
            recipeIDs = recipes.filterNot { it.isNonAlcoholic }.distinctBy { it.cocktailID }.take(3).map { it.id },
            alcoholFreeID = recipes.firstOrNull { it.isNonAlcoholic }?.id,
            alcoholFreeGuests = if (recipes.any { it.isNonAlcoholic }) (if (recipes.all { it.isNonAlcoholic }) seedServings ?: 4 else 1) else 0).sanitized(catalog).encoded) }
    val draft = remember(encoded, catalog) { (PlanningPartyDraft.decode(encoded) ?: PlanningPartyDraft()).sanitized(catalog) }
    SideEffect { if (preferences.getString("draft", null) != draft.encoded) preferences.edit().putString("draft", draft.encoded).apply() }
    var picker by rememberSaveable { mutableStateOf<String?>(null) }
    var datePicker by rememberSaveable { mutableStateOf(false) }
    var batchID by rememberSaveable { mutableStateOf<String?>(null) }
    var batchServings by rememberSaveable { mutableIntStateOf(1) }
    var submitted by rememberSaveable { mutableStateOf("") }
    var addedFor by rememberSaveable { mutableStateOf("") }
    val save = rememberCabinetSave(model) { addedFor = submitted }
    val low = remember(state.cabinet) { state.cabinet.groupBy { it.ingredient }.filterValues { it.isNotEmpty() && it.all { bottle -> bottle.isRunningLow } }.keys }
    val plan = remember(draft.recipeIDs, draft.alcoholFreeID, draft.guests, draft.perGuest, draft.alcoholFreeGuests, catalog, state.cabinetIngredientIDs, low) {
        PartyPrep.plan(draft.recipes(catalog), draft.guests, draft.perGuest, Pantry(state.cabinetIngredientIDs), catalog, draft.alcoholFreeGuests, low)
    }
    val pounds = LanguageController.systemLanguageTags(context).firstOrNull()?.let { Locale.forLanguageTag(it).country == "US" } == true
    val note = remember(plan, draft, catalog, words, pounds) { planningPartyNote(plan, draft, catalog, words, pounds) }
    val planKey = draft.copy(checked = emptySet()).encoded + plan.shopping.joinToString { it.id + it.amount + it.grams } + plan.iceKG
    fun change(next: PlanningPartyDraft) { encoded = draft.changed(next.sanitized(catalog)).encoded }
    fun showBatch(recipe: Recipe, count: Int) { batchID = recipe.id; batchServings = count }
    Column(Modifier.fillMaxSize()) {
        PageBar(tr("朋友要来"), onBack) { PlanningShareButton(note, plan.drinks.isNotEmpty()) }
        LazyColumn(contentPadding = PaddingValues(24.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            item {
                OutlinedButton(onClick = { datePicker = true }) { Icon(Icons.Outlined.CalendarMonth, null); Spacer(Modifier.width(8.dp)); Text(LocalDate.parse(draft.date).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(words.locale))) }
                PlanningNumberStepper(tr("几位朋友"), draft.guests, 1..200) { change(draft.copy(guests = it)) }
                PlanningNumberStepper(tr("每人大概几杯"), draft.perGuest, 1..3) { change(draft.copy(perGuest = it)) }
            }
            item {
                SectionHeading(tr("酒单"))
                Text(tr("最多选三款；杯数会在它们之间分配。"), color = MaterialTheme.colorScheme.onSurfaceVariant)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    draft.recipeIDs.forEach { id -> catalog.recipe(id)?.let { recipe -> InputChip(selected = true, onClick = { change(draft.copy(recipeIDs = draft.recipeIDs - id)) }, label = { Text(words.recipeName(recipe)) }, trailingIcon = { Icon(Icons.Outlined.Close, tr("移除"), Modifier.size(18.dp)) }) } }
                }
                if (draft.recipeIDs.size < 3) OutlinedButton(onClick = { picker = "cocktail" }) { Icon(Icons.Outlined.Add, null); Text(tr("选择")) }
            }
            item {
                SectionHeading(tr("不喝酒的朋友"))
                val zero = draft.alcoholFreeID?.let(catalog::recipe)
                if (zero != null) {
                    InputChip(selected = true, onClick = { change(draft.copy(alcoholFreeID = null, alcoholFreeGuests = 0)) }, label = { Text(words.recipeName(zero)) }, trailingIcon = { Icon(Icons.Outlined.Close, tr("移除"), Modifier.size(18.dp)) })
                    PlanningNumberStepper(tr("不喝酒的朋友"), draft.alcoholFreeGuests, 1..draft.guests) { change(draft.copy(alcoholFreeGuests = it)) }
                } else OutlinedButton(onClick = { picker = "zero" }) { Text(tr("为不喝酒的朋友选一杯")) }
                if (plan.drinks.isEmpty() && draft.recipeIDs.isEmpty() && draft.alcoholFreeGuests < draft.guests) Text(words.count("还有 {0} 位朋友未分配饮品。", draft.guests - draft.alcoholFreeGuests), color = MaterialTheme.colorScheme.secondary)
            }
            if (plan.drinks.isNotEmpty()) {
                item { SectionHeading(tr("备料清单")) }
                items(plan.drinks, key = { "recipe-" + it.id }) { drink ->
                    OutlinedCard(Modifier.fillMaxWidth()) {
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                                com.ziweiliu.xiaojiudan.ui.art.DrinkArtwork(drink.recipe, Modifier.width(64.dp).height(86.dp))
                                Text(words.recipeName(drink.recipe) + " · " + words.count("{0} 杯", drink.servings), Modifier.weight(1f).padding(start = 12.dp), style = MaterialTheme.typography.titleLarge)
                            }
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                TextButton(onClick = { showBatch(drink.recipe, drink.servings) }) { Text(tr("整瓶预调")) }
                                TextButton(onClick = { onFollow(drink.recipe, drink.servings.coerceAtMost(12)) }) { Text(words.count("并排调制 {0} 杯", drink.servings.coerceAtMost(12))) }
                            }
                        }
                    }
                }
                itemsIndexed(note.rows.drop(plan.drinks.size), key = { index, row -> row.checkID ?: "note-$index" }) { _, row ->
                    PlanningNoteRowView(row, row.checkID in draft.checked, row.checkID?.let { id -> { change(draft.copy(checked = if (id in draft.checked) draft.checked - id else draft.checked + id)) } })
                }
                item {
                    val all = note.rows.mapNotNull { it.checkID }.toSet()
                    if (all.isNotEmpty() && draft.checked.containsAll(all)) Text(tr("准备好了"), style = MaterialTheme.typography.titleLarge, color = MaterialTheme.colorScheme.primary)
                    Button(enabled = !save.saving && addedFor != planKey && (plan.shopping.isNotEmpty() || plan.iceKG > 0), onClick = {
                        submitted = planKey
                        val rows = plan.shopping.groupBy { it.ingredient.id }.map { (id, lines) -> ShoppingItemRecord(id, reason = ShoppingReason.Party(lines.map(ShoppingReason::forParty)).stored) }.toMutableList()
                        if (plan.iceKG > 0) rows += ShoppingItemRecord("ice", reason = ShoppingReason.Party(listOf(ShoppingReason.PartyAmount.Ice(plan.iceKG, plan.icePounds))).stored)
                        save.submit { update { old ->
                            val ids = rows.map { it.ingredient }.toSet()
                            val existing = old.shoppingList.associateBy { it.ingredient }
                            val updated = rows.map { row -> existing[row.ingredient]?.copy(reason = row.reason, storedReason = null) ?: row }
                            old.copy(shoppingList = old.shoppingList.filterNot { it.ingredient in ids } + updated)
                        } }
                    }, modifier = Modifier.fillMaxWidth()) { Text(tr(if (save.saving) "保存中…" else if (addedFor == planKey) "已在清单" else "缺的放进购物清单")) }
                }
            }
            item { Text(tr("下一场只存在这台设备上。"), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
    }
    picker?.let { kind -> PlanningRecipePicker(catalog, state, kind == "zero", draft.recipeIDs.mapNotNull(catalog::recipe).map { it.cocktailID }.toSet(), onDismiss = { picker = null }) { recipe ->
        if (recipe.isNonAlcoholic) change(draft.copy(alcoholFreeID = recipe.id, alcoholFreeGuests = maxOf(1, draft.alcoholFreeGuests)))
        else if (draft.recipeIDs.size < 3) change(draft.copy(recipeIDs = draft.recipeIDs + recipe.id))
        picker = null
    } }
    if (datePicker) {
        val dateState = rememberDatePickerState(initialSelectedDateMillis = LocalDate.parse(draft.date).toEpochDay() * 86_400_000)
        DatePickerDialog(onDismissRequest = { datePicker = false }, confirmButton = { TextButton(onClick = {
            dateState.selectedDateMillis?.let { change(draft.copy(date = LocalDate.ofEpochDay(it / 86_400_000).toString())) }; datePicker = false
        }) { Text(tr("完成")) } }, dismissButton = { TextButton(onClick = { datePicker = false }) { Text(tr("取消")) } }) { DatePicker(dateState) }
    }
    batchID?.let(catalog::recipe)?.let { recipe -> CabinetEditorSurface(onDismiss = { batchID = null }) {
        BatchScreen(recipe, catalog, onBack = { batchID = null }, onFollow = { target, count -> batchID = null; onFollow(target, count) }, initialServings = batchServings)
    } }
}

@Composable private fun PlanningRecipePicker(catalog: Catalog, state: AppState, alcoholFree: Boolean, excluded: Set<String>, onDismiss: () -> Unit, onPick: (Recipe) -> Unit) {
    val words = LocalWords.current
    var query by rememberSaveable { mutableStateOf("") }
    val recipes = remember(catalog, state.preferredVersions, alcoholFree, excluded) {
        val preferences = state.preferredVersions.associate { row -> row.cocktail to row.recipe }
        catalog.drinks.filter { it.isNonAlcoholic == alcoholFree && it.cocktailID !in excluded }.map { base ->
            catalog.preferredRecipe(base.cocktailID, preferences)?.takeIf { it.isNonAlcoholic == alcoholFree } ?: base
        }
    }
    val shown = remember(recipes, words, query) { val term = L10n.searchKey(query)
        recipes.filter { term.isEmpty() || (listOf(words.recipeName(it), it.nameEn) + it.aliases).any { name -> term in L10n.searchKey(name) } }.sortedBy(words::recipeName) }
    CabinetEditorSurface(onDismiss) {
        Column {
            PageBar(tr(if (alcoholFree) "为不喝酒的朋友选一杯" else "选择"), onDismiss)
            OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth().padding(20.dp), singleLine = true, label = { Text(tr("搜索配方")) })
            LazyColumn { items(shown, key = { it.id }) { recipe -> RecipeRow(recipe, onClick = { onPick(recipe) }) } }
        }
    }
}
