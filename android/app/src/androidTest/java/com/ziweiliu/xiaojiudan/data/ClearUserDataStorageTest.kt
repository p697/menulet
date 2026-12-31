package com.ziweiliu.xiaojiudan.data

import com.ziweiliu.xiaojiudan.core.*
import android.content.Context
import android.content.ContextWrapper
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.*
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/** Uses a UUID test directory and pref names; never clears installed user's menulet.db or drafts. */
@RunWith(AndroidJUnit4::class)
class ClearUserDataStorageTest {
    private lateinit var directory: File
    private lateinit var context: Context
    private lateinit var repository: LocalRepository
    private lateinit var database: MenuletDatabase
    private val cancellation = AtomicReference<Job?>()
    private val armed = AtomicBoolean(false)
    private val inserted = AtomicBoolean(false)

    @Before fun setUp() {
        val base = InstrumentationRegistry.getInstrumentation().targetContext
        directory = File(base.cacheDir, "clear-user-data-${UUID.randomUUID()}").apply { mkdirs() }
        context = object : ContextWrapper(base) {
            override fun getApplicationContext(): Context = this
            override fun getDatabasePath(name: String) = File(directory, name)
            override fun getFilesDir() = File(directory, "files").apply { mkdirs() }
            override fun getCacheDir() = File(directory, "cache").apply { mkdirs() }
            override fun getNoBackupFilesDir() = File(directory, "no-backup").apply { mkdirs() }
            override fun getSharedPreferences(name: String, mode: Int) = base.getSharedPreferences("${directory.name}-$name", mode)
        }
        database = Room.databaseBuilder(context, MenuletDatabase::class.java, "test.db")
            .addMigrations(MenuletDatabase.MIGRATION_1_2)
            .setQueryCallback(RoomDatabase.QueryCallback { sql, _ ->
                if (armed.get() && sql.startsWith("INSERT", true) && "state_chunks" in sql) inserted.set(true)
                if (sql == "END TRANSACTION" && inserted.get() && armed.compareAndSet(true, false)) cancellation.get()?.cancel()
            }, { command -> command.run() }).build()
        repository = LocalRepository(context, database)
    }

    @After fun tearDown() {
        database.close()
        val base = InstrumentationRegistry.getInstrumentation().targetContext
        listOf("recipe-search-history", "party_planning", "unrelated-prefs").forEach { base.deleteSharedPreferences("${directory.name}-$it") }
        directory.deleteRecursively()
    }

    private suspend fun seed(): AppState {
        repository.prepareImport(InstrumentationRegistry.getInstrumentation().context.assets.open("backup-interop/ios-schema1-complete.zip")).use { repository.mergeImport(it) }
        repository.updateSettings(AppSettings(language = "ja", theme = "dark", defaultMenusSeeded = false))
        File(context.noBackupFilesDir, "recipe-editor-drafts/draft.json").apply { parentFile!!.mkdirs(); writeText("private recipe draft") }
        File(context.noBackupFilesDir, "navigation-snapshots/history.json").apply { parentFile!!.mkdirs(); writeText("private history") }
        File(context.noBackupFilesDir, "follow-drafts/draft.json").apply { parentFile!!.mkdirs(); writeText("private follow draft") }
        File(context.noBackupFilesDir, "app-language-handoff-v1").writeText("1")
        File(context.filesDir, "exported.zip").writeText("previously exported file")
        File(context.filesDir, "photos/orphan.jpg").writeText("unreferenced old revision")
        context.getSharedPreferences("recipe-search-history", Context.MODE_PRIVATE).edit().putString("queries", "[\"negroni\"]").commit()
        context.getSharedPreferences("party_planning", Context.MODE_PRIVATE).edit().putString("draft", "private plan").commit()
        repository.notes.setPick(DailyPick(Day(2026, 12, 30), "negroni", DailyReason.Known))
        repository.notes.repaint(MonthPage(2026, 12), MenuPosterStyle.lily)
        repository.notes.setNight(PartyNight(DrinkMenu.create("Tonight")))
        context.getSharedPreferences("unrelated-prefs", Context.MODE_PRIVATE).edit().putString("keep", "yes").commit()
        return repository.load()
    }

