package com.ziweiliu.xiaojiudan.ui.party

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.coast.FolioDrink
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.PaintStroke
import com.ziweiliu.xiaojiudan.ui.upTo

private const val NEW = "new"
/** Beyond this the words around the picture would leave no room for it. */
private const val SMALL_WORDS = 1.5f

/** Tonight's menu: its picture, the drinks on it to be changed one by one, and the ways it can be painted. */
@Composable internal fun PartyMenuPage(night: PartyNight, change: ((PartyNight) -> PartyNight) -> Unit, candidates: List<PartyPick.Candidate>, lacking: List<Ingredient>,
    catalog: Catalog, shelf: EveningShelf, actions: EveningActions) {
    val words = LocalWords.current
    /** The place on the menu being filled: a drink to change by its id, or `NEW`. */
    var place by rememberSaveable { mutableStateOf<String?>(null) }
    val filling = place?.takeIf { it == NEW || night.menu.drinks.any { drink -> drink.id == it } }
    fun settle(step: (DrinkMenu) -> DrinkMenu) { change { it.withMenu(step(it.menu)) }; place = null }
    fun take(recipe: Recipe) = settle { menu ->
        val drink = DrinkMenu().adding(recipe, catalog).drinks.first()
        if (filling == NEW) menu.copy(drinks = menu.drinks + drink) else menu.copy(drinks = menu.drinks.map { if (it.id == filling) drink else it })
    }
    PartySpread(facing = { EveningPicture(night.menu, catalog, shelf.programs, Modifier.fillMaxSize()) }) { open ->
        Column(Modifier.weight(1f).fillMaxWidth().then(if (open) Modifier.verticalScroll(rememberScrollState()) else Modifier), horizontalAlignment = Alignment.CenterHorizontally) {
            EveningTitle(night.menu.title, words.tr("酒单名称")) { title ->
                // The line under it named the old title.
                change { if (title == it.menu.title) it else it.copy(menu = it.menu.copy(title = title, subtitle = "")) }
            }
            if (!open) EveningPicture(night.menu, catalog, shelf.programs, Modifier.weight(1f).fillMaxWidth().padding(horizontal = 36.dp, vertical = 10.dp))
            Hint(night, filling, lacking, onShuffle = actions.shuffle, onDrop = { settle { menu -> menu.copy(drinks = menu.drinks.filterNot { it.id == filling }) } },
                onBrowse = { place = null; actions.browse() }, onCancel = { place = null })
            if (filling == null) Tonight(night.menu) { place = it } else Offered(night.menu, candidates, ::take)
            Styles(night.menu.selectedPosterStyle, shelf.hasPlus) { style -> change { it.copy(menu = it.menu.withPosterStyle(style)) } }
        }
        PartyButton(words.tr("让朋友点"), "party.order", enabled = night.menu.drinks.isNotEmpty(), onClick = actions.invite)
    }
}

/** The menu's name, written where it is read. */
@Composable private fun EveningTitle(title: String, placeholder: String, change: (String) -> Unit) {
    val ink = LocalInk.current
    val style = LocalInkType.current.display(24f).upTo(SMALL_WORDS).copy(color = ink.ink, textAlign = TextAlign.Center)
    BasicTextField(title, { change(it.replace('\n', ' ').firstCharacters(40)) }, Modifier.widthIn(max = 420.dp).fillMaxWidth().heightIn(min = 48.dp).padding(horizontal = 40.dp)
        .testTag("party.title").semantics { contentDescription = placeholder }, textStyle = style, singleLine = true,
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done), cursorBrush = SolidColor(ink.accent)) { inner ->
        Box(Modifier.fillMaxWidth().heightIn(min = 48.dp), contentAlignment = Alignment.Center) {
            if (title.isEmpty()) Text(placeholder, Modifier.fillMaxWidth(), style = style.copy(color = ink.inkFaint))
            inner()
        }
    }
}

/** What the row under it holds, and what can be done with it. */
@Composable private fun Hint(night: PartyNight, filling: String?, lacking: List<Ingredient>, onShuffle: () -> Unit, onDrop: () -> Unit, onBrowse: () -> Unit, onCancel: () -> Unit) {
    val words = LocalWords.current
    val style = LocalInkType.current.body(16f)
    val changing = night.menu.drinks.firstOrNull { it.id == filling }
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(start = 21.dp, end = 11.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(when {
            changing != null -> words.tr("把{0}换成", night.menu.drinkName(changing, words))
            filling != null -> words.tr("加一杯")
            lacking.isEmpty() -> if (night.menu.drinks.isEmpty()) "" else words.tr("都是家里能调的")
            else -> words.tr("还差{0}", lacking.take(3).joinToString(words.listSeparator, transform = words::ingredientName))
        }, Modifier.weight(1f).testTag("party.hint").semantics { liveRegion = LiveRegionMode.Polite }, style = LocalInkType.current.body(15f).upTo(SMALL_WORDS), color = LocalInk.current.inkSoft, maxLines = 2, overflow = TextOverflow.Ellipsis)
        when {
            // Other drinks would take every order with them.
            filling == null -> if (night.orders.isEmpty()) PartyWord(words.tr("换一组"), "party.shuffle", style = style, onClick = onShuffle)
            filling == NEW -> PartyWord(words.tr("全部"), "party.browse", style = style, onClick = onBrowse)
            night.menu.drinks.size > 1 -> PartyWord(words.tr("拿掉"), "party.drop", style = style, onClick = onDrop)
        }
        if (filling != null) PartyWord(words.tr("算了"), "party.cancel", style = style, onClick = onCancel)
    }
}

