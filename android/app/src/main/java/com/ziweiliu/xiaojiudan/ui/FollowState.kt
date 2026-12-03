package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.util.AtomicFile
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.ziweiliu.xiaojiudan.core.Catalog
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID

/** A Bundle only contains the token: history-rich recipe snapshots can be much larger than its safe budget. */
private class FollowFile(context: Context, token: String) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "follow-drafts/$token.json"))
    private var version = -1L; private var closed = false; private var readable = true
    @Synchronized fun read(): String? {
        if (!file.baseFile.exists() && !File(file.baseFile.path + ".bak").exists()) return null
        try {
            return file.openRead().use { input ->
                val output = ByteArrayOutputStream(); val buffer = ByteArray(8192)
                while (true) { val count = input.read(buffer); if (count < 0) break; require(output.size() + count <= 2_000_000); output.write(buffer, 0, count) }
                output.toString("UTF-8")
            }
        } catch (error: Exception) { readable = false; throw error }
    }
    @Synchronized fun markUnread() { readable = false }
    @Synchronized fun save(text: String, revision: Long) {
        if (closed || revision < version) return
        check(readable)
        val bytes = text.toByteArray(); require(bytes.size <= 2_000_000)
        file.baseFile.parentFile?.mkdirs(); val output = file.startWrite()
        try { output.write(bytes); file.finishWrite(output); version = revision }
        catch (error: Exception) { file.failWrite(output); throw error }
    }
    @Synchronized fun clear() { closed = true; if (readable) file.delete() }
}

@Stable internal class FollowSavedState<T>(initial: T, private val persist: (T, Long) -> Boolean, private val clearFile: () -> Unit) {
    var value by mutableStateOf(initial); private set
    var revision by mutableLongStateOf(0); private set
    var failed by mutableStateOf(false)
    var restorationFailed by mutableStateOf(false)
    var finished = false; private set
    fun update(value: T) { this.value = value; revision++ }
    fun save(value: T = this.value, revision: Long = this.revision): Boolean = finished || persist(value, revision)
    fun finish() { finished = true; clearFile() }
}

@Composable internal fun <T> rememberFollowSavedState(key: String, serializer: KSerializer<T>, initial: () -> T): FollowSavedState<T> {
    val token = rememberSaveable(key) { UUID.randomUUID().toString() }
    val context = LocalContext.current.applicationContext
    val file = remember(token) { FollowFile(context, token) }
    val state = remember(token) {
        val read = runCatching { file.read()?.let { Catalog.json.decodeFromString(serializer, it) } }
        if (read.isFailure) file.markUnread()
        FollowSavedState(read.getOrNull() ?: initial(), { value, revision -> runCatching { file.save(Catalog.json.encodeToString(serializer, value), revision) }.isSuccess }, file::clear)
            .apply { failed = read.isFailure; restorationFailed = read.isFailure }
    }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(state.revision) {
        delay(150); val value = state.value; val version = state.revision
        state.failed = !withContext(Dispatchers.IO) { state.save(value, version) }
    }
    DisposableEffect(lifecycle, state) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_STOP && !state.save()) state.failed = true }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer); state.save() }
    }
    return state
}
