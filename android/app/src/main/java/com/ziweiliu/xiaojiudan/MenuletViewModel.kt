package com.ziweiliu.xiaojiudan

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job

data class AppContent(val bundle: CatalogBundle? = null, val state: AppState? = null, val error: String? = null)
/** NEEDS_PLUS: the write was refused whole for the free personal recipe limit; the screen offers Menulet Plus. */
enum class SaveStatus { SAVING, SAVED, NEEDS_PLUS }

class MenuletViewModel(application: Application) : AndroidViewModel(application) {
    val repository = (application as MenuletApplication).repository
    val plus = (application as MenuletApplication).plus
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
            catch (_: PlusRequiredException) { _saves.value += key to SaveStatus.NEEDS_PLUS }
            catch (error: Exception) { _saves.value -= key; showSaveError(error) }
        }
    }
    fun consumeSave(key: String) { if (_saves.value[key] == SaveStatus.SAVED) _saves.value -= key }
    fun consumePlusRequest(key: String) { if (_saves.value[key] == SaveStatus.NEEDS_PLUS) _saves.value -= key }
    private fun showSaveError(error: Exception) {
        _message.value = when ((error as? BackupException)?.reason) {
                BackupFailure.TOO_LARGE -> "数据总量已达到备份上限，请先导出并精简内容后再保存。"
                BackupFailure.MISSING_PHOTO -> "部分照片缺失，请重新选择照片或移除缺失照片后再保存。"
                else -> "保存失败，请检查输入并重试。"
            }
        }
    fun consumeMessage() { _message.value = null }
}
