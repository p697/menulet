package com.ziweiliu.xiaojiudan

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import com.ziweiliu.xiaojiudan.ui.drinking
import com.ziweiliu.xiaojiudan.ui.pouring
import com.ziweiliu.xiaojiudan.ui.takingBack
import com.ziweiliu.xiaojiudan.ui.puttingAway
import com.ziweiliu.xiaojiudan.ui.stocking
import com.ziweiliu.xiaojiudan.ui.togglePaint
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job

data class AppContent(val bundle: CatalogBundle? = null, val state: AppState? = null, val error: String? = null)
enum class SaveStatus { SAVING, SAVED }

class MenuletViewModel(application: Application) : AndroidViewModel(application) {
    val repository = (application as MenuletApplication).repository
    val plus = (application as MenuletApplication).plus
    val notes get() = repository.notes
    private val _content = MutableStateFlow(AppContent())
    val content = _content.asStateFlow()
    private val _message = MutableStateFlow<String?>(null)
    val message = _message.asStateFlow()
    private val _saves = MutableStateFlow<Map<String, SaveStatus>>(emptyMap())
    val saves = _saves.asStateFlow()
    private var loading: Job? = null
    init { reload() }
    fun reload() {
        loading?.cancel()
        _content.value = _content.value.copy(error = null)
        loading = viewModelScope.launch {
            try {
                val bundle = (getApplication<Application>() as MenuletApplication).catalog.await()
                repository.state.collect { state -> _content.value = AppContent(bundle, state) }
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (error: Exception) { _content.value = _content.value.copy(error = error.localizedMessage ?: "Unable to open data") }
        }
    }
    fun change(onFinally: () -> Unit = {}, block: suspend LocalRepository.() -> Unit) {
        viewModelScope.launch {
            try { repository.block() }
            catch (cancelled: CancellationException) { throw cancelled }
            catch (error: Exception) { showSaveError(error) }
            finally { onFinally() }
        }
    }
    /** Survives Activity recreation; the current screen observes completion instead of invoking a stale closure. */
    fun save(key: String, block: suspend LocalRepository.() -> Unit) {
        if (_saves.value[key] != null) return
        _saves.value += key to SaveStatus.SAVING
        viewModelScope.launch {
            try { repository.block(); _saves.value += key to SaveStatus.SAVED }
            catch (cancelled: CancellationException) { _saves.value -= key; throw cancelled }
            catch (error: Exception) { _saves.value -= key; showSaveError(error) }
        }
    }
    fun consumeSave(key: String) { if (_saves.value[key] == SaveStatus.SAVED) _saves.value -= key }
    private fun showSaveError(error: Exception) {
        _message.value = when ((error as? BackupException)?.reason) {
                BackupFailure.TOO_LARGE -> "数据总量已达到备份上限，请先导出并精简内容后再保存。"
                BackupFailure.MISSING_PHOTO -> "部分照片缺失，请重新选择照片或移除缺失照片后再保存。"
                else -> "保存失败，请检查输入并重试。"
            }
        }

    // MARK: A glass a day, the shelf and evenings with friends

    /** A glass was filled by hand: it is today's until another one is. */
    fun pour(recipe: Recipe, words: L10n) = change { update { it.pouring(recipe, words.recipeName(recipe)) } }

    /** "真喝了一杯". `onSaved` runs once the entry is really kept, with the one this wrote: none where the drink was written down already. */
    fun drink(recipe: Recipe, catalog: Catalog, words: L10n, onSaved: (JournalEntry?) -> Unit = {}) = change {
        var made: JournalEntry? = null
        update { old -> old.drinking(recipe, words.recipeName(recipe), catalog).also { made = if (it === old) null else it.journal.last() } }
        onSaved(made)
    }

    /** Only what that tap wrote, and only while nothing was added to it. */
    fun takeBack(entry: JournalEntry) = change { update { it.takingBack(entry) } }

    /** Wets a pan or dries it. A bottle with a brand, a note or a twin is left alone; `rememberPaintToggle` opens it instead. */
    fun togglePan(ingredient: String) = change { update { it.togglePaint(ingredient) } }

    /** Everyday things that go on the shelf together. Nothing is ever taken off. */
    fun stockPans(ingredients: Collection<String>) = change { update { it.stocking(ingredients) } }

    fun repaint(month: MonthPage, style: MenuPosterStyle) = notes.repaint(month, style)

    /** Today's drink, once it has been said. */
    fun keepPick(pick: DailyPick) = notes.setPick(pick)

    /** Takes the place of an evening still under way, so ask before calling it with one. */
    fun startEvening(night: PartyNight) = notes.setNight(night)

    /** One step of the evening under way: an order, a drink handed over, a page turned. */
    fun changeEvening(step: (PartyNight) -> PartyNight) { notes.night.value?.let { notes.setNight(step(it)) } }

    fun discardEvening() = notes.setNight(null)

    /** Puts the evening away under the save key `closeKey`. It stays under way unless everything was really written. */
    fun closeEvening(emptied: Set<String>, catalog: Catalog, words: L10n) {
        val night = notes.night.value ?: return
        save(closeKey(night)) {
            update { it.puttingAway(night, emptied, catalog, words) }
            if (notes.night.value?.menu?.id == night.menu.id) notes.setNight(null)
        }
    }
    fun closeKey(night: PartyNight) = "evening-${night.menu.id}"

    fun consumeMessage() { _message.value = null }
}
