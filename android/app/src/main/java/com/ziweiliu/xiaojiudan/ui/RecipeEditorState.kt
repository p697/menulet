package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.util.AtomicFile
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.ziweiliu.xiaojiudan.core.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import java.io.File
import java.io.ByteArrayOutputStream
import java.util.UUID

@Serializable private data class RecipeEditorSavedSession(val baseline: RecipeEditorDraft, val draft: RecipeEditorDraft)

/** Only a small token goes in the Activity Bundle; long drafts stay in app-private non-backup storage. */
private class RecipeEditorDraftFile(context: Context, token: String) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "recipe-editor-drafts/$token.json"))
    private var revision = -1L
    private var closed = false
    private var unreadProtected = true
    @Synchronized fun read(): RecipeEditorSavedSession? {
        if (!file.baseFile.exists() && !File(file.baseFile.path + ".bak").exists()) return null
        return file.openRead().use { stream ->
            val output = ByteArrayOutputStream(); val buffer = ByteArray(8192)
            while (true) { val count = stream.read(buffer); if (count < 0) break; require(output.size() + count <= 2_000_000); output.write(buffer, 0, count) }
            val bytes = output.toByteArray()
            Catalog.json.decodeFromString<RecipeEditorSavedSession>(bytes.toString(Charsets.UTF_8))
        }
    }
    @Synchronized fun write(value: RecipeEditorSavedSession, version: Long) {
        if (closed || version < revision) return
        check(unreadProtected) { "Unread recovery file must be preserved before replacing it" }
        val bytes = Catalog.json.encodeToString(value).toByteArray()
        require(bytes.size <= 2_000_000)
        file.baseFile.parentFile?.mkdirs()
        val output = file.startWrite()
        try { output.write(bytes); file.finishWrite(output); revision = version }
        catch (error: Exception) { file.failWrite(output); throw error }
    }
    @Synchronized fun clear() { closed = true; if (unreadProtected) file.delete() }
    @Synchronized fun preserveUnread() {
        unreadProtected = false
        if (file.baseFile.exists()) file.baseFile.copyTo(File(file.baseFile.path + ".unread"), overwrite = true)
        val backup = File(file.baseFile.path + ".bak")
        if (backup.exists()) backup.copyTo(File(backup.path + ".unread"), overwrite = true)
        unreadProtected = true
    }
}

@Stable internal class RecipeEditorSession internal constructor(
    val baseline: RecipeEditorDraft, initial: RecipeEditorDraft,
    private val save: (RecipeEditorDraft, Long) -> Boolean, private val clear: () -> Unit,
) {
    var draft by mutableStateOf(initial); private set
    var revision by mutableLongStateOf(0L); private set
    var recoveryFailed by mutableStateOf(false)
    var restorationFailed by mutableStateOf(false)
    var finished by mutableStateOf(false); private set
    val changed: Boolean get() = draft != baseline
    fun update(value: RecipeEditorDraft) { draft = value; revision++ }
    fun persist(snapshot: RecipeEditorDraft = draft, version: Long = revision): Boolean = if (finished) true else save(snapshot, version)
    fun finish() { finished = true; clear() }
}

@Composable internal fun rememberRecipeEditorSession(source: Recipe?, catalog: Catalog, words: L10n): RecipeEditorSession {
    val context = LocalContext.current.applicationContext
    val token = rememberSaveable(source?.id) { UUID.randomUUID().toString() }
    val file = remember(token) { RecipeEditorDraftFile(context, token) }
    val session = remember(token) {
        val loaded = runCatching(file::read)
        if (loaded.isFailure) runCatching(file::preserveUnread)
        val initial = loaded.getOrNull() ?: (source?.let { RecipeEditorDraft.from(it, catalog, words) } ?: RecipeEditorDraft.create(words)).let { RecipeEditorSavedSession(it, it) }
        RecipeEditorSession(initial.baseline, initial.draft, save = { draft, revision ->
            runCatching { file.write(RecipeEditorSavedSession(initial.baseline, draft), revision) }.isSuccess
        }, clear = file::clear).apply { restorationFailed = loaded.isFailure }
    }
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(session.revision) {
        delay(200)
        val draft = session.draft; val revision = session.revision
        session.recoveryFailed = !withContext(Dispatchers.IO) { session.persist(draft, revision) }
    }
    DisposableEffect(lifecycle, session) {
        val observer = LifecycleEventObserver { _, event -> if (event == Lifecycle.Event.ON_STOP && !session.persist()) session.recoveryFailed = true }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer); session.persist() }
    }
    return session
}
