package com.ziweiliu.xiaojiudan.ui.coast

import android.content.SharedPreferences
import android.os.SystemClock
import androidx.core.content.edit
import androidx.compose.runtime.*
import androidx.compose.ui.geometry.Offset
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.StorageJson
import kotlinx.serialization.Serializable
import java.util.UUID
import kotlin.math.*

/** A private sketchbook, separate from real recipes. Reset alongside search history; never sends data off device. */
@Serializable internal data class BarDraft(
    val round: BarRound, val undo: List<BarRound> = emptyList(), val served: Boolean = false,
    val name: String = "", val saveID: String = "personal_" + UUID.randomUUID(),
    val invitation: String? = null,
) {
    fun changed(next: BarRound, title: String = "", undoing: Boolean = false) =
        BarDraft(next, if (undoing) undo.dropLast(1) else (undo + round).takeLast(20), name = title)
    val mode get() = round.mode
}

internal enum class BarMode { Guest, Letter, Trial, Free }
private val BarRound.mode get() = when {
    orderID != null -> BarMode.Guest
    letterID != null -> BarMode.Letter
    trialID != null -> BarMode.Trial
    else -> BarMode.Free
}

private val BarRound.table: String?
    get() = orderID?.let { "guest/$it" } ?: letterID?.let { "letter/$it" }

/** Four live mode drafts carry undo. Up to 12 guest orders and 6 letters can each park just
 * their unfinished round. Completed rounds are never parked for a second challenge. */
