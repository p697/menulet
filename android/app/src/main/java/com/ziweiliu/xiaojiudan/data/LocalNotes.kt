package com.ziweiliu.xiaojiudan.data

import android.content.Context
import androidx.core.content.edit
import com.ziweiliu.xiaojiudan.core.DailyPick
import com.ziweiliu.xiaojiudan.core.MenuPosterStyle
import com.ziweiliu.xiaojiudan.core.MonthPage
import com.ziweiliu.xiaojiudan.core.PartyNight
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer

/** Where `LocalNotes` are written down; null takes a note away. */
internal interface NoteStore {
    fun read(key: String): String?
    fun write(key: String, value: String?)
}

internal class PreferencesNoteStore(context: Context) : NoteStore {
    private val preferences = context.getSharedPreferences(LocalNotes.FILE, Context.MODE_PRIVATE)
    override fun read(key: String) = preferences.getString(key, null)
    override fun write(key: String, value: String?) = preferences.edit { putString(key, value) }
}

/**
 * What this phone keeps beside the records, under the names iOS uses: the evening under way, how each month is painted
 * and the drink already named for today. Everything is written as it changes, so a phone that dies at the party loses
 * nothing. A note that cannot be read counts as none and stays where it is until it is replaced.
 */
class LocalNotes internal constructor(private val store: NoteStore) {
    private val _night = MutableStateFlow(read(NIGHT, PartyNight.serializer()))
    private val _monthStyles = MutableStateFlow(read(STYLES, styleNames).orEmpty())
    private val _pick = MutableStateFlow(read(PICK, DailyPick.serializer()))
    /** The evening that has not been put away yet. */
    val night: StateFlow<PartyNight?> = _night.asStateFlow()
    /** Style names by `MonthPage.id`. A month without one is stained glass. */
    val monthStyles: StateFlow<Map<String, String>> = _monthStyles.asStateFlow()
    /** What was already said for today, which stands whatever else changes. */
    val pick: StateFlow<DailyPick?> = _pick.asStateFlow()

    fun setNight(value: PartyNight?) = set(_night, NIGHT, PartyNight.serializer(), value)
    fun setPick(value: DailyPick?) = set(_pick, PICK, DailyPick.serializer(), value)
    /**
     * Today's drink is about to be read by somebody, on the page, the widget or a notice, having been worked out with
     * `kept` standing. Whoever says it first settles it for the others.
     */
    fun say(pick: DailyPick, kept: DailyPick?) {
        if (_pick.value != pick && _pick.compareAndSet(kept, pick)) store.write(PICK, StorageJson.format.encodeToString(DailyPick.serializer(), pick))
    }
    fun repaint(month: MonthPage, style: MenuPosterStyle) {
        val key = month.id.toString()
        val styles = _monthStyles.value
        _monthStyles.value = if (style == MenuPosterStyle.window) styles - key else styles + (key to style.name)
        store.write(STYLES, StorageJson.format.encodeToString(styleNames, _monthStyles.value))
    }

    /** True once: today's page says where a day's colour went only under the first one. */
    fun isFirstColour(): Boolean = (store.read(COLOURED) == null).also { if (it) store.write(COLOURED, "1") }

    /** After the store was emptied underneath. */
    internal fun reload() {
        _night.value = read(NIGHT, PartyNight.serializer())
        _monthStyles.value = read(STYLES, styleNames).orEmpty()
        _pick.value = read(PICK, DailyPick.serializer())
    }

    private fun <T : Any> read(key: String, serializer: KSerializer<T>): T? =
        store.read(key)?.let { runCatching { StorageJson.format.decodeFromString(serializer, it) }.getOrNull() }
    private fun <T : Any> set(flow: MutableStateFlow<T?>, key: String, serializer: KSerializer<T>, value: T?) {
        if (flow.value == value) return
        flow.value = value
        store.write(key, value?.let { StorageJson.format.encodeToString(serializer, it) })
    }

    companion object {
        internal const val FILE = "local_notes"
        internal const val NIGHT = "party.night.v1"
        internal const val STYLES = "month.styles.v1"
        internal const val PICK = "today.pick.v1"
        internal const val COLOURED = "today.coloured.v1"
        private val styleNames = MapSerializer(String.serializer(), String.serializer())
    }
}
