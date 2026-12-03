package com.ziweiliu.xiaojiudan.data

import android.content.Context
import android.content.ContextWrapper
import android.database.sqlite.SQLiteDatabase
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.encodeToString
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

/** All databases and files live in a unique test directory, never the installed user's menulet.db. */
@RunWith(AndroidJUnit4::class)
class LargeStateStorageTest {
    private lateinit var directory: File
    private lateinit var context: Context
    private var database: MenuletDatabase? = null

    @Before fun setUp() {
        val base = InstrumentationRegistry.getInstrumentation().targetContext
        directory = File(base.cacheDir, "storage-regression-${UUID.randomUUID()}").apply { mkdirs() }
        context = object : ContextWrapper(base) {
            override fun getApplicationContext(): Context = this
            override fun getDatabasePath(name: String): File = File(directory, name)
            override fun getFilesDir(): File = File(directory, "files").apply { mkdirs() }
            override fun getCacheDir(): File = File(directory, "cache").apply { mkdirs() }
        }
    }

    @After fun tearDown() {
        database?.close()
        directory.deleteRecursively()
    }

    private fun open(name: String = "test.db"): LocalRepository {
        val db = MenuletDatabase.create(context, name)
        database = db
        return LocalRepository(context, db) { false }
    }

    private fun largeState() = AppState(journal = List(48) { index ->
        JournalEntry(id = UUID.nameUUIDFromBytes("entry-$index".toByteArray()).toString(),
            title = "酒与回忆 $index", note = "酒🍸".repeat(10_000), date = "2026-10-23T12:00:00Z")
    })

    @Test fun largeWriteEmitsCompleteSnapshotAndSurvivesReopening() = runBlocking {
        val expected = largeState()
        assertTrue(StorageJson.format.encodeToString(expected).toByteArray().size > 3 * 1024 * 1024)
        val repository = open()
        assertEquals(AppState(), repository.load())
        val observed = async(start = CoroutineStart.UNDISPATCHED) {
            withTimeout(20_000) { repository.state.first { it.journal.isNotEmpty() } }
        }
        repository.update { expected }
        assertEquals(expected, observed.await())
        assertEquals(expected, repository.load())
        val chunks = database!!.stateDao().read()
        assertTrue(chunks.size > 1)
        assertTrue(chunks.all { it.payload.toByteArray().size <= StatePayloadChunks.MAX_UTF8_BYTES })
        assertTrue(chunks.none { it.payload.lastOrNull()?.isHighSurrogate() == true || it.payload.firstOrNull()?.isLowSurrogate() == true })
        database!!.close()
        assertEquals(expected, open().load())
    }

    @Test fun largeSchemaOneImportLoadsAndExportsWithoutLoss() = runBlocking {
        val expected = largeState()
        val bytes = StorageJson.format.encodeToString(BackupArchive.from(expected)).toByteArray()
        assertTrue(bytes.size > 3 * 1024 * 1024)
        val repository = open()
        repository.prepareImport(bytes.inputStream()).use { repository.mergeImport(it) }
        assertEquals(expected.journal, repository.load().journal)
        assertEquals(expected.journal, repository.state.first().journal)
        val zip = repository.exportBackup()
        try {
            repository.prepareImport(zip.inputStream()).use { assertEquals(expected.journal, it.archive.journal) }
        } finally { zip.delete() }
        database!!.close()
        assertEquals(expected.journal, open().load().journal)
    }