    private suspend fun assertCleared(previous: AppState) {
        assertEquals(clearedUserData(previous), repository.load())
        assertFalse(File(context.filesDir, "photos").exists())
        assertFalse(File(context.noBackupFilesDir, "recipe-editor-drafts").exists())
        assertFalse(File(context.noBackupFilesDir, "navigation-snapshots").exists())
        assertFalse(File(context.noBackupFilesDir, "follow-drafts").exists())
        assertEquals("1", File(context.noBackupFilesDir, "app-language-handoff-v1").readText())
        assertEquals("previously exported file", File(context.filesDir, "exported.zip").readText())
        assertTrue(context.getSharedPreferences("recipe-search-history", Context.MODE_PRIVATE).all.isEmpty())
        assertTrue(context.getSharedPreferences("party_planning", Context.MODE_PRIVATE).all.isEmpty())
        assertTrue(context.getSharedPreferences(LocalNotes.FILE, Context.MODE_PRIVATE).all.isEmpty())
        assertTrue(repository.notes.night.value == null && repository.notes.pick.value == null && repository.notes.monthStyles.value.isEmpty())
        assertEquals("yes", context.getSharedPreferences("unrelated-prefs", Context.MODE_PRIVATE).getString("keep", null))
    }

    @Test fun clearsAllEightCollectionsPhotosAndDraftsButKeepsSettingsAndExports() = runBlocking {
        val previous = seed()
        repository.clearUserData()
        assertCleared(previous)
        repository.clearUserData()
        assertCleared(previous)
    }

    @Test fun sqliteFailureKeepsEveryRecordPhotoAndDraft() = runBlocking {
        val previous = seed()
        val photo = repository.photoFile(previous.journal.single { it.photo != null })!!
        val bytes = photo.readBytes()
        database.openHelper.writableDatabase.execSQL("CREATE TRIGGER reject_clear BEFORE INSERT ON state_chunks BEGIN SELECT RAISE(ABORT, 'test rollback'); END")
        try {
            var failed = false
            try { repository.clearUserData() } catch (_: Exception) { failed = true }
            assertTrue(failed)
            assertEquals(previous, repository.load())
            assertArrayEquals(bytes, photo.readBytes())
            assertTrue(File(context.noBackupFilesDir, "recipe-editor-drafts/draft.json").exists())
            assertTrue(File(context.noBackupFilesDir, "navigation-snapshots/history.json").exists())
            assertTrue(File(context.noBackupFilesDir, "follow-drafts/draft.json").exists())
            assertEquals("private plan", context.getSharedPreferences("party_planning", Context.MODE_PRIVATE).getString("draft", null))
            assertTrue(File(context.filesDir, "photos/orphan.jpg").exists())
            assertEquals("[\"negroni\"]", context.getSharedPreferences("recipe-search-history", Context.MODE_PRIVATE).getString("queries", null))
        } finally { database.openHelper.writableDatabase.execSQL("DROP TRIGGER reject_clear") }
    }

    @Test fun cancellationAtCommitStillFinishesPhotoAndDraftCleanup() = runBlocking {
        val previous = seed()
        val job = launch(start = CoroutineStart.LAZY) { repository.clearUserData() }
        cancellation.set(job); armed.set(true)
        job.start(); withTimeout(20_000) { job.join() }
        assertTrue("Must cancel exactly at the write commit", job.isCancelled)
        assertCleared(previous)
    }

    @Test fun cancelledBeforeStartingDoesNotClearAnything() = runBlocking {
        val previous = seed()
        val job = launch(start = CoroutineStart.LAZY) { repository.clearUserData() }
        job.cancel(); job.join()
        assertEquals(previous, repository.load())
        assertTrue(File(context.noBackupFilesDir, "recipe-editor-drafts/draft.json").exists())
        assertTrue(File(context.noBackupFilesDir, "navigation-snapshots/history.json").exists())
        assertTrue(File(context.noBackupFilesDir, "follow-drafts/draft.json").exists())
        assertEquals("private plan", context.getSharedPreferences("party_planning", Context.MODE_PRIVATE).getString("draft", null))
        assertTrue(File(context.filesDir, "photos/orphan.jpg").exists())
        assertEquals("[\"negroni\"]", context.getSharedPreferences("recipe-search-history", Context.MODE_PRIVATE).getString("queries", null))
    }
}