@Serializable internal data class BarLog(
    val current: BarDraft, val parked: BarDraft? = null, val seals: Map<String, Int> = emptyMap(),
    val reserve: BarDraft? = null, val answered: Set<String> = emptySet(),
    val unfinished: Map<String, BarRound> = emptyMap(),
    val fourth: BarDraft? = null, private val separateTrials: Boolean = false,
    val replies: Map<String, BarCup> = emptyMap(),
) {
    private val tables get() = listOfNotNull(current, parked, reserve, fourth)
    val round get() = current.round
    val undo get() = current.undo
    val served get() = current.served
    val name get() = current.name
    val saveID get() = current.saveID
    fun answeredBy(letter: BarLetter) = copy(answered = answered + letter.id, replies = replies + (letter.id to round.cup))
    /** Keep an unsaved name on this cup through edits. A new table, emptied glass or saved work starts fresh. */
    fun edited(next: BarRound, catalog: Catalog, undoing: Boolean = false): BarLog {
        val sameTable = next.orderID == round.orderID && next.letterID == round.letterID && next.trialID == round.trialID
        val title = name.takeIf { it.isNotBlank() && sameTable && next.cup.hasLiquid && catalog.recipe(saveID) == null }.orEmpty()
        return copy(current = current.changed(next, title, undoing))
    }
    fun draft(mode: BarMode) = tables.firstOrNull { it.mode == mode }
    fun guest(id: String): BarRound? = draft(BarMode.Guest)?.takeIf { !it.served && it.round.orderID == id }?.round
        ?: unfinished["guest/$id"]
    fun letter(id: String): BarRound? = draft(BarMode.Letter)?.takeIf { !it.served && it.round.letterID == id }?.round
        ?: unfinished["letter/$id"]

    fun choose(next: BarDraft, validTables: Set<String>): BarLog {
        val waiting = tables.filter { it.mode != next.mode }.distinctBy { it.mode }
        val existing = draft(next.mode)
        val incoming = next.round.table
        val leaving = existing?.round?.table
        var other = unfinished
        if (leaving != null && leaving != incoming && leaving in validTables && !existing.served) {
            other = other + (leaving to existing.round)
        }
        if (incoming != null && incoming in other) other = other - incoming
        return copy(current = next, parked = waiting.firstOrNull(), reserve = waiting.getOrNull(1),
            fourth = waiting.getOrNull(2), unfinished = other)
    }
    fun persist(prefs: SharedPreferences) {
        prefs.edit { putString("work", StorageJson.format.encodeToString(serializer(), this@BarLog)) }
    }

    // Earlier versions mixed trials and originals in one undo stack. Recover the latest of each
    // once, without resetting a named draft, the current glass, its serving state or any stamps.
    private fun splitLegacyWorkshop(): BarLog {
        val separate = copy(separateTrials = true)
        val mixed = tables.firstOrNull { it.mode == BarMode.Trial || it.mode == BarMode.Free } ?: return separate
        val secondary = if (mixed.mode == BarMode.Free) BarMode.Trial else BarMode.Free
        val prior = mixed.undo.filter { it.mode == secondary }
        if (prior.isEmpty() || draft(secondary) != null) return separate
        val restored = tables.map {
            if (it === mixed) it.copy(undo = it.undo.filter { old -> old.mode == mixed.mode }) else it
        } + BarDraft(prior.last(), prior.dropLast(1))
        return separate.copy(current = restored.first(), parked = restored.getOrNull(1),
            reserve = restored.getOrNull(2), fourth = restored.getOrNull(3))
    }
    companion object {
        private fun raw(prefs: SharedPreferences) = prefs.getString("work", null)?.takeIf { it.length <= 226_000 }

        /** Home needs six flags, never the actual cups. Decode this projection only when displaying the invitation. */
        @Serializable private data class Stamps(val answered: Set<String> = emptySet())
        fun answered(prefs: SharedPreferences): Set<String> = raw(prefs)?.let {
            runCatching { StorageJson.format.decodeFromString<Stamps>(it).answered }.getOrNull()
        }.orEmpty()

        fun load(preferences: SharedPreferences, catalog: Catalog, orders: List<BarOrder>, letters: List<BarLetter>): BarLog {
            val fallback = BarLog(BarDraft(BarRound(cup = BarCup(BarGlass.rocks))), separateTrials = true)
            val data = raw(preferences) ?: return fallback
            val saved = runCatching { StorageJson.format.decodeFromString<BarLog>(data) }.getOrNull() ?: return fallback
            fun valid(round: BarRound) = round.cup.fits() && round.cup.doses.all { catalog[it.id] != null } &&
                (round.orderID == null || round.order(orders) != null) &&
                (round.letterID == null || round.orderID == null && letters.any { it.id == round.letterID })
            fun trim(draft: BarDraft): BarDraft? {
                if (!valid(draft.round)) return null
                val offer = draft.invitation?.takeIf { id ->
                    draft.served && draft.mode == BarMode.Free &&
                        letters.any { it.id == id && it.ready(draft.round.cup, catalog) }
                }
                return draft.copy(undo = draft.undo.takeLast(20).filter(::valid), invitation = offer)
            }
            val seals = saved.seals.filter { (id, count) -> count in 1..7 && orders.any { it.id == id } }
            val answered = saved.answered.filterTo(mutableSetOf()) { id -> letters.any { it.id == id } }
            val older = saved.unfinished.filter { (key, round) ->
                round.trialID == null && key == round.table && valid(round)
            }
            val replies = saved.replies.filter { (id, cup) -> id in answered && cup.fits() && cup.ml >= BarLetter.MIN_ML }
            // A pre-postcard save might still have the last successful served glass. Never infer
            // ingredients for earlier replies for which only the progress stamp survives.
            val prior = saved.draft(BarMode.Letter)?.takeIf { it.served }?.round
            val oldReply = prior?.letterID?.takeIf { id ->
                id in answered && id !in replies && valid(prior) && letters.any { it.id == id && it.ready(prior.cup, catalog) }
            }
            val restored = if (oldReply == null) replies else replies + (oldReply to prior.cup)
            val trimmed = saved.copy(replies = restored, current = trim(saved.current) ?: fallback.current, parked = saved.parked?.let(::trim),
                seals = seals, reserve = saved.reserve?.let(::trim), answered = answered, unfinished = older,
                fourth = saved.fourth?.let(::trim))
            val result = if (trimmed.separateTrials) trimmed else trimmed.splitLegacyWorkshop()
            if (!trimmed.separateTrials || oldReply != null) result.persist(preferences)
            return result
        }
    }
}

