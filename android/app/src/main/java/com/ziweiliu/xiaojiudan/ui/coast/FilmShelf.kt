package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.Ingredient
import com.ziweiliu.xiaojiudan.ui.art.BottleArtwork
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingPlayback
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard
import com.ziweiliu.xiaojiudan.ui.ink.*

/** The labels double as a chapter index. One tap revisits an ingredient without restarting the film. */
@Composable internal fun FilmShelf(
    board: MixingStoryboard, current: Int, playback: MixingPlayback, motion: Boolean,
    ingredient: (String) -> Ingredient?,
) {
    val entries = remember(board) {
        board.beats.mapIndexedNotNull { i, beat ->
            (beat.action.ingredient ?: beat.consumedIngredient)?.let { i to it }
        }.distinctBy { it.second }
    }
    if (entries.isEmpty()) return
    val ink = LocalInk.current
    val type = LocalInkType.current
    val active = board.beats[current].action.ingredient ?: board.beats[current].consumedIngredient
    LazyRow(Modifier.fillMaxWidth(), contentPadding = PaddingValues(horizontal = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally)) {
        items(entries, key = { it.second }) { (beat, index) ->
            val item = board.ingredients[index]
            val illustration = CoastArt.objectArt(if (item.identity == "mint") "mintLeaves" else item.identity)
            val on = active == index
            Column(Modifier.width(93.dp).semantics { selected = on }
                .testTag("mixing.source.$index").clickable(role = Role.Button) {
                    playback.seek(if (motion) board.start(beat) else board.start(beat + 1) - .001, System.nanoTime())
                }.padding(vertical = 3.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.size(43.dp), contentAlignment = Alignment.BottomCenter) {
                    if (illustration != null) CoastImage(illustration, Modifier.fillMaxSize(), sample = 2)
                    else ingredient(item.identity)?.let { BottleArtwork(it, Modifier.fillMaxSize()) }
                }
                HandRule(Modifier.fillMaxWidth(), seed = 723L + index,
                    color = if (on) ink.accent else ink.inkFaint.copy(alpha = .59f))
                Text(item.name, style = type.caption(13f), color = if (on) ink.accent else ink.ink,
                    maxLines = 1, textAlign = TextAlign.Center, overflow = TextOverflow.Ellipsis)
                Text(item.measure, style = type.caption(12f), color = if (on) ink.accent else ink.inkSoft,
                    maxLines = 1, textAlign = TextAlign.Center, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}