    @Test fun versionOneLargeRowMigratesInsideSqlWithoutReadingWholeRow() = runBlocking {
        val expected = largeState()
        SQLiteDatabase.openOrCreateDatabase(context.getDatabasePath("test.db"), null).use { legacy ->
            legacy.execSQL("CREATE TABLE app_state (id INTEGER NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(id))")
            legacy.execSQL("INSERT INTO app_state(id, payload) VALUES (1, ?)", arrayOf(StorageJson.format.encodeToString(expected)))
            legacy.version = 1
        }
        val repository = open()
        assertEquals(expected, repository.load())
        assertEquals(expected, repository.state.first())
        assertTrue(database!!.stateDao().read().all { it.payload.toByteArray().size <= StatePayloadChunks.MAX_UTF8_BYTES })
        repository.update { it.copy(settings = it.settings.copy(theme = "dark")) }
        database!!.close()
        assertEquals(expected.copy(settings = expected.settings.copy(theme = "dark")), open().load())
    }

    @Test fun failedChunkReplacementRollsBackAndEmptyStatePersists() = runBlocking {
        val repository = open()
        val expected = largeState()
        repository.update { expected }
        var failed = false
        try {
            // Failure occurs after DELETE and the first INSERT, exercising the actual transaction.
            database!!.stateDao().replace(listOf(StateChunk(0, "incomplete"), StateChunk(0, "duplicate")))
        } catch (_: Exception) { failed = true }
        assertTrue(failed)
        assertEquals(expected, repository.load())
        assertEquals(expected, repository.state.first())
        repository.update { AppState() }
        assertEquals(AppState(), repository.load())
        database!!.close()
        assertEquals(AppState(), open().load())
    }

    @Test fun emptyVersionOneDatabaseMigratesToEmptyState() = runBlocking {
        SQLiteDatabase.openOrCreateDatabase(context.getDatabasePath("test.db"), null).use { legacy ->
            legacy.execSQL("CREATE TABLE app_state (id INTEGER NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(id))")
            legacy.version = 1
        }
        assertEquals(AppState(), open().load())
    }

    @Test fun legacyOversizeStateAllowsSettingsAndProgressiveDeletionButNotMixedGrowth() = runBlocking {
        val repository = open()
        val note = "x".repeat(99_500)
        val legacy = AppState(journal = List(171) { index -> JournalEntry(title = "Entry $index", note = note) })
        val json = StorageJson.format.encodeToString(legacy)
        assertTrue(json.toByteArray().size > BackupValidation.MAX_JSON_BYTES)
        database!!.stateDao().replace(StatePayloadChunks.split(json).mapIndexed(::StateChunk))
        repository.updateSettings(legacy.settings.copy(language = "en"))
        assertEquals("en", repository.load().settings.language)
        repository.deleteJournal(legacy.journal.last().id)
        assertEquals(170, repository.load().journal.size)
        var failed = false
        try {
            repository.update { old -> old.copy(journal = old.journal.dropLast(1).mapIndexed { i, row -> if (i == 0) row.copy(note = note + "more") else row }) }
        } catch (_: BackupException) { failed = true }
        assertTrue(failed)
        assertEquals(170, repository.load().journal.size)
        repository.update { it.copy(journal = it.journal.take(168)) }
        val zip = repository.exportBackup()
        try { repository.prepareImport(zip.inputStream()).use { assertEquals(168, it.counts.journal) } }
        finally { zip.delete() }
    }

    @Test fun legacyMissingPhotoAllowsSettingsAndRemovingOnlyTheMissingReference() = runBlocking {
        val repository = open()
        val missing = JournalEntry(title = "Missing photo").let { it.copy(photo = "photos/${it.id}.jpg") }
        val legacy = AppState(journal = listOf(missing))
        database!!.stateDao().replace(StatePayloadChunks.split(StorageJson.format.encodeToString(legacy)).mapIndexed(::StateChunk))
        repository.updateSettings(legacy.settings.copy(language = "ja"))
        assertEquals("ja", repository.load().settings.language)
        assertEquals(missing, repository.load().journal.single())
        repository.saveJournal(missing, removePhoto = true)
        assertNull(repository.load().journal.single().photo)
        val zip = repository.exportBackup()
        try { repository.prepareImport(zip.inputStream()).close() } finally { zip.delete() }
    }
}