internal val BarCup.awaitingPress: Boolean get() = canMuddle && !pressed && !iced

internal val BarCup.fullNote: String get() =
    if (iced) "酒杯已满，试试去冰或换大杯。" else "这只杯子装不下了"

internal enum class FullCupAction(val label: String) { RemoveIce("去冰"), Change("换杯"), Adjust("修改配方") }

internal val BarCup.fullAction: FullCupAction get() = when {
    iced -> FullCupAction.RemoveIce
    glass.emptyML < BarGlass.collins.emptyML -> FullCupAction.Change
    else -> FullCupAction.Adjust
}

internal fun BarSession.resolveFullCup() {
    if (!cup.full || !idle || log.served) return
    when (cup.fullAction) {
        FullCupAction.RemoveIce -> tap("ice")
        FullCupAction.Change -> open(BarSheet.Glass)
        FullCupAction.Adjust -> open(BarSheet.Recipe)
    }
}

internal enum class BarSheet { Lessons, Guests, Album, Letters, Reply, Recipe, Glass, Search, Save, Amount, Tools, Trials, Creations }
internal class BarTouch(private val beganAt: Long = SystemClock.uptimeMillis()) {
    private var endedAt by mutableStateOf<Long?>(null)
    val seconds: Float get() = ((endedAt ?: SystemClock.uptimeMillis()) - beganAt).coerceIn(0L, 32_000L) * .001f
    val held get() = endedAt == null
    var aim = 0f
    var turns = 0f
    var grip: Offset? = null
    fun finish(at: Long = SystemClock.uptimeMillis()) { if (held) endedAt = at }
}

// Two consecutive, identical strokes must each restart the playback effect.
internal class BarAction(
    val motion: Motion, val id: String, val before: BarCup, val after: BarCup,
    val measure: Double = 0.0, val touch: BarTouch? = null,
)

private sealed interface Request {
    data class Ingredient(val id: String, val touch: BarTouch?, val side: Int? = null, val proposedML: Double? = null) : Request
    data class Open(val sheet: BarSheet) : Request
    data object Serve : Request
}

/**
 * One finite animation and a small queue. Finishing and opening a tool are requests too, so tapping Serve
 * just before the spoon lifts never gets lost. A cancelled touch is never added to the cup.
 */
