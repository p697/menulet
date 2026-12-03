package com.ziweiliu.xiaojiudan.data

import android.content.Context
import android.content.ContextWrapper
import android.graphics.Bitmap
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/** Cancels at Room's END TRANSACTION boundary, where SQLite may commit before dispatch resumes. */
@RunWith(AndroidJUnit4::class)
class PhotoCommitCancellationTest {
    private lateinit var directory: File
    private lateinit var context: Context
    private lateinit var database: MenuletDatabase
    private lateinit var repository: LocalRepository
    private val armed = AtomicBoolean(false)
    private val inserted = AtomicBoolean(false)
    private val cancellation = AtomicReference<Job?>()
    private val closePreview = AtomicReference<PreparedImport?>()

    @Before fun setUp() {
        val base = InstrumentationRegistry.getInstrumentation().targetContext
        directory = File(base.cacheDir, "photo-cancel-${UUID.randomUUID()}").apply { mkdirs() }
        context = object : ContextWrapper(base) {
            override fun getApplicationContext(): Context = this
            override fun getDatabasePath(name: String) = File(directory, name)
            override fun getFilesDir() = File(directory, "files").apply { mkdirs() }
            override fun getCacheDir() = File(directory, "cache").apply { mkdirs() }
        }
        database = Room.databaseBuilder(context, MenuletDatabase::class.java, "test.db")
            .addMigrations(MenuletDatabase.MIGRATION_1_2)
            .setQueryCallback(RoomDatabase.QueryCallback { sql, _ ->
                if (sql.startsWith("INSERT", ignoreCase = true) && "state_chunks" in sql) inserted.set(true)
                if (sql == "END TRANSACTION" && inserted.get() && armed.compareAndSet(true, false)) {
                    // Simulate the preview disposing while the Room commit is still returning.
                    closePreview.get()?.close()
                    cancellation.get()?.cancel()
                }
            }, { command -> command.run() }).build()
        repository = LocalRepository(context, database) { false }
    }

    @After fun tearDown() { database.close(); directory.deleteRecursively() }

    private fun jpeg(): ByteArray = ByteArrayOutputStream().use { output ->
        Bitmap.createBitmap(2, 2, Bitmap.Config.ARGB_8888).let { bitmap ->
            try { assertTrue(bitmap.compress(Bitmap.CompressFormat.JPEG, 90, output)) } finally { bitmap.recycle() }
        }
        output.toByteArray()
    }

    private suspend fun assertExportable(expected: JournalEntry) {
        val saved = repository.load().journal.single()
        assertEquals(expected.id, saved.id)
        assertNotNull(saved.photo)
        assertTrue(repository.photoFile(saved)!!.exists())
        val zip = repository.exportBackup()
        try { repository.prepareImport(zip.inputStream()).use { assertEquals(1, it.counts.photos) } }
        finally { zip.delete() }
    }

    private fun fixture(): BackupArchive = InstrumentationRegistry.getInstrumentation().context.assets
        .open("backup-interop/ios-schema1-data.json").bufferedReader().use { StorageJson.format.decodeFromString<BackupArchive>(it.readText()) }

    @Test fun cancelledPhotoSaveKeepsCommittedPhotoAndRecord() = runBlocking {
        repository.load() // Open/migrate before arming the transaction boundary.
        val fixture = fixture()
        val keeping = fixture.personalRecipes.single()
        val entry = JournalEntry(title = "After cancellation", recipeSnapshot = fixture.journal.first { it.recipeSnapshot != null }.recipeSnapshot)
        val job = launch(start = CoroutineStart.LAZY) { repository.saveJournal(entry, jpeg().inputStream(), keeping = keeping) }
        cancellation.set(job); armed.set(true)
        job.start(); withTimeout(20_000) { job.join() }
        assertTrue("The test must reach and cancel at END TRANSACTION", job.isCancelled)
        assertExportable(entry)
        assertEquals(keeping, repository.load().personalRecipes.single())
        assertEquals(keeping.id, repository.load().preferredVersions.single().recipe)
        assertEquals(entry.recipeSnapshot, repository.load().journal.single().recipeSnapshot)
    }

    @Test fun cancelledMergeAndDisposedPreviewKeepCommittedPhotos() = runBlocking {
        repository.load()
        val entry = JournalEntry(title = "Imported").let { it.copy(photo = "photos/${it.id}.jpg") }
        val original = File(directory, "photo.jpg").apply { writeBytes(jpeg()) }
        val zip = ByteArrayOutputStream().also { BackupCodec.write(AppState(journal = listOf(entry)), it) { original } }.toByteArray()
        val prepared = repository.prepareImport(zip.inputStream())
        val job = launch(start = CoroutineStart.LAZY) { repository.mergeImport(prepared) }
        closePreview.set(prepared); cancellation.set(job); armed.set(true)
        try {
            job.start(); withTimeout(20_000) { job.join() }
            assertTrue("The test must reach and cancel at END TRANSACTION", job.isCancelled)
            assertFalse("The merge lease should release the disposed preview", prepared.directory.exists())
            assertExportable(entry)
        } finally { prepared.close() }
    }

