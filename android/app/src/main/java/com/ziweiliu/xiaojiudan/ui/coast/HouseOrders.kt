package com.ziweiliu.xiaojiudan.ui.coast

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.serialization.json.JsonObject

/** Pass the phone round. All guest quantities stay local to this visit, never altering the actual printed menu. */
@Composable internal fun HouseOrders(
    raw: JsonObject, catalog: Catalog, onBack: () -> Unit, onEdit: () -> Unit,
    onRecipe: (RecipeSnapshot) -> Unit, onMake: (RecipeSnapshot) -> Unit,
) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    val menu = remember(raw, words) { displayedMenu(MenuDocument.decode(raw).menu, raw, words) }
    var quantities by rememberSaveable(menu.id) { mutableStateOf<Map<String, Int>>(hashMapOf()) }
    var review by rememberSaveable(menu.id) { mutableStateOf(false) }
    val order = remember(menu, quantities) { MenuOrder(menu, quantities) }
    val showing = review && order.size > 0
    fun change(id: String, delta: Int) {
        quantities = HashMap(quantities).apply {
            val count = ((get(id) ?: 0) + delta).coerceIn(0, MenuOrder.MAX_SERVINGS)
            if (count == 0) remove(id) else put(id, count)
        }
    }
    fun back() { if (showing) review = false else onBack() }
    BackHandler { back() }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(horizontal = 5.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = ::back) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("返回"), tint = ink.ink) }
            Text(words.tr(if (showing) "点单" else "给朋友点酒"), style = type.item(18f), color = ink.ink,
                modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (showing) TextButton(onClick = { review = false; quantities = hashMapOf() }, Modifier.testTag("house.clear")) {
                Text(words.tr("清空点单"), style = type.body(15f), color = ink.accent)
            } else {
                TextButton(onClick = onEdit, modifier = Modifier.testTag("house.edit")) {
                    Icon(Icons.Outlined.Edit, null, Modifier.size(18.dp), tint = ink.ink)
                    Text(words.tr("编辑酒单"), Modifier.padding(start = 5.dp), style = type.body(15f))
                }
            }
        }
        HandRule(Modifier.padding(horizontal = 22.dp))
        if (showing) Totals(order, catalog, onMake, Modifier.weight(1f))
        else {
            LazyColumn(Modifier.weight(1f).fillMaxWidth(), contentPadding = PaddingValues(horizontal = 20.dp, vertical = 16.dp)) {
                item("menu") {
                    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                        CoastImage(menu.coverArt, Modifier.fillMaxWidth().height(138.dp), ContentScale.Crop)
                        Text(menu.displayTitle(words), Modifier.padding(top = 9.dp), style = type.title(27f), color = ink.ink,
                            textAlign = TextAlign.Center)
                        if (menu.subtitle.isNotBlank()) Text(menu.subtitle, Modifier.padding(top = 3.dp), style = type.body(15f),
                            color = ink.inkSoft, textAlign = TextAlign.Center)
                        HandRule(Modifier.padding(top = 17.dp))
                    }
                }
                items(menu.drinks, key = { it.id }) { drink ->
                    val recipe = drink.snapshot.recipe
                    val n = quantities[drink.id] ?: 0
                    val title = words.recipeName(recipe)
                    val strength = remember(drink, catalog, words) { drink.strength(catalog)?.text(words) ?: words.tr("酒精度待确认") }
                    Row(Modifier.fillMaxWidth().padding(vertical = 7.dp), verticalAlignment = Alignment.CenterVertically) {
                        Row(Modifier.weight(1f).clickable(role = Role.Button, onClickLabel = words.tr("看配方")) {
                            onRecipe(drink.snapshot)
                        }, verticalAlignment = Alignment.CenterVertically) {
                            FolioDrink(recipe, Modifier.size(88.dp, 110.dp), small = true)
                            Column(Modifier.weight(1f).padding(start = 11.dp, end = 6.dp)) {
                                Text(title, style = type.headline(20f), color = ink.ink, maxLines = 3, overflow = TextOverflow.Ellipsis)
                                if (words.showsEnglishEcho(recipe.nameEn, title) && recipe.nameEn.isNotBlank())
                                    Text(recipe.nameEn, style = type.english(16f), color = ink.inkSoft)
                                val notes = recipe.flavors.take(2).map(words::label) + strength
                                Text(notes.joinToString(" · "), style = type.caption(13.5f), color = ink.inkSoft)
                            }
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            if (n > 0) {
                                IconButton(onClick = { change(drink.id, -1) }, modifier = Modifier.size(41.dp).testTag("house.less.${drink.id}")) {
                                    Icon(Icons.Outlined.Remove, title + " −1", tint = ink.ink)
                                }
                                Text(n.toString(), color = ink.accent, style = type.hand(24f),
                                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
                            }
                            IconButton(onClick = { change(drink.id, 1) }, enabled = n < MenuOrder.MAX_SERVINGS,
                                modifier = Modifier.size(45.dp).testTag("house.more.${drink.id}")) {
                                HandRing(Modifier.size(37.dp), if (n < MenuOrder.MAX_SERVINGS) ink.accent else ink.inkFaint)
                                Icon(Icons.Outlined.Add, title + " +1", tint = if (n < MenuOrder.MAX_SERVINGS) ink.accent else ink.inkFaint)
                            }
                        }
                    }
                    HandRule(seed = InkRandom.hash(drink.id))
                }
            }
            Box(Modifier.padding(horizontal = 22.dp, vertical = 9.dp)) {
                if (order.size == 0) InkButton(words.tr("预览并分享"), onEdit,
                    Modifier.fillMaxWidth(), InkButtonKind.Secondary, Icons.Outlined.IosShare)
                else InkButton(words.tr("查看点单") + "   ·   " + words.count("{0} 杯", order.size), { review = true },
                    Modifier.fillMaxWidth().testTag("house.review"))
            }
        }
    }
}

