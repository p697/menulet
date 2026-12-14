@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.SystemClock
import android.view.HapticFeedbackConstants
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.VolumeUp
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.ArrowForward
import androidx.compose.material.icons.automirrored.outlined.VolumeOff
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

@Serializable private data class FollowProgress(val snapshot: RecipeSnapshot, val page: Int, val additions: List<FollowTasteAddition> = emptyList(),
    val verdict: String? = null, val clock: FollowClock? = null, val sound: Boolean = true)

/** Completion hands the actual historical snapshot to logging; it never writes the journal or changes stock. */
@Composable fun FollowWorkspace(snapshot: RecipeSnapshot, state: AppState, catalog: Catalog, onBack: () -> Unit,
    onFinish: (RecipeSnapshot, RecipeSnapshot?) -> Unit, onDemonstration: ((RecipeSnapshot) -> Unit)? = null, canDemonstrate: (RecipeSnapshot) -> Boolean = { true },
    initialStep: Int = 0, onPrepare: ((RecipeSnapshot) -> Unit)? = null, program: PreparationProgram? = null, film: (RecipeSnapshot) -> StepFilm? = { null }) {
    val words = LocalWords.current
    val initialPlan = remember(snapshot, catalog, words, program) { FollowPlan(snapshot, catalog, followPantry(snapshot, state), words, program) }
    val saved = rememberFollowSavedState("follow-${snapshot.recipe.id}", FollowProgress.serializer()) {
        FollowProgress(snapshot, initialPlan.pages.indexOfFirst { it.kind == FollowPage.Kind.step && it.step == initialStep }.coerceAtLeast(0))
    }
    val progress = saved.value
    val plan = remember(progress.snapshot, catalog, state.cabinetIngredientIDs, words, program) { FollowPlan(progress.snapshot, catalog, followPantry(progress.snapshot, state), words, program) }
    val pager = rememberPagerState(initialPage = progress.page.coerceIn(0, plan.pages.lastIndex), pageCount = { plan.pages.size })
    val page = plan.pages[pager.currentPage]
    val scope = rememberCoroutineScope()
    var confirmingClose by rememberSaveable { mutableStateOf(false) }
    val context = LocalContext.current
    val view = LocalView.current
    val focus = remember { FocusRequester() }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var foreground by remember { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    var now by remember { mutableLongStateOf(SystemClock.elapsedRealtime()) }
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val chime = remember(context) { FollowChime(context) }
    DisposableEffect(view, lifecycle) {
        val previous = view.keepScreenOn; view.keepScreenOn = true
        val observer = LifecycleEventObserver { _, _ -> foreground = lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) }
        lifecycle.addObserver(observer)
        onDispose { view.keepScreenOn = previous; lifecycle.removeObserver(observer); chime.close() }
    }
    fun close() {
        if (page.kind in setOf(FollowPage.Kind.step, FollowPage.Kind.taste)) confirmingClose = true
        else { saved.finish(); onBack() }
    }
    fun go(target: Int) { scope.launch { pager.animateScrollToPage(target.coerceIn(0, plan.pages.lastIndex)) } }
    fun finish() {
        val additions = saved.value.additions.map { it.remedy() }
        val made = FollowSnapshots.tasted(saved.value.snapshot, additions, catalog)
        saved.finish(); onFinish(made, saved.value.snapshot.takeIf { additions.isNotEmpty() })
    }
    fun startClock(step: Int, seconds: Int) {
        now = SystemClock.elapsedRealtime()
        saved.update(saved.value.copy(clock = FollowClock.start(step, seconds, now)))
    }
    fun primary() { if (page.kind == FollowPage.Kind.done) finish() else if (plan.steps.isEmpty()) close() else go(pager.currentPage + 1) }
    BackHandler { close() }
    LaunchedEffect(Unit) { focus.requestFocus() }
    LaunchedEffect(pager.currentPage) {
        val current = plan.pages[pager.currentPage]
        val clock = saved.value.clock?.takeUnless { it.rang && !(current.kind == FollowPage.Kind.step && current.step == it.step) && !(current.kind == FollowPage.Kind.taste && it.step == -1) }
        saved.update(saved.value.copy(page = pager.currentPage, clock = clock))
        view.performHapticFeedback(if (current.kind == FollowPage.Kind.done) HapticFeedbackConstants.LONG_PRESS else HapticFeedbackConstants.CLOCK_TICK)
        @Suppress("DEPRECATION")
        view.announceForAccessibility(when (current.kind) {
            FollowPage.Kind.prep -> words.tr("备料：先把这些备齐")
            FollowPage.Kind.step -> words.tr("第 {0} 步，共 {1} 步", current.step + 1, plan.steps.size) + "。" + plan.steps[current.step].text
            FollowPage.Kind.taste -> words.tr("尝一口")
            FollowPage.Kind.done -> words.tr("{0}，调成了", words.recipeName(progress.snapshot.recipe))
        })
    }
    LaunchedEffect(progress.clock?.deadlineMillis, foreground) {
        val clock = saved.value.clock ?: return@LaunchedEffect
        if (!foreground || clock.rang) return@LaunchedEffect
        while (true) {
            now = SystemClock.elapsedRealtime()
            if (clock.remainingSeconds(now) == 0) break
            delay(100)
        }
        if (saved.value.clock?.deadlineMillis == clock.deadlineMillis && saved.value.clock?.rang == false) {
            saved.update(saved.value.copy(clock = clock.copy(rang = true)))
            if (saved.value.sound) chime.play()
            view.performHapticFeedback(if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.LONG_PRESS)
            @Suppress("DEPRECATION")
            view.announceForAccessibility(if (clock.step >= 0) words.tr("第 {0} 步的计时到了", clock.step + 1) else followText(words, "时间到"))
        }
    }
    val ink = LocalInk.current
    val type = LocalInkType.current
    val watercolor = state.settings.artStyle == "watercolor"
    // The film follows what is actually being made: one glass, nothing added after tasting.
    val stepFilm = remember(progress.snapshot, progress.additions.isEmpty()) {
        if (progress.snapshot.servings == 1 && progress.additions.isEmpty()) film(progress.snapshot) else null
    }
    Column(Modifier.fillMaxSize().focusRequester(focus).onPreviewKeyEvent { event ->
        if (event.type != KeyEventType.KeyUp) false else when (event.key) {
            Key.DirectionLeft -> { go(pager.currentPage + if (rtl) 1 else -1); true }
            Key.DirectionRight -> { go(pager.currentPage + if (rtl) -1 else 1); true }
            Key.Enter, Key.Spacebar -> { primary(); true }
            else -> false
        }
    }.focusable()) {
        Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = ::close) { Icon(Icons.Outlined.Close, tr("结束"), tint = ink.ink) }
            InkProgress(pager.currentPage.toFloat() / plan.pages.lastIndex.coerceAtLeast(1), Modifier.weight(1f).padding(horizontal = 8.dp))
            if (onDemonstration != null && progress.snapshot.servings == 1 && progress.additions.isEmpty() && canDemonstrate(progress.snapshot) && page.kind != FollowPage.Kind.done)
                InkButton(words.tr("完整演示"), { onDemonstration(progress.snapshot) }, kind = InkButtonKind.Quiet, icon = Icons.Outlined.PlayCircleOutline)
            IconButton(onClick = { saved.update(saved.value.copy(sound = !saved.value.sound)) }) {
                Icon(if (progress.sound) Icons.AutoMirrored.Outlined.VolumeUp else Icons.AutoMirrored.Outlined.VolumeOff, followText(words, if (progress.sound) "关闭声音" else "开启声音"), tint = ink.ink)
            }
        }
        val clock = progress.clock
        if (clock != null && (clock.step < 0 || page.kind != FollowPage.Kind.step || clock.step != page.step)) Row(Modifier.padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            InkButton(if (clock.rang) followText(words, "时间到") else followText(words, "还剩 {0} 秒", clock.remainingSeconds(now)), {
                val target = plan.pages.indexOfFirst { if (clock.step == -1) it.kind == FollowPage.Kind.taste else it.kind == FollowPage.Kind.step && it.step == clock.step }
                if (target >= 0) go(target)
            }, kind = InkButtonKind.Quiet, icon = Icons.Outlined.Timer)
            RingIconButton(tr("结束"), Icons.Outlined.Close, { saved.update(saved.value.copy(clock = null)) })
        }
        HorizontalPager(pager, Modifier.weight(1f), key = { plan.pages[it].kind.name + plan.pages[it].step }) { index ->
            val shown = plan.pages[index]
            when (shown.kind) {
                FollowPage.Kind.prep -> FollowReadinessPage(plan, onPrepare?.let { callback ->
                    // Changing the recipe starts a new guide. An old suggestion must not alter the new measures.
                    { saved.finish(); callback(saved.value.snapshot) }
                }, watercolor)
                FollowPage.Kind.step -> FollowStepPage(plan, shown.step, progress.clock, now, watercolor, stepFilm, active = index == pager.currentPage && foreground,
                    startTimer = { seconds -> startClock(shown.step, seconds) }, stopTimer = { saved.update(saved.value.copy(clock = null)) })
                FollowPage.Kind.taste -> plan.taste?.let { taste -> FollowTastePage(taste, plan, progress.additions, progress.verdict,
                    choose = { saved.update(saved.value.copy(verdict = it?.name)) }, apply = { remedy ->
                        val current = saved.value
                        if (remedy is TasteFix.Remedy.Add) {
                            val added = taste.confirm(current.additions, current.verdict, remedy)
                            if (added !== current.additions) saved.update(current.copy(additions = added, verdict = null))
                        } else if (remedy is TasteFix.Remedy.MixLonger && current.clock?.rang != false) {
                            startClock(-1, remedy.seconds)
                        }
                    }, undo = { ingredient ->
                        val current = saved.value
                        val remaining = taste.undo(current.additions, ingredient)
                        if (remaining !== current.additions) saved.update(current.copy(additions = remaining))
                    }, timing = clock != null && !clock.rang) }
                FollowPage.Kind.done -> FollowDonePage(FollowSnapshots.tasted(progress.snapshot, progress.additions.map { it.remedy() }, catalog),
                    catalog, watercolor, active = index == pager.settledPage && foreground, additions = progress.additions)
            }
        }
        Column(Modifier.fillMaxWidth().paperFade(ink).navigationBarsPadding().padding(start = 24.dp, end = 24.dp, top = 10.dp, bottom = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (saved.failed) Text(if (saved.restorationFailed) followTr("未能恢复上次进度，原记录已保留。当前从头开始。") else tr("这次没能保存，请重试。刚才填写的内容还在。"),
                style = type.caption(13f), color = ink.accent)
            val done = page.kind == FollowPage.Kind.done
            val primaryText = when { plan.steps.isEmpty() -> words.tr("再看看配方"); done -> if (progress.snapshot.servings > 1) words.tr("记下这 {0} 杯", progress.snapshot.servings) else words.tr("记一杯")
                page.kind == FollowPage.Kind.prep -> words.tr("开始调"); plan.pages.getOrNull(pager.currentPage + 1)?.kind == FollowPage.Kind.done -> words.tr("调好了"); else -> words.tr("下一步") }
            val primaryIcon = when { done -> Icons.Outlined.EditNote; plan.pages.getOrNull(pager.currentPage + 1)?.kind == FollowPage.Kind.done -> Icons.Outlined.Check; else -> Icons.AutoMirrored.Outlined.ArrowForward }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                // Finished: back to the recipe rather than one step back, as on iOS.
                if (done) InkButton(words.tr("再看看配方"), { saved.finish(); onBack() }, Modifier.weight(1f).testTag("follow-previous"), InkButtonKind.Secondary)
                else if (pager.currentPage > 0) InkButton(tr("上一步"), { go(pager.currentPage - 1) }, Modifier.weight(1f).testTag("follow-previous"), InkButtonKind.Secondary,
                    Icons.AutoMirrored.Outlined.ArrowBack)
                InkButton(primaryText, ::primary, Modifier.weight(1f).testTag("follow-primary"), icon = primaryIcon,
                    iconTrailing = primaryIcon == Icons.AutoMirrored.Outlined.ArrowForward)
            }
        }
    }
    if (confirmingClose) AlertDialog(onDismissRequest = { confirmingClose = false }, title = { Text(followTr("先结束这次调酒？")) }, confirmButton = { TextButton(onClick = { saved.finish(); onBack() }) { Text(tr("结束")) } }, dismissButton = { TextButton(onClick = { confirmingClose = false }) { Text(tr("取消")) } })
}

/** Explicit replacements are ingredients the user has chosen to make with, even before adding them to the cabinet. */
internal fun followPantry(snapshot: RecipeSnapshot, state: AppState): Pantry {
    val original = (snapshot.baseline?.recipe ?: snapshot.recipe).items.map { it.ingredient }.toSet()
    return Pantry(state.cabinetIngredientIDs + (snapshot.recipe.items.map { it.ingredient }.toSet() - original))
}

private class FollowChime(private val context: android.content.Context) {
    private var player: MediaPlayer? = null
    fun play() {
        if (context.getSystemService(AudioManager::class.java).ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        close()
        runCatching {
            val media = MediaPlayer(); player = media
            media.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            context.assets.openFd("Sounds/timer-done.wav").use { media.setDataSource(it.fileDescriptor, it.startOffset, it.length) }
            media.setOnCompletionListener { if (player === it) player = null; it.release() }
            media.setOnErrorListener { failed, _, _ -> if (player === failed) player = null; failed.release(); true }
            media.prepare(); media.start()
        }.onFailure { close() }
    }
    fun close() { player?.release(); player = null }
}