@Stable
internal class BarSession(
    val catalog: Catalog, val orders: List<BarOrder>, val letters: List<BarLetter>,
    private val prefs: SharedPreferences, initial: BarLog,
    val book: BarCollection,
    val record: ((BarCup) -> Unit)? = null,
) {
    var tried by mutableStateOf<Set<String>>(prefs.getStringSet(TRIALS, null).orEmpty().asSequence()
        .filter { book.card(it) != null }.take(book.count).toSet())
        private set
    var byHand by mutableStateOf<Set<String>>(prefs.getStringSet(TECHNIQUES, null).orEmpty().asSequence()
        .filter { it in tried }.take(book.count).toSet())
        private set
    private fun stamp() {
        val sketch = trial?.takeIf { it.earned(log.round) } ?: return
        val id = sketch.recipe.cocktailID
        if (book.card(id) == null || id in tried && (!log.round.byHand || id in byHand)) return
        tried = tried + id
        if (log.round.byHand) byHand = byHand + id
        prefs.edit { putStringSet(TRIALS, tried); putStringSet(TECHNIQUES, byHand) }
    }
    var log by mutableStateOf(initial)
        private set
    var discovery by mutableStateOf(book.discover(initial.round))
        private set
    /** The classic whose print may stand on the counter for this cup. */
    var original by mutableStateOf(book.original(initial.round))
        private set
    /** What serving added to finish the glass as its print shows it. Taken back in one tap, until the glass changes. */
    var completed by mutableStateOf<BarOriginal?>(null)
        private set
    /** The recipe a served glass is, down to its ice and garnish. Anything the maker changed keeps its own drawing. */
    val finished: Recipe? get() = when {
        !log.served -> null
        free -> original?.takeIf { it.complete == cup }?.recipe
        else -> trial?.takeIf { !it.recipe.isPersonal && it.unchanged(cup) }?.recipe
    }
    var action by mutableStateOf<BarAction?>(null)
        private set
    var sheet by mutableStateOf<BarSheet?>(null)
    var reading by mutableStateOf<BarLetter?>(null)
        private set
    private var returnToLetters = false
    var measureID by mutableStateOf("")
    var note by mutableStateOf<String?>(null)
    var paperWash by mutableIntStateOf(prefs.getInt("paperWash", 0))
        private set
    fun chooseWash(value: Int) {
        paperWash = value
        prefs.edit { putInt("paperWash", value) }
    }
    var shelf by mutableIntStateOf(0)
    var shelfPage by mutableIntStateOf(0)
    var nextCount by mutableIntStateOf(0)
        private set
    var visible by mutableStateOf(initial.round.cup)
        private set
    var pouring by mutableDoubleStateOf(0.0)
        private set
    var frame by mutableStateOf(if (log.served) BarFrame(Motion.Reveal) else BarFrame())
        private set
    val order get() = log.round.order(orders)
    var trial by mutableStateOf(initial.round.trialID?.let(catalog::recipe)?.let { book.trial(it, catalog) })
        private set
    val guide get() = order ?: trial?.guide?.takeIf { log.round.guided }
    val hints get() = guide?.takeUnless { blind }
    val letter get() = letters.firstOrNull { it.id == log.round.letterID }
    val cup get() = log.round.cup
    val blind get() = log.round.blind
    val free get() = log.current.mode == BarMode.Free
    val invitation: BarLetter? get() {
        val id = log.current.invitation ?: return null
        if (!free || !log.served || log.replies[id]?.let { it != cup } == true) return null
        return letters.firstOrNull { it.id == id }
    }
    /** Keep this separate from an accepted invitation. A copied draft always belongs to the new guest. */
    val visitor by derivedStateOf {
        if (!free || !log.served || log.current.invitation != null) null else {
            BarLetter.oneStepAway(letters, cup, catalog) { it.id !in log.replies && log.letter(it.id) == null }
        }
    }
    /** A name belongs to this served drink. Prior stamps, pending offers and unfinished cups are not replies. */
    val namedBy: BarLetter? get() {
        if (!log.served) return null
        val guest = invitation ?: letter ?: return null
        return guest.takeIf { log.replies[it.id] == cup && it.title.isNotBlank() }
    }
    var invitationsAccepted by mutableIntStateOf(0)
        private set
    // An empty trial opened directly from a free creation still offers a single Back via Undo.
    private val beforeTrial get() = log.parked?.takeIf {
        trial != null && it.mode == BarMode.Free && (it.round.cup.hasLiquid || it.round.cup.iced || it.undo.isNotEmpty())
    }
    val canUndo get() = log.undo.isNotEmpty() || action != null || nextCount > 0 || beforeTrial != null
    val pausedTrial get() = log.draft(BarMode.Trial)?.takeUnless { it.served || it === log.current }
    fun resumeTrial() { pausedTrial?.let(::choose) }
    private val queue = ArrayDeque<Request>()
    private val tables = buildSet {
        orders.forEach { add("guest/" + it.id) }
        letters.forEach { add("letter/" + it.id) }
    }

    fun select(index: Int) { shelf = index; shelfPage = 0 }
    fun open(kind: BarSheet) = request(Request.Open(kind))
    fun serve() = request(Request.Serve)
    val rim = RimInteraction()
    fun place(item: Garnish, side: Int) = request(Request.Ingredient(item.name, null, side))
    fun tap(id: String, touch: BarTouch? = null) = request(Request.Ingredient(id, touch))
    val idle get() = action == null && sheet == null && nextCount == 0
    fun accept(match: BarDiscovery) {
        val dose = match.missing ?: return
        if (match !== discovery || !idle || cup.has(dose.id)) return
        request(Request.Ingredient(dose.id, null, proposedML = dose.ml))
    }
    fun finish(match: BarDiscovery) {
        val tip = match.finish ?: return
        if (match !== discovery || !idle || log.served) return
        val motion = when (tip.key) {
            "glass" -> return replace(tip.after)
            "ice" -> Motion.AddIce
            "stir" -> Motion.Stir
            "shake" -> Motion.Shake
            else -> Motion.Drop
        }
        start(BarAction(motion, tip.key, cup, tip.after))
    }
    fun setAside(key: String) {
        if (!idle || log.served || blind) return
        val guidance = guide?.check(cup)?.takeIf { it.setAside == key } ?: return
        guidance.withoutBlocker(cup)?.let(::replace)
    }
    fun adjust(id: String) { measureID = id; sheet = BarSheet.Amount }
    fun copyFor(letter: BarLetter) {
        if (sheet != null || letter !== visitor) return
        // choose parks every field of the original (including its name, saved ID and undo stack).
        choose(BarDraft(letter.start().copy(cup = cup)))
        note = "原杯留在随心调"
    }
    fun treat(letter: BarLetter) {
        if (letter !== invitation || sheet != null || letter.id in log.replies) return
        store(log.answeredBy(letter))
        invitationsAccepted++
        openReply(letter)
    }
    fun openReply(letter: BarLetter) {
        if (letter.id !in log.answered || letter !in letters) return
        returnToLetters = sheet == BarSheet.Letters
        reading = letter
        sheet = BarSheet.Reply
    }
    fun close() {
        val back = sheet == BarSheet.Reply && returnToLetters
        reading = null
        returnToLetters = false
        sheet = if (back) BarSheet.Letters else null
        pump()
    }

    private fun request(value: Request) {
        if (sheet != null || log.served || queue.lastOrNull() is Request.Serve || queue.lastOrNull() is Request.Open) return
        if (queue.size >= 8 && value !== Request.Serve) return
        note = null
        queue.addLast(value)
        nextCount = queue.size
        pump()
    }

    private fun pump() {
        while (action == null && sheet == null && queue.isNotEmpty()) {
            val request = queue.removeFirst()
            nextCount = queue.size
            when (request) {
                is Request.Open -> sheet = request.sheet
                Request.Serve -> if (letter != null && cup.ml < BarLetter.MIN_ML) note = "至少倒入 45 ml"
                else if (cup.hasLiquid) {
                    // The print already shows its ice and garnish. Put them in the glass as well, as one step to undo.
                    val whole = original?.takeIf { it.complete != cup }
                    whole?.complete?.let(::replace)
                    val selected = order
                    val earned = log.round.awards(selected)
                    val marks = if (selected != null && earned > 0)
                        log.seals + (selected.id to ((log.seals[selected.id] ?: 0) or earned)) else log.seals
                    val reply = letter?.takeIf { it.ready(cup, catalog) }
                    val invite = if (free) BarLetter.willingGuest(letters, cup, catalog, log.replies)?.id else null
                    stamp()
                    val result = log.copy(current = log.current.copy(served = true, invitation = invite), seals = marks)
                    store(if (reply != null) result.answeredBy(reply) else result)
                    completed = whole
                    start(BarAction(Motion.Reveal, "", cup, cup))
                } else note = "至少加一样材料"
                is Request.Ingredient -> plan(request)
            }
        }
    }

    private fun plan(request: Request.Ingredient) {
        val id = request.id
        val touch = request.touch
        val garnish = barGarnish.firstOrNull { it.name == id }
        val sweet = trial?.prepared?.sugar?.takeIf { it.key == id } ?: BarSugar.forKey(id)
        val before = cup
        val guest = guide
        when {
            sweet != null -> {
                val removing = before.sugar == sweet
                val changed = before.sweeten(sweet.takeUnless { removing })
                when {
                    removing && changed != null -> replace(changed)
                    before.iced -> note = "先放糖，再加冰。"
                    !sweet.accepts(before.glass) -> note = "请用另一只杯子。"
                    changed == null -> note = "最多使用 12 种原料和 3 种装饰"
                    else -> start(BarAction(Motion.Drop, id, before, changed))
                }
            }
            id == "mintLeaves" -> {
                val count = trial?.prepared?.mintLeaves?.takeIf { it > 0 } ?: 6
                val changed = before.addMint(if (before.mint) 0 else count)
                when {
                    changed == null -> note = "最多使用 12 种原料和 3 种装饰"
                    before.mint -> replace(changed)
                    else -> start(BarAction(Motion.Drop, id, before, changed))
                }
            }
            id == "muddle" -> {
                val pressed = before.press()
                when {
                    before.iced -> note = "去冰"
                    before.sugar != null && (!before.hasLiquid ||
                        guest?.steps?.takeWhile { it.key != "muddle" }?.any { it.isPour && !before.has(it.key) } == true) ->
                        note = "先加点原料吧"
                    pressed == null -> note = if (before.sugar != null) "请用另一只杯子。" else "薄荷叶"
                    else -> start(BarAction(Motion.Muddle, id, before, pressed, touch = touch))
                }
            }
            id == "ice" -> {
                val ice = if (before.iced) Ice.none else guest?.takeIf { it.glass == before.glass && it.ice != Ice.none }?.ice ?: before.glass.ice
                val changed = before.ice(ice)
                when {
                    !before.glass.takesIce -> sheet = BarSheet.Glass
                    changed == null -> note = "这只杯子装不下了"
                    before.iced -> replace(changed)
                    else -> start(BarAction(Motion.AddIce, id, before, changed))
                }
            }
            id == "stir" || id == "shake" -> {
                val shake = id == "shake"
                val mixed = if (shake) before.shake(catalog) else before.stir()
                when {
                    !before.hasLiquid -> note = "至少加一样材料"
                    mixed == null -> note = "含气泡的原料不适合摇和，试试搅拌。"
                    else -> start(BarAction(if (shake) Motion.Shake else Motion.Stir, id, before, mixed, touch = touch))
                }
            }
            garnish != null -> {
                val side = request.side ?: if (garnish !in before.garnish) trial?.prepared?.garnishSides?.get(id) else null
                val decorated = before.decorate(garnish, side)
                when {
                    !before.hasLiquid && garnish !in BarCup.rims && garnish !in before.garnish -> note = "先加点原料吧"
                    decorated == null -> note = "最多使用 12 种原料和 3 种装饰"
                    decorated == before -> return
                    garnish in before.garnish && side == null -> replace(decorated)
                    else -> start(BarAction(if (request.side == null) Motion.Drop else Motion.Place, id, before, decorated))
                }
            }
            else -> {
                val ingredient = catalog[id]?.takeIf(BarCup::accepts) ?: return
                val target = request.proposedML ?: log.round.target(ingredient, guest)
                // The saved glass is authoritative for a repeated dose (coffee → milk → coffee)
                // and for dairy/syrup which will enter a shaker, rather than float on top.
                val prepared = trial?.prepared?.takeIf { log.round.guided && it.has(id) }
                val allowLayer = when {
                    prepared != null -> prepared.layer == id
                    guest == null -> true
                    else -> guest.steps.indexOfFirst { it.key == id } !in 0 until guest.steps.indexOfFirst { it.key == "shake" }
                }
                val next = before.pour(id, target, allowLayer)
                if (next == null) {
                    note = if (before.full) before.fullNote else "最多使用 12 种原料和 3 种装饰"
                } else start(BarAction(Motion.Pour, id, before, next, target, touch))
            }
        }
    }

    private fun start(value: BarAction) {
        action = value
        frame = BarFrame(value.motion, phase = 0f, blend = 0f, effect = value.id, flow = frame.flow)
        visible = value.after
        pouring = 0.0
    }

    fun animate(value: BarFrame, ml: Double = 0.0, manual: Boolean = false) {
        frame = value
        if (ml != pouring) {
            pouring = ml
            val pending = action
            if (manual && pending != null) visible = cup.pour(pending.id, ml, pending.after.layer == pending.id) ?: cup
        }
    }

    fun complete(done: BarAction) {
        if (action !== done) return
        val wasReveal = done.motion == Motion.Reveal
        val final = visible
        action = null
        if (!wasReveal && cup != final) {
            val measured = done.touch?.let { touch ->
                when (done.motion) {
                    Motion.Muddle -> touch.aim >= .55f
                    Motion.Stir, Motion.Shake -> abs(touch.turns) >= .55f
                    Motion.Pour -> touch.seconds >= .28f && guide?.measure(done.id)?.let { goal ->
                        abs(final.amount(done.id) - goal) <= BarOrder.tolerance(goal)
                    } == true
                    else -> false
                }
            } ?: false
            store(log.edited(log.round.copy(cup = final, byHand = log.round.byHand || measured), catalog))
            if (!blind && guide?.check(final)?.recommended != null && shelf != 0) select(0)
        }
        frame = BarFrame(if (wasReveal) Motion.Reveal else Motion.Still, flow = frame.flow)
        pump()
    }
    fun settle(flow: Float) {
        if (action == null) frame = frame.copy(flow = flow)
    }
    fun cancel(touch: BarTouch) {
        touch.finish()
        queue.removeAll { it is Request.Ingredient && it.touch === touch }
        nextCount = queue.size
        if (action?.touch === touch) { stop(); pump() }
    }
    private fun stop() {
        action = null
        visible = cup
        frame = BarFrame(if (log.served) Motion.Reveal else Motion.Still, flow = frame.flow)
    }
    fun undo() {
        note = null
        when {
            queue.isNotEmpty() -> { queue.removeLast(); nextCount = queue.size }
            action != null -> stop()
            log.undo.isNotEmpty() -> {
                val prior = log.undo.last()
                store(log.edited(prior, catalog, undoing = true))
                select(0)
            }
            else -> beforeTrial?.let(::choose)
        }
    }

    fun changeOrder(next: BarRound) {
        val prior = log.draft(next.mode)
        val fresh = if (next.orderID == null && next.letterID == null && prior != null &&
            (prior.round.cup.hasLiquid || prior.round.cup.iced || prior.undo.isNotEmpty())) prior.changed(next)
        else BarDraft(next)
        choose(fresh)
    }

    fun tryRecipe(recipe: Recipe) {
        val next = book.trial(recipe, catalog)
        changeOrder(next?.start(guided = true) ?: BarRound())
        note = when {
            next == null -> "这只杯子装不下了"
            next.hasSidecar -> "试调只做主杯，配饮另盛。"
            next.hasRinse -> "这份配方省去了涮杯。"
            next.partial -> "这份配方只带入可量取的原料。"
            else -> null
        }
    }

    // Unlike switching to the prepared glass, this never swaps out the drink.
    fun setGuidance(enabled: Boolean) {
        if (trial?.guide == null || log.served || action != null) return
        val draft = log.current.copy(round = log.round.copy(guided = enabled),
            undo = log.undo.map { if (it.trialID == log.round.trialID) it.copy(guided = enabled) else it })
        store(log.copy(current = draft))
        select(0)
        note = null
        close()
    }

    fun switchTrial() {
        val sketch = trial ?: return
        if (action != null || log.served) return
        choose(log.current.changed(sketch.start(!log.round.guided)))
    }

    fun swap() {
        val mode = if (free) BarMode.Guest else BarMode.Free
        val waiting = log.draft(mode)
        // A mode switch can return to the result card. Selecting a particular served order starts over.
        if (mode == BarMode.Guest && waiting == null) {
            receive(orders.firstOrNull { it.id !in log.seals } ?: orders.first(), blind = false)
        } else choose(waiting ?: BarDraft(BarRound(cup = BarCup(BarGlass.rocks))))
    }
    fun receive(order: BarOrder, blind: Boolean) {
        val draft = log.draft(BarMode.Guest)?.takeIf { it.round.orderID == order.id && !it.served }
        val previous = draft?.round ?: log.guest(order.id)
        // A partial guided drink cannot gain a memory stamp by switching modes just before serving.
        val useDraft = previous != null && (previous.blind == blind || previous.cup != order.opening())
        choose(if (useDraft) draft ?: BarDraft(previous) else BarDraft(BarRound.start(order, blind)))
    }
    fun read(letter: BarLetter) {
        val active = log.draft(BarMode.Letter)?.takeIf { it.round.letterID == letter.id && !it.served }
        choose(active ?: BarDraft(log.letter(letter.id) ?: letter.start()))
    }
    fun reveal() {
        val visible = log.current.copy(round = log.round.copy(blind = false), undo = log.undo.map { it.copy(blind = false) })
        store(log.copy(current = visible))
        select(0)
    }
    private fun choose(next: BarDraft) {
        queue.clear()
        nextCount = 0
        action = null
        sheet = null
        reading = null
        returnToLetters = false
        note = null
        frame = BarFrame()
        select(0)
        store(log.choose(next, tables))
        if (next.served) frame = BarFrame(Motion.Reveal)
    }
    fun replace(cup: BarCup) {
        if (this.cup != cup && cup.fits()) store(log.edited(log.round.copy(cup = cup), catalog))
    }
    /** Not once it is a saved recipe, or a guest has already had it. */
    val canLeaveAsPoured: Boolean get() = log.served && completed != null && catalog.recipe(log.saveID) == null &&
        letter?.ready(cup, catalog) != true && invitation?.id !in log.replies
    /** Only the glass goes back: the drink stays served, a name typed since then stays, and the guests are asked again. */
    fun leaveAsPoured() {
        if (!canLeaveAsPoured || sheet != null) return
        val before = log.undo.lastOrNull() ?: return
        stop()
        val back = log.edited(before, catalog, undoing = true)
        val invite = if (free) BarLetter.willingGuest(letters, before.cup, catalog, back.replies)?.id else null
        store(back.copy(current = back.current.copy(served = true, invitation = invite, name = log.name, saveID = log.saveID)))
        start(BarAction(Motion.Reveal, "", cup, cup))
    }
    fun resume() {
        stop()
        frame = BarFrame()
        store(log.copy(current = log.current.copy(served = false, invitation = null)))
    }
    fun rename(name: String) = store(log.copy(current = log.current.copy(name = name)))
    companion object {
        const val TRIALS = "trials"
        private const val TECHNIQUES = "trial_techniques"
    }
    private fun store(value: BarLog) {
        if (log.round.trialID != value.round.trialID) {
            trial = value.round.trialID?.let(catalog::recipe)?.let { book.trial(it, catalog) }
        }
        if (value.round != log.round || !value.served) completed = null
        if (value.round != log.round) {
            discovery = book.discover(value.round)
            original = book.original(value.round, discovery)
        }
        log = value
        visible = value.round.cup
        if (record == null) value.persist(prefs)
    }
}
