package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.animation.Crossfade
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.*
import com.ziweiliu.xiaojiudan.ui.art.DrinkArtwork
import com.ziweiliu.xiaojiudan.ui.ink.*

internal val LocalWatercolor = staticCompositionLocalOf { false }

@Composable internal fun FolioDrink(recipe: Recipe, modifier: Modifier, watercolor: Boolean = LocalWatercolor.current, small: Boolean = false) {
    if (!watercolor && CoastPrint.supports(recipe)) PrintedGlass(rememberPrint(recipe, small), modifier)
    else DrinkArtwork(recipe, modifier, watercolor = watercolor)
}

@Composable internal fun PrintedGlass(plate: ImageBitmap?, modifier: Modifier, finish: Modifier = Modifier) {
    val ink = LocalInk.current
    Box(modifier, contentAlignment = Alignment.Center) {
        if (ink.night) Box(Modifier.fillMaxHeight().aspectRatio(1f).drawBehind {
            drawCircle(androidx.compose.ui.graphics.Brush.radialGradient(
                listOf(cream.copy(alpha = .8f), cream.copy(alpha = .38f), cream.copy(alpha = 0f))))
        })
        if (plate != null) Image(plate, null, Modifier.fillMaxSize().scale(1.12f).then(finish))
    }
}