@Composable private fun Totals(order: MenuOrder, catalog: Catalog, make: (RecipeSnapshot) -> Unit, modifier: Modifier) {
    val ink = LocalInk.current
    val words = LocalWords.current
    val type = LocalInkType.current
    LazyColumn(modifier.fillMaxWidth(), contentPadding = PaddingValues(22.dp)) {
        item { Text(words.count("{0} 杯", order.size), style = type.title(32f), color = ink.ink) }
        items(order.lines, key = { it.item.id }) { line ->
            Row(Modifier.fillMaxWidth().padding(vertical = 7.dp), verticalAlignment = Alignment.CenterVertically) {
                val snapshot = line.snapshot
                Text(words.recipeName(snapshot.recipe) + "   × " + line.count, style = type.item(18f), color = ink.ink,
                    modifier = Modifier.weight(1f))
                InkButton(words.tr("跟着调"), { make(snapshot) }, Modifier.testTag("house.make.${line.item.id}"),
                    InkButtonKind.Quiet, Icons.Outlined.PlayArrow)
            }
        }
        item {
            MenuSectionHeader(words.tr("材料合计"), "For the table", Modifier.padding(top = 16.dp))
            Text(words.tr("仅汇总必需材料，装饰另备。"), Modifier.padding(bottom = 13.dp), style = type.caption(15f), color = ink.inkSoft)
        }
        items(order.totals) { total ->
            Row(Modifier.fillMaxWidth().padding(vertical = 11.dp), verticalAlignment = Alignment.CenterVertically) {
                val name = (total.known ?: catalog[total.id])?.let(words::ingredientName) ?: total.id
                Text(name, color = ink.ink, style = type.item(17f), modifier = Modifier.weight(1f))
                Text(Serving.text(total.amount, ounces = words.ounces, l10n = words), color = ink.accent, style = type.body())
            }
            HandRule()
        }
    }
}