@Composable private fun Tonight(menu: DrinkMenu, onPlace: (String) -> Unit) {
    val words = LocalWords.current
    val view = LocalView.current
    LazyRow(Modifier.fillMaxWidth(), contentPadding = PaddingValues(horizontal = 13.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        items(menu.drinks, key = { it.id }) { drink ->
            Cup(menu.drinkName(drink, words), "party.cup.${drink.snapshot.recipe.id}", Modifier.animateItem(), onClick = { view.felt(); onPlace(drink.id) }) { FolioDrink(drink.snapshot.recipe, it, small = true) }
        }
        if (menu.drinks.size < PartyPick.MOST) item(key = NEW) {
            Cup(words.tr("加一杯"), "party.add", Modifier.animateItem(), onClick = { onPlace(NEW) }) { at ->
                Box(at, contentAlignment = Alignment.Center) { Icon(Icons.Outlined.Add, null, Modifier.size(26.dp), tint = LocalInk.current.ink) }
            }
        }
    }
}

/** Everything that could stand there instead: what can be made now, then what is one thing short. */
@Composable private fun Offered(menu: DrinkMenu, candidates: List<PartyPick.Candidate>, take: (Recipe) -> Unit) {
    val words = LocalWords.current
    val view = LocalView.current
    val offered = remember(menu.drinks, candidates) { menu.drinks.map { it.snapshot.recipe.cocktailID }.toSet().let { here -> candidates.filter { it.recipe.cocktailID !in here } } }
    LazyRow(Modifier.fillMaxWidth(), contentPadding = PaddingValues(horizontal = 13.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        items(offered, key = { it.recipe.id }) { candidate ->
            val short = candidate.missing?.let { words.tr("还差{0}", words.ingredientName(it)) }
            Cup(words.recipeName(candidate.recipe), "party.swap.${candidate.recipe.id}", short = short, onClick = { view.felt(); take(candidate.recipe) }) { FolioDrink(candidate.recipe, it, small = true) }
        }
    }
}

/** A small glass and its name. `short` is what it still needs, said in place of the name. */
@Composable private fun Cup(name: String, id: String, modifier: Modifier = Modifier, short: String? = null, onClick: () -> Unit, glass: @Composable (Modifier) -> Unit) {
    val ink = LocalInk.current
    val style = LocalInkType.current.body(13f).upTo(SMALL_WORDS).copy(color = if (short == null) ink.ink else ink.inkSoft, textAlign = TextAlign.Center)
    Column(modifier.width(80.dp).testTag(id).clickable(role = Role.Button, onClick = onClick).padding(vertical = 4.dp, horizontal = 2.dp)
        .clearAndSetSemantics { contentDescription = name; short?.let { stateDescription = it } }, horizontalAlignment = Alignment.CenterHorizontally) {
        glass(Modifier.size(58.dp, 68.dp).alpha(if (short == null) 1f else .4f))
        BasicText(short ?: name, Modifier.padding(top = 4.dp).height(22.dp).wrapContentHeight(), style = style, maxLines = 1, overflow = TextOverflow.Ellipsis,
            autoSize = TextAutoSize.StepBased(minFontSize = style.fontSize * .55f, maxFontSize = style.fontSize, stepSize = .5.sp))
    }
}

/** How the menu is painted. Every style can be tried; Plus is only asked for when it goes into a friend's hands. */
@Composable private fun Styles(chosen: MenuPosterStyle, hasPlus: Boolean, choose: (MenuPosterStyle) -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    val view = LocalView.current
    // The one it has stays in the row, even if this phone cannot paint it.
    val styles = remember(chosen) { MenuPosterStyle.paintings.filter { it in PaintedStyles || it == chosen } }
    val row = rememberLazyListState((styles.indexOf(chosen) - 1).coerceAtLeast(0))
    LazyRow(Modifier.fillMaxWidth().padding(top = 4.dp), row, contentPadding = PaddingValues(horizontal = 11.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        items(styles, key = { it.name }) { style ->
            val here = style == chosen
            Box(Modifier.testTag("party.style.${style.name}").semantics { selected = here }.clickable(role = Role.RadioButton) { if (!here) { view.felt(); choose(style) } }
                .heightIn(min = 48.dp).padding(horizontal = 10.dp), contentAlignment = Alignment.Center) {
                Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(words.tr(style.sourceName), style = type.item(17f).upTo(SMALL_WORDS), color = if (here) ink.ink else ink.inkSoft)
                    if (!hasPlus && style in PlusAccess.paintings) Text("Plus", style = type.caption(12f).upTo(SMALL_WORDS), color = ink.accent)
                }
                if (here) PaintStroke(vermilion, 57, Modifier.matchParentSize().wrapContentHeight(Alignment.Bottom).padding(bottom = 4.dp).height(6.dp))
            }
        }
    }
}
private val vermilion = Pigment.of("#AE4028")
