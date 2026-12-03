package com.ziweiliu.xiaojiudan.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.outlined.Replay
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.Matcher
import com.ziweiliu.xiaojiudan.core.Pantry
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.core.RecipeSnapshot
import com.ziweiliu.xiaojiudan.ui.art.DrinkArtwork
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingFilm
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingPlan
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingSoundToggle
import com.ziweiliu.xiaojiudan.ui.art.mixing.rememberMotionAllowed
import com.ziweiliu.xiaojiudan.ui.art.resolveMixingPlan
import com.ziweiliu.xiaojiudan.ui.ink.InkButton
import com.ziweiliu.xiaojiudan.ui.ink.InkButtonKind
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.ink.LocalInkType
import com.ziweiliu.xiaojiudan.ui.ink.paper
import com.ziweiliu.xiaojiudan.ui.ink.paperFade

/**
 * The authored film for one glass of a snapshot, bound to its current amounts and what stands in for missing
 * ingredients. Null when no bundled score matches what is being made; nothing is generated for other recipes.
 */
internal fun mixingFilm(
    snapshot: RecipeSnapshot, available: Catalog, bundled: Catalog, programs: Map<String, PreparationProgram>,
    translations: Map<String, Map<String, String>>, words: L10n, pantry: Pantry,
): StepFilm? {
    val resolved = resolveMixingPlan(snapshot.recipe, bundled, programs, translations) ?: return null
    val catalog = snapshot.catalog(available)
    val lines = Matcher(catalog).match(snapshot.recipe, pantry).lines
    val plan = MixingPlan.make(resolved, catalog, words, lines) ?: return null
    return StepFilm(plan) { catalog[it] }
}

/** A one-glass preview, deliberately separate from the real preparation clock (iOS `MixingPreviewScreen`). */
@Composable
fun MixingDemoScreen(film: StepFilm?, recipe: Recipe, watercolor: Boolean, onBack: () -> Unit, onFollow: (() -> Unit)? = null) {
    val words = LocalWords.current
    val ink = LocalInk.current
    val type = LocalInkType.current
    Column(Modifier.fillMaxSize().paper(ink)) {
        Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack, modifier = Modifier.testTag("mixing.close")) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, words.tr("返回"), tint = ink.ink) }
            Text(words.recipeName(recipe), Modifier.weight(1f).semantics { heading() }.testTag("mixing.title"), style = type.item(24f), color = ink.ink,
                maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
            if (film != null) MixingSoundToggle() else Box(Modifier.size(48.dp))
        }
        if (film == null) {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(20.dp)) {
                DrinkArtwork(recipe, Modifier.fillMaxWidth().height(300.dp), watercolor = watercolor)
                Text(words.tr("这份配方暂时没有对应的制作演示。"), style = type.body(17f), color = ink.ink)
                Text(words.tr("请按照配方步骤调配。"), style = type.body(15f), color = ink.inkSoft)
            }
            return@Column
        }
        var finished by remember(film) { mutableStateOf(false) }
        var replays by rememberSaveable { mutableIntStateOf(0) }
        val motion = rememberMotionAllowed()
        BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
            val viewport = maxHeight
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
                MixingFilm(film.plan, watercolor, film.ingredient, Modifier.widthIn(max = 1100.dp).heightIn(min = viewport).padding(bottom = 16.dp),
                    replayRequest = replays, completionChanged = { finished = it })
            }
        }
        Column(Modifier.fillMaxWidth().paperFade(ink, 12f).padding(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (motion) {
                // Reserve the replay slot while playing so completion never moves the film or slider.
                Box(Modifier.alpha(if (finished) 1f else 0f)) {
                    InkButton(words.tr("再看一遍"), { replays++ }, Modifier.testTag("mixing.replay"), kind = InkButtonKind.Quiet,
                        icon = Icons.Outlined.Replay, enabled = finished)
                }
            }
            onFollow?.let { follow ->
                InkButton(words.tr("跟着调"), follow, Modifier.widthIn(max = 600.dp).fillMaxWidth().testTag(if (finished) "mixing.finished-follow" else "mixing.follow"),
                    icon = Icons.AutoMirrored.Outlined.ArrowForward, iconTrailing = true)
            }
        }
    }
}
