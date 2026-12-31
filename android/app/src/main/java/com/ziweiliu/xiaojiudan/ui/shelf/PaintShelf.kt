package com.ziweiliu.xiaojiudan.ui.shelf

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.BottleSuggestion
import com.ziweiliu.xiaojiudan.core.Ingredient
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*

/** What is at home and what it makes (iOS `ColourPantry`). `ready` is keyed by `Recipe.colourKey`. */
internal data class ShelfSupply(val owned: Set<String>, val ready: Map<String, Recipe>, val next: BottleSuggestion? = null)

/** A photo of the shelf at home, from the shutter to the last bottle named. */
internal data class ShelfPhoto(
    val id: String, val stage: Stage, val picture: ImageBitmap? = null,
    /** Bottles this picture put on the shelf, then those that already stood there. */
    val fresh: List<Ingredient> = emptyList(), val known: List<Ingredient> = emptyList(),
    val question: Question? = null,
) {
    sealed interface Stage {
        /** What is happening to the picture, in words. */
        data class Reading(val words: String) : Stage
        data class Failed(val words: String, val canRetry: Boolean) : Stage
        data object Found : Stage
    }
    /** A bottle the picture did not settle: what its label said, and the best guess there is. */
    data class Question(val id: String, val label: String, val guess: Ingredient?)
}

/** What the shelf asks the app to do. */
internal class ShelfActions(
    /** Puts one on the shelf, or takes it off. */
    val toggle: (Ingredient) -> Unit = {},
    /** Everyday things that go in together. */
    val stock: (List<String>) -> Unit = {},
    /** Null where there is no camera. */
    val takePhoto: (() -> Unit)? = null,
    val choosePhoto: () -> Unit = {},
    /** A list or a screenshot from another app. */
    val bringList: () -> Unit = {},
    /** Something the paintbox has no pan for. */
    val custom: (String) -> Unit = {},
    val retryPhoto: () -> Unit = {},
    val closePhoto: () -> Unit = {},
    /** An answer to the photo's question: this one, or null for none of them. */
    val answer: (Ingredient?) -> Unit = {},
    /** Looks the unsettled bottle up by hand. */
    val identify: () -> Unit = {},
)

/**
 * 酒架: the one place for what is at home (iOS `PaintShelf`). Every ingredient is a pan of paint, wet when it is there
 * and dry when it is not; nothing is counted, dated or rated. Not to be confused with `ui.paint.PaintShelf`, which holds
 * the printed drinks.
 *
 * Still a sketch. No control leads here until the page is drawn.
 */
@Composable internal fun PaintShelfPage(ingredients: List<Ingredient>, supply: ShelfSupply, suggested: Ingredient?, photo: ShelfPhoto?, actions: ShelfActions,
    close: () -> Unit, modifier: Modifier = Modifier) {
    val words = LocalWords.current
    val type = LocalInkType.current
    LazyColumn(modifier.fillMaxSize(), contentPadding = PaddingValues(24.dp)) {
        item {
            Text(words.tr("酒架"), style = type.display(34f), color = LocalInk.current.ink)
            InkButton(words.tr("好了"), close, kind = InkButtonKind.Quiet)
        }
        items(ingredients, key = { it.id }) { ingredient ->
            InkButton(words.ingredientName(ingredient), { actions.toggle(ingredient) }, kind = if (ingredient.id in supply.owned) InkButtonKind.Primary else InkButtonKind.Quiet)
        }
    }
}
