@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState

@Composable internal fun RecipePickerSheet(catalog: Catalog, state: AppState, onDismiss: () -> Unit, allowsNone: Boolean = true, onPick: (Recipe?) -> Unit) {
    val words = LocalWords.current
    var query by rememberSaveable { mutableStateOf("") }
    var personal by rememberSaveable { mutableStateOf(false) }
    val search = remember(catalog, words) { RecipeSearch(catalog, words) }
    val candidates = remember(catalog, personal, state.preferredVersions) {
        if (personal) catalog.recipes.filter { it.isPersonal }
        else catalog.drinks.map { catalog.preferredRecipe(it.cocktailID, state.preferredVersions.associate { it.cocktail to it.recipe }) ?: it }
    }
    val found = remember(query, search, candidates) { search.search(query, candidates).recipes }
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxHeight(.92f)) {
            Text(tr("选一杯"), Modifier.padding(24.dp), style = MaterialTheme.typography.headlineMedium)
            OutlinedTextField(query, { query = it.take(500) }, Modifier.fillMaxWidth().padding(horizontal = 24.dp), leadingIcon = { Icon(Icons.Outlined.Search, null) }, placeholder = { Text(tr("搜酒名、材料或风味")) }, singleLine = true)
            Row(Modifier.padding(horizontal = 24.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilterChip(!personal, { personal = false }, label = { Text(tr("全部")) })
                FilterChip(personal, { personal = true }, label = { Text(tr("我的版本")) })
            }
            if (allowsNone) TextButton(onClick = { onPick(null) }, modifier = Modifier.padding(horizontal = 24.dp)) { Text(tr("不选配方")) }
            LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(bottom = 24.dp)) {
                if (found.isEmpty()) item { EmptyMessage(tr("没有找到"), tr("试试其他酒名或材料。")) }
                items(found, key = { it.id }) { recipe -> RecipeRow(recipe) { onPick(recipe) } }
            }
        }
    }
}
