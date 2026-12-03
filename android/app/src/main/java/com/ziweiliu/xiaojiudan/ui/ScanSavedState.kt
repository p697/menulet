package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.data.NavigationSnapshotFile
import com.ziweiliu.xiaojiudan.scan.ScanDraft
import com.ziweiliu.xiaojiudan.scan.ScanMedia
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.drop
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import java.util.UUID

/** Shares clear-data generation with navigation: a late OCR result or lifecycle flush cannot resurrect a deleted draft. */
@Stable internal class ScanSavedState(context: Context, token: String, expectedExisting: Boolean, private val initial: ScanDraft) {
    private val file = NavigationSnapshotFile(File(context.applicationContext.noBackupFilesDir, "navigation-snapshots"), token)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var pending: Job? = null
    private var reading: Job? = null
    private var revision = 0L
    private var closed = false
    var value by mutableStateOf(initial); private set
    var ready by mutableStateOf(false); private set
    var failed by mutableStateOf(false); private set
    var restorationFailed by mutableStateOf(false); private set
    var invalidated by mutableStateOf(false); private set
    init {
        reading = scope.launch {
            try {
                val restored = withContext(Dispatchers.IO) {
                    val bytes = file.read()
                    if (bytes == null && expectedExisting) throw IOException("Missing scan draft")
                    bytes?.let {
                        require(it.size <= MAX_BYTES)
                        val text = Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT).onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(it)).toString()
                        Catalog.json.decodeFromString(ScanDraft.serializer(), text)
                    } ?: initial
                }
                if (!closed && !file.invalidated) { value = restored; ready = true; if (!expectedExisting) persist() }
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { if (!closed) { failed = true; restorationFailed = true; ready = true } }
        }
        scope.launch { file.changes.drop(1).collect {
            if (file.invalidated) { pending?.cancel(); reading?.cancel(); ScanMedia.clear(context.applicationContext, value); value = initial; invalidated = true; ready = true }
        } }
    }
    fun update(next: ScanDraft) {
        if (closed || !ready || file.invalidated) return
        value = next; revision++; persist()
    }
    private fun bytes(value: ScanDraft) = Catalog.json.encodeToString(ScanDraft.serializer(), value).toByteArray(Charsets.UTF_8).also { require(it.size <= MAX_BYTES) }
    private fun persist() {
        if (closed || restorationFailed || file.invalidated) return
        pending?.cancel()
        val current = value; val version = revision
        file.request(version)
        pending = scope.launch {
            delay(150)
            try {
                withContext(Dispatchers.IO) { val job = currentCoroutineContext(); file.write(bytes(current), version) { job.ensureActive() } }
                if (revision == version) failed = false
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { if (revision == version) failed = true }
        }
    }
    fun save(): Boolean {
        if (closed || !ready || restorationFailed || file.invalidated) return false
        if (!file.needsWrite(revision)) return true
        pending?.cancel(); file.request(revision)
        return runCatching { val current = value; val version = revision; runBlocking(Dispatchers.IO) { file.write(bytes(current), version) }; failed = false; true }
            .getOrElse { failed = true; false }
    }
    fun finish() { closed = true; scope.cancel(); file.close(deleteReadableFile = ready && !restorationFailed) }
    fun close() { save(); closed = true; scope.cancel(); file.close() }
    companion object { private const val MAX_BYTES = 4 * 1024 * 1024 }
}

@Composable internal fun rememberScanSavedState(initial: ScanDraft): ScanSavedState {
    var token by rememberSaveable { mutableStateOf<String?>(null) }
    val expected = token != null
    val id = token ?: UUID.randomUUID().toString().also { token = it }
    val context = LocalContext.current
    val state = remember(id) { ScanSavedState(context, id, expected, initial) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(state, lifecycle) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_STOP) state.save() }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer); state.close() }
    }
    return state
}
