package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.RecipeSnapshot
import com.ziweiliu.xiaojiudan.data.NavigationSnapshotFile
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.drop
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import java.util.UUID

@Serializable internal data class SavedNavigationSnapshots(val slots: Map<String, RecipeSnapshot> = emptyMap())

/** UI state is in memory; only [rememberNavigationSnapshots]' UUID is saved to the Activity Bundle. */
@Stable class NavigationSnapshots internal constructor(
    context: Context, initialToken: String, private var expectExisting: Boolean,
    private val saveToken: (String) -> Unit,
) {
    private val directory = File(context.applicationContext.noBackupFilesDir, "navigation-snapshots")
    private var file = NavigationSnapshotFile(directory, initialToken)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var pending: Job? = null
    private var reading: Job? = null
    private var slots by mutableStateOf<Map<String, RecipeSnapshot>>(emptyMap())
    private var version = 0L
    private var readFailed = false
    private var closed = false
    var ready by mutableStateOf(false); private set
    var error by mutableStateOf(false); private set

    init {
        load()
        scope.launch {
            file.changes.drop(1).collect { resetAfterClear() }
        }
    }

    operator fun get(slot: String): RecipeSnapshot? {
        require(slot in SLOT_NAMES)
        return if (ready && !readFailed && !file.invalidated) slots[slot] else null
    }

    operator fun set(slot: String, snapshot: RecipeSnapshot?) {
        require(slot in SLOT_NAMES)
        if (closed) return
        if (file.invalidated) resetAfterClear()
        if (!ready || readFailed) { error = true; return }
        slots = if (snapshot == null) slots - slot else slots + (slot to snapshot)
        version++
        persistLater()
    }

    /** Retries the failed read or write; never replaces unread historical content with current recipes. */
    fun retry() {
        if (closed) return
        if (readFailed || !ready) load() else persistLater()
    }

    /** Leave this navigation session. Unread/corrupt files are retained until explicit clear-data. */
    fun discard() {
        if (closed) return
        pending?.cancel(); reading?.cancel()
        file.close(deleteReadableFile = ready && !readFailed)
        newSession()
    }

    private fun load() {
        reading?.cancel()
        ready = false; error = false
        val source = file
        reading = scope.launch {
            try {
                val value = withContext(Dispatchers.IO) {
                    val bytes = source.read()
                    if (bytes == null && expectExisting) throw IOException("Saved navigation snapshot is missing")
                    val decoded = bytes?.let {
                        val text = Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
                            .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(it)).toString()
                        Catalog.json.decodeFromString<SavedNavigationSnapshots>(text)
                    } ?: SavedNavigationSnapshots()
                    require(decoded.slots.keys.all { it in SLOT_NAMES })
                    decoded.slots
                }
                if (source !== file || closed) return@launch
                slots = value; readFailed = false; ready = true; error = false
                if (!expectExisting) persistLater()
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) {
                if (source === file && !closed) { readFailed = true; ready = true; error = true }
            }
        }
    }

    private fun persistLater() {
        pending?.cancel()
        val value = SavedNavigationSnapshots(slots)
        val revision = version
        val destination = file
        destination.request(revision)
        pending = scope.launch {
            try {
                withContext(Dispatchers.IO) {
                    val job = currentCoroutineContext()
                    job.ensureActive()
                    val bytes = Catalog.json.encodeToString(value).toByteArray(Charsets.UTF_8)
                    destination.write(bytes, revision) { job.ensureActive() }
                }
                if (destination === file && revision == version) error = false
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { if (destination === file && revision == version) error = true }
        }
    }

    /** Lifecycle boundary: wait for the latest atomic write; ordinary reads/writes run on IO. */
    internal fun flush() {
        if (closed || readFailed || file.invalidated || (!ready && expectExisting)) return
        if (!file.needsWrite(version)) { error = false; return }
        pending?.cancel()
        val value = SavedNavigationSnapshots(slots)
        val destination = file
        val revision = version
        destination.request(revision)
        try {
            runBlocking(Dispatchers.IO) {
                destination.write(Catalog.json.encodeToString(value).toByteArray(Charsets.UTF_8), revision)
            }
            error = false
        } catch (_: Exception) { error = true }
    }

    private fun resetAfterClear() {
        if (closed || !file.invalidated) return
        pending?.cancel(); reading?.cancel(); file.close()
        newSession()
    }

    private fun newSession() {
        val token = UUID.randomUUID().toString()
        saveToken(token)
        file = NavigationSnapshotFile(directory, token)
        slots = emptyMap(); version = 0L; expectExisting = false
        readFailed = false; ready = true; error = false
        persistLater()
    }

    internal fun close() {
        flush()
        closed = true
        file.close()
        scope.cancel()
    }

    companion object { internal val SLOT_NAMES = setOf("history", "follow", "beforeTasting", "demo", "log", "share") }
}

@Composable fun rememberNavigationSnapshots(): NavigationSnapshots {
    val context = LocalContext.current.applicationContext
    var freshlyCreated = false
    val token = rememberSaveable { freshlyCreated = true; mutableStateOf(UUID.randomUUID().toString()) }
    val snapshots = remember { NavigationSnapshots(context, token.value, expectExisting = !freshlyCreated) { token.value = it } }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, snapshots) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_STOP) snapshots.flush() }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer); snapshots.flush() }
    }
    DisposableEffect(snapshots) { onDispose { snapshots.close() } }
    return snapshots
}
