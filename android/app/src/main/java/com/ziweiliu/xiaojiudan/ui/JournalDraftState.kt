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
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.drop
import kotlinx.serialization.encodeToString
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import java.util.UUID
import kotlin.properties.ReadWriteProperty
import kotlin.reflect.KProperty

@Stable internal class JournalDraftSession(
    context: Context, token: String, private val restoring: Boolean, initial: JournalDraft,
) {
    private val file = NavigationSnapshotFile(File(context.applicationContext.noBackupFilesDir, DIRECTORY), token)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var pending: Job? = null
    private var reading: Job? = null
    private var revision = 0L
    private var readFailed = false
    private var closed = false
    private var finished = false
    var value by mutableStateOf(initial); private set
    var ready by mutableStateOf(false); private set
    var failed by mutableStateOf(false); private set
    var invalidated by mutableStateOf(false); private set
    val restorationFailed get() = readFailed

    init {
        load()
        scope.launch { file.changes.drop(1).collect {
            if (file.invalidated) {
                pending?.cancel(); reading?.cancel(); file.close()
                invalidated = true; ready = true; failed = true; finished = true
            }
        } }
    }

    private fun load() {
        reading?.cancel(); ready = false; failed = false
        reading = scope.launch {
            try {
                val loaded = withContext(Dispatchers.IO) {
                    val bytes = file.read()
                    if (bytes == null && restoring) throw IOException("Journal draft is missing")
                    bytes?.let {
                        require(it.size <= MAX_BYTES)
                        val text = Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT)
                            .onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(it)).toString()
                        Catalog.json.decodeFromString<JournalDraft>(text)
                    }
                }
                if (closed || file.invalidated) return@launch
                loaded?.let { value = it }
                readFailed = false; ready = true
                if (!restoring) persistLater()
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { readFailed = true; ready = true; failed = true }
        }
    }

    fun update(transform: (JournalDraft) -> JournalDraft) {
        if (!ready || closed || finished || readFailed || file.invalidated) return
        val next = transform(value)
        if (next == value) return
        value = next; revision++; persistLater()
    }

    private fun encode(draft: JournalDraft): ByteArray = Catalog.json.encodeToString(draft).toByteArray(Charsets.UTF_8)
        .also { require(it.size <= MAX_BYTES) }

    private fun persistLater() {
        pending?.cancel()
        val draft = value; val version = revision
        file.request(version)
        pending = scope.launch {
            delay(150)
            try {
                withContext(Dispatchers.IO) { val job = currentCoroutineContext(); job.ensureActive(); file.write(encode(draft), version) { job.ensureActive() } }
                if (version == revision) failed = false
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { if (version == revision) failed = true }
        }
    }

    fun retry() { if (!closed && !finished) { if (readFailed) load() else persistLater() } }

    /** A final atomic write only when dirty; ordinary keystrokes serialize on IO. */
    fun flush() {
        if (closed || finished || !ready || readFailed || file.invalidated || !file.needsWrite(revision)) return
        pending?.cancel(); val draft = value; val version = revision; file.request(version)
        try { runBlocking(Dispatchers.IO) { file.write(encode(draft), version) }; failed = false }
        catch (_: Exception) { failed = true }
    }

    fun finish() {
        pending?.cancel(); reading?.cancel(); finished = true
        file.close(deleteReadableFile = ready && !readFailed)
    }

    fun close() { flush(); closed = true; file.close(); scope.cancel() }

    fun <T> field(read: (JournalDraft) -> T, write: JournalDraft.(T) -> JournalDraft): ReadWriteProperty<Any?, T> =
        object : ReadWriteProperty<Any?, T> {
            override fun getValue(thisRef: Any?, property: KProperty<*>): T = read(value)
            override fun setValue(thisRef: Any?, property: KProperty<*>, value: T) = update { it.write(value) }
        }

    companion object {
        const val DIRECTORY = "journal-drafts"
        const val MAX_BYTES = 4 * 1024 * 1024
    }
}

@Composable internal fun rememberJournalDraft(key: String, initial: () -> JournalDraft): JournalDraftSession {
    val context = LocalContext.current.applicationContext
    var fresh = false
    val token = rememberSaveable(key) { fresh = true; UUID.randomUUID().toString() }
    val session = remember(token) { JournalDraftSession(context, token, !fresh, initial()) }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, session) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_STOP) session.flush() }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer); session.flush() }
    }
    DisposableEffect(session) { onDispose { session.close() } }
    return session
}