@Composable internal fun HouseCover(
    drink: DrinkSummary, label: String, landscape: Boolean, favorite: Boolean, hasFilm: Boolean,
    swap: (() -> Unit)?, open: () -> Unit, watch: () -> Unit, mix: () -> Unit, like: () -> Unit, album: () -> Unit,
) {
    val recipe = drink.recipe
    val tried = triedRecipe(recipe)
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    val height = with(LocalDensity.current) { LocalWindowInfo.current.containerSize.height.toDp() }
    val compact = height < 651.dp
    val artHeight = when {
        landscape -> (height - 192.dp).coerceIn(129.dp, 214.dp)
        compact -> (height - 444.dp).coerceIn(125.dp, 187.dp)
        height < 750.dp -> 202.dp
        else -> 251.dp
    }
    val actions = @Composable {
        val showSymbols = words.isChinese || !compact && LocalDensity.current.fontScale < 1.25f
        Row(Modifier.fillMaxWidth().padding(top = if (compact) 6.dp else 13.dp).height(IntrinsicSize.Min),
            horizontalArrangement = Arrangement.spacedBy(11.dp), verticalAlignment = Alignment.CenterVertically) {
            InkButton(words.tr(if (hasFilm) "看调酒" else "看配方"), if (hasFilm) watch else open,
                Modifier.weight(1f).fillMaxHeight().testTag("home.watch"),
                InkButtonKind.Secondary, icon = if (!showSymbols) null else if (hasFilm) Icons.Outlined.PlayArrow else Icons.Outlined.Book)
            InkButton(words.tr("去试调"), mix, Modifier.weight(1f).fillMaxHeight().testTag("home.mix"),
                icon = if (!showSymbols) null else if (tried) Icons.Outlined.Verified else Icons.Outlined.WineBar)
        }
    }
    val titleAndArt = @Composable {
        Column(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = words.tr("看配方"), onClick = open)
            .testTag("home.drink"), horizontalAlignment = Alignment.CenterHorizontally) {
            Row(Modifier.testTag("home.album")
                .clickable(role = Role.Button, onClickLabel = words.tr("翻画册"), onClick = album)
                .heightIn(min = 44.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("✳  " + label + "  ·  " + drink.strength.compact, color = ink.accent, style = type.caption(14f),
                    maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1.28f, false))
                Box(Modifier.padding(horizontal = 10.dp).height(14.dp).width(1.dp).background(ink.inkFaint))
                Icon(Icons.AutoMirrored.Outlined.MenuBook, null, tint = ink.ink, modifier = Modifier.size(18.dp))
                Text(words.tr("翻画册"), color = ink.ink, style = type.item(15f), maxLines = 2, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, false).padding(start = 5.dp))
            }
            Crossfade(recipe, label = "featured") { selected ->
                val title = words.recipeName(selected)
                val english = selected.nameEn
                Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                    if (english.isNotBlank() && (words.language in InkType.latinLanguages || !english.equals(title, true))) {
                        Text(english, style = type.numeral(if (compact) 38f else if (english.length <= 13) 53f else 41f),
                            color = ink.ink, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                    if (!english.equals(title, true) || words.language !in InkType.latinLanguages) {
                        Text(title, style = type.title(if (english.isBlank()) 32f else 22f), color = ink.ink,
                            textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                    if (!landscape) FolioDrink(selected, Modifier.fillMaxWidth().height(artHeight))
                    if (!compact) Text(words.recipeContent(selected, selected.tagline), style = type.body(15.5f),
                        color = ink.inkSoft, modifier = Modifier.padding(horizontal = 7.dp),
                        textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
    val art = @Composable { modifier: Modifier ->
        Box(modifier) {
            if (landscape) Crossfade(recipe, label = "plate") { selected ->
                FolioDrink(selected, Modifier.fillMaxWidth().height(artHeight).padding(end = 40.dp)
                    .clickable(role = Role.Button, onClickLabel = words.tr("看配方"), onClick = open))
            } else titleAndArt()
            Column(Modifier.align(Alignment.CenterEnd)) {
                IconButton(onClick = like) {
                    Icon(if (favorite) Icons.Filled.Favorite else Icons.Outlined.FavoriteBorder,
                        words.tr(if (favorite) "取消收藏" else "收藏"), tint = if (favorite) ink.accent else ink.ink)
                }
                if (swap != null) IconButton(onClick = swap) {
                    Icon(Icons.Outlined.Autorenew, words.tr("换一杯"), tint = ink.ink)
                }
            }
        }
    }
    Column(Modifier.fillMaxWidth().padding(top = if (landscape) 0.dp else 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally) {
        HandRule(seed = 7)
        HandRule(Modifier.padding(top = 3.dp), seed = 8)
        if (landscape) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                art(Modifier.weight(.76f))
                Column(Modifier.weight(1f).padding(start = 10.dp)) { titleAndArt(); actions() }
            }
        } else {
            art(Modifier.fillMaxWidth())
            actions()
        }
    }
}

@Composable internal fun HouseMenus(state: AppState, open: (String) -> Unit, all: () -> Unit) {
    val words = LocalWords.current
    val type = LocalInkType.current
    val ink = LocalInk.current
    val chosen = remember(state.drinkMenus, words) {
        state.drinkMenus.asSequence().map { displayedMenu(MenuDocument.decode(it).menu, it, words) }
            .filter { !it.isArchived && it.drinks.isNotEmpty() }.take(6).toList()
    }
    if (chosen.isEmpty()) return
    MenuSectionHeader(words.tr("今晚的酒单"), "A little gathering", Modifier.padding(horizontal = 22.dp).padding(top = 16.dp, bottom = 9.dp),
        trailing = { IconButton(onClick = all) { Icon(Icons.AutoMirrored.Outlined.ArrowForward, words.tr("酒单"), tint = ink.ink) } })
    LazyRow(contentPadding = PaddingValues(horizontal = 22.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        itemsIndexed(chosen, key = { _, menu -> menu.id }) { index, menu ->
            Column(Modifier.width(223.dp).handFrame(32L + index, ink.inkFaint)
                .clickable(role = Role.Button) { open(menu.id) }.padding(7.dp)) {
                CoastImage(menu.coverArt, Modifier.fillMaxWidth().height(105.dp), ContentScale.Crop)
                Text(menu.displayTitle(words), style = type.headline(18f), color = ink.ink, modifier = Modifier.padding(horizontal = 5.dp, vertical = 6.dp),
                    maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}
