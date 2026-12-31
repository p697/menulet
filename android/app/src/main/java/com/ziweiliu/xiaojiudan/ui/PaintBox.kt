package com.ziweiliu.xiaojiudan.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.*
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.coast.coastBitmap
import com.ziweiliu.xiaojiudan.ui.ink.*
import com.ziweiliu.xiaojiudan.ui.paint.color
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The two impressions of an ingredient are on a single plate, dry on the left, wet on the right. */
@Composable internal fun PaintPan(ingredient: Ingredient, wet: Boolean, modifier: Modifier) {
    val image = coastBitmap(if (ingredient.isCustom) null else "Coast/pans/" + ingredient.id + ".webp")
    val wash by animateFloatAsState(if (wet) 1f else 0f, label = "wet pigment")
    val tint = remember(ingredient.color) { Pigment.of(ingredient.color).color }
    Canvas(modifier) {
        val w = minOf(size.width, size.height * 174 / 162).toInt()
        val h = w * 162 / 174
        if (w <= 0 || h <= 0) return@Canvas
        if (image == null) {
            drawCircle(tint, size.minDimension * .42f, alpha = wash)
            drawCircle(Color(0x8068695B), size.minDimension * .42f, style = Stroke(1.dp.toPx()))
        } else {
            val half = image.width / 2
            fun print(x: Int, opacity: Float) {
                if (opacity > 0) drawImage(image, IntOffset(x, 0), IntSize(half, image.height),
                    IntOffset((size.width.toInt() - w) / 2, (size.height.toInt() - h) / 2), IntSize(w, h), opacity)
            }
            print(0, 1 - wash)
            print(half, wash)
        }
    }
}

/** A tap may undo an ordinary check, but never erase an annotated or branded bottle. */
internal fun AppState.togglePaint(id: String): AppState {
    if (id in Catalog.stapleIDs) return this
    val matches = cabinet.filter { it.ingredient == id }
    if (matches.isEmpty()) return copy(cabinet = cabinet + CabinetItem(id))
    val plain = matches.singleOrNull() ?: return this
    if (plain.name != null || plain.brand != null || plain.isRunningLow) return this
    return copy(cabinet = cabinet - plain)
}

/** Puts these on the shelf beside what already stands there. */
internal fun AppState.stocking(ids: Collection<String>): AppState {
    val fresh = ids.toSet() - cabinetIngredientIDs - Catalog.stapleIDs
    return if (fresh.isEmpty()) this else copy(cabinet = cabinet + fresh.map { CabinetItem(it) })
}

/** Every ingredient that can have a pan, the ones most drinks ask for first. */
internal fun Catalog.pans(): List<Ingredient> {
    val uses = drinks.flatMap { it.items }.groupingBy { it.ingredient }.eachCount()
    return ingredients.values.filterNot { it.id in Catalog.stapleIDs }
        .sortedWith(compareByDescending<Ingredient> { uses.getOrDefault(it.id, 0) }.thenBy { it.id })
}

/** The one bottle worth buying next, worked out off the page. */
@Composable internal fun rememberNextBottle(catalog: Catalog, state: AppState): BottleSuggestion? {
    val owned = remember(state.cabinet) { state.cabinetIngredientIDs }
    // The last advice stands until the next is worked out, so nothing under it moves.
    return produceState<BottleSuggestion?>(null, catalog, owned, state.settings.showNonAlcoholic) {
        value = withContext(Dispatchers.Default) {
            NextBottleAdvisor(catalog).suggestions(Pantry(owned), limit = 3, includesNonAlcoholic = state.settings.showNonAlcoholic)
                .firstOrNull { it.unlocks.isNotEmpty() && it.ingredient !in owned }
        }
    }.value?.takeIf { it.ingredient !in owned }
}

@Composable internal fun rememberPaintToggle(state: AppState, model: MenuletViewModel, catalog: Catalog, onRecipe: (String) -> Unit): (String) -> Unit {
    var inspect by remember { mutableStateOf<Ingredient?>(null) }
    var edit by remember { mutableStateOf<CustomIngredientRecord?>(null) }
    inspect?.let { bottle ->
        CabinetIngredientDetail(bottle, catalog, state, model, onDismiss = { inspect = null }, onRecipe = onRecipe,
            onEditCustom = { edit = state.customIngredients.firstOrNull { it.id == bottle.id }; inspect = null })
    }
    edit?.let { record ->
        CabinetCustomIngredientEditor(catalog, state, model, record, onDismiss = { edit = null }, onDeleted = { edit = null })
    }
    return { id ->
        if (state.togglePaint(id) === state) inspect = catalog[id]
        else model.change { update { it.togglePaint(id) } }
    }
}
