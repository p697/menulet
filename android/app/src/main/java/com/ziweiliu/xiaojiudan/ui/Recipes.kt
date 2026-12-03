@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class, androidx.compose.foundation.layout.ExperimentalLayoutApi::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.LocalContext
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.art.DrinkArtwork
import java.util.Locale

@Composable fun PageBar(title: String, onBack: () -> Unit, actions: @Composable RowScope.() -> Unit = {}) {
    TopAppBar(title = { Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis) }, navigationIcon = {
        IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, tr("返回")) }
    }, actions = actions, windowInsets = WindowInsets(0, 0, 0, 0))
}

@Composable fun SectionHeading(title: String, subtitle: String? = null, modifier: Modifier = Modifier) {
    Column(modifier.padding(top = 20.dp, bottom = 12.dp)) {
        Text(title, style = MaterialTheme.typography.headlineMedium)
        subtitle?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant) }
    }
}

@Composable fun EmptyMessage(title: String, text: String, action: (@Composable () -> Unit)? = null) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 28.dp, vertical = 48.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(Icons.Outlined.LocalBar, null, Modifier.size(40.dp), tint = MaterialTheme.colorScheme.primary)
        Text(title, style = MaterialTheme.typography.headlineMedium)
        Text(text, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
        action?.invoke()
    }
}

@Composable fun WelcomeScreen(catalog: Catalog, busy: Boolean = false, onContinue: (Boolean) -> Unit) {
    val words = LocalWords.current
    val context = LocalContext.current
    val configuration = androidx.compose.ui.platform.LocalConfiguration.current
    val region = remember(configuration) { com.ziweiliu.xiaojiudan.platform.LanguageController.systemLanguageTags(context).firstOrNull()?.let { Locale.forLanguageTag(it).country } }
    val age = Market.drinkingAge(region)
    Column(Modifier.fillMaxSize().safeDrawingPadding()) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(28.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Spacer(Modifier.height(16.dp))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
                listOf("daiquiri", "mojito", "negroni").forEachIndexed { index, id -> catalog.recipe(id)?.let { DrinkArtwork(it, Modifier.weight(1f).height(if (configuration.fontScale > 1.3f) 130.dp else if (index == 1) 240.dp else 200.dp)) } }
            }
            Text("MENULET", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.primary)
            Text(tr("小酒单"), style = MaterialTheme.typography.displayLarge)
            Text(tr("家里有什么酒\n今晚就调什么"), style = MaterialTheme.typography.headlineLarge, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            Text(listOf(words.count("{0} 多款酒", catalog.drinks.size / 100 * 100), tr("免费开始"), tr("不用订阅"), tr("不用注册")).joinToString(" · "), style = MaterialTheme.typography.bodyMedium, textAlign = androidx.compose.ui.text.style.TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Surface(color = MaterialTheme.colorScheme.surface) {
            Column(Modifier.padding(horizontal = 24.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Button(enabled = !busy, onClick = { onContinue(false) }, modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp)) { Text(age?.let { words.count("我已年满 {0} 岁，进来坐", it) } ?: tr("我已到法定饮酒年龄，进来坐"), textAlign = androidx.compose.ui.text.style.TextAlign.Center) }
                Text(age?.let { words.count("未满 {0} 岁请不要使用小酒单 · 酒后请不要开车", it) } ?: tr("未到法定饮酒年龄请不要使用小酒单 · 酒后请不要开车"), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = androidx.compose.ui.text.style.TextAlign.Center, modifier = Modifier.fillMaxWidth())
            }
        }
    }
}

@Composable fun RecipeRow(recipe: Recipe, match: RecipeMatch? = null, favorite: Boolean = false, onClick: () -> Unit) {
    val words = LocalWords.current
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 20.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        DrinkArtwork(recipe, Modifier.width(66.dp).height(84.dp), watercolor = false)
        Column(Modifier.weight(1f).padding(horizontal = 14.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(words.recipeName(recipe), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            Text(words.recipeContent(recipe, recipe.tagline), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 2, overflow = TextOverflow.Ellipsis)
            match?.let {
                Text(if (it.canMake) tr(if (it.usesSubstitute) "换一样材料也能调" else "现在能调") else words.count("还差 {0} 样", it.missingCount),
                    style = MaterialTheme.typography.labelSmall, color = if (it.canMake) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        if (favorite) Icon(Icons.Outlined.Favorite, tr("已收藏"), Modifier.size(18.dp), tint = MaterialTheme.colorScheme.secondary)
        Icon(Icons.Outlined.ChevronRight, null, Modifier.size(20.dp), tint = MaterialTheme.colorScheme.outline)
    }
}