    @Test fun replacingPhotoUsesNewRevisionAndOnlyThenReclaimsPreviousFile() = runBlocking {
        val first = repository.saveJournal(JournalEntry(title = "Before"), jpeg().inputStream())
        val firstFile = repository.photoFile(first)!!
        val updated = repository.saveJournal(first.copy(title = "After"), jpeg().inputStream())
        assertEquals(first.id, updated.id)
        assertEquals(first.photo, updated.photo)
        assertNotEquals(first.photoRevision, updated.photoRevision)
        assertFalse(firstFile.exists())
        assertTrue(repository.photoFile(updated)!!.exists())
        assertEquals(updated, repository.load().journal.single())
        repository.upsertJournal(updated.copy(note = "Keep photo", photo = null, photoRevision = null))
        val kept = repository.load().journal.single()
        assertEquals(updated.photoRevision, kept.photoRevision)
        assertExportable(kept)
        val keptFile = repository.photoFile(kept)!!
        val removed = repository.saveJournal(kept, removePhoto = true)
        assertNull(removed.photo)
        assertNull(removed.photoRevision)
        assertFalse(keptFile.exists())
        assertEquals(removed, repository.load().journal.single())
    }

    @Test fun databaseFailureDuringReplacementKeepsOldRecordAndPhoto() = runBlocking {
        val original = repository.saveJournal(JournalEntry(title = "Before"), jpeg().inputStream())
        val originalFile = repository.photoFile(original)!!
        val originalBytes = originalFile.readBytes()
        database.openHelper.writableDatabase.execSQL("CREATE TRIGGER reject_state BEFORE INSERT ON state_chunks BEGIN SELECT RAISE(ABORT, 'test rollback'); END")
        try {
            var failure: Exception? = null
            try { repository.saveJournal(original.copy(title = "After"), jpeg().inputStream(), keeping = fixture().personalRecipes.single()) } catch (error: Exception) { failure = error }
            assertNotNull(failure)
            assertEquals(original, repository.load().journal.single())
            assertArrayEquals(originalBytes, originalFile.readBytes())
            assertEquals(listOf(originalFile.name), originalFile.parentFile!!.listFiles()!!.map { it.name })
            assertTrue(repository.load().personalRecipes.isEmpty())
            assertTrue(repository.load().preferredVersions.isEmpty())
        } finally { database.openHelper.writableDatabase.execSQL("DROP TRIGGER reject_state") }
        assertExportable(original)
    }

    @Test fun keptPersonalVersionAndPreferenceCommitWithActualUnchangedTastingSnapshot() = runBlocking {
        val fixture = fixture()
        val actual = fixture.journal.first { it.recipeSnapshot != null }.recipeSnapshot!!
        val keeping = fixture.personalRecipes.single().let { it.copy(recipe = JsonObject(it.recipe + ("name" to JsonPrimitive("Retained version")))) }
        val cocktail = keeping.recipe["cocktailID"]!!.jsonPrimitive.content
        repository.update { it.copy(preferredVersions = listOf(RecipePreferenceRecord(cocktail, "negroni"))) }
        val saved = repository.saveJournal(JournalEntry(title = "Actual drink", recipeSnapshot = actual), jpeg().inputStream(), keeping = keeping)
        val state = repository.load()
        assertEquals(actual, saved.recipeSnapshot)
        assertEquals(saved, state.journal.single())
        assertEquals(keeping, state.personalRecipes.single())
        assertEquals(RecipePreferenceRecord(cocktail, keeping.id, keeping.modifiedAt), state.preferredVersions.single())
        assertExportable(saved)
    }

    @Test fun invalidPhotoOrStateCannotReplaceExistingData() = runBlocking {
        val original = repository.saveJournal(JournalEntry(title = "Before"), jpeg().inputStream())
        val originalFile = repository.photoFile(original)!!
        for ((record, bytes) in listOf(original to byteArrayOf(1, 2, 3), original.copy(note = "x".repeat(100_001)) to jpeg())) {
            var failed = false
            try { repository.saveJournal(record, bytes.inputStream()) } catch (_: BackupException) { failed = true }
            assertTrue(failed)
            assertEquals(original, repository.load().journal.single())
            assertTrue(originalFile.exists())
        }
        assertEquals(listOf(originalFile.name), originalFile.parentFile!!.listFiles()!!.map { it.name })
    }
}
