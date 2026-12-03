package com.ziweiliu.xiaojiudan.data

import android.content.Context
import android.content.ContextWrapper
import androidx.room.Room
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.*
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

/** The free personal recipe limit is enforced by the real repository, and a refused write leaves Room untouched. */
@RunWith(AndroidJUnit4::class)
class PlusRecipeLimitStorageTest {
    private lateinit var directory: File
    private lateinit var database: MenuletDatabase
    private lateinit var repository: LocalRepository
    private var purchased = false

    @Before fun setUp() {
        val base = InstrumentationRegistry.getInstrumentation().targetContext
        directory = File(base.cacheDir, "plus-limit-${UUID.randomUUID()}").apply { mkdirs() }
        val context = object : ContextWrapper(base) {
            override fun getApplicationContext(): Context = this
            override fun getDatabasePath(name: String) = File(directory, name)
            override fun getFilesDir() = File(directory, "files").apply { mkdirs() }
            override fun getCacheDir() = File(directory, "cache").apply { mkdirs() }
            override fun getNoBackupFilesDir() = File(directory, "no-backup").apply { mkdirs() }
        }
        database = Room.databaseBuilder(context, MenuletDatabase::class.java, "test.db").addMigrations(MenuletDatabase.MIGRATION_1_2).build()
        repository = LocalRepository(context, database) { purchased }
    }

    @After fun tearDown() { database.close(); directory.deleteRecursively() }

    private val template: PersonalRecipeRecord by lazy {
        InstrumentationRegistry.getInstrumentation().context.assets.open("backup-interop/ios-schema1-data.json").bufferedReader()
            .use { StorageJson.format.decodeFromString<BackupArchive>(it.readText()) }.personalRecipes.first()
    }
    private fun recipe(suffix: String): PersonalRecipeRecord {
        val id = "personal_${suffix}_${UUID.randomUUID()}"
        return template.copy(id = id, recipe = JsonObject(template.recipe + ("id" to JsonPrimitive(id))))
    }
    private suspend fun save(record: PersonalRecipeRecord) = repository.update { it.withPersonalRecipe(record, preferredFor = null) }
    private suspend fun refused(block: suspend () -> Unit) = try { block(); false } catch (_: PlusRequiredException) { true }

    @Test fun thirdRecipeIsRefusedWholeAndDeletingFreesASlot() = runBlocking {
        val first = recipe("a"); val second = recipe("b")
        save(first); save(second)
        val before = repository.load()
        assertTrue(refused { save(recipe("c")) })
        assertEquals(before, repository.load())
        // Editing a saved recipe never needs Plus.
        save(second.copy(recipe = JsonObject(second.recipe + ("name" to JsonPrimitive("Edited")))))
        assertEquals("Edited", repository.load().personalRecipes.single { it.id == second.id }.recipe["name"]!!.jsonPrimitive.content)
        repository.update { old -> old.copy(personalRecipes = old.personalRecipes.filterNot { it.id == first.id }) }
        save(recipe("d"))
        assertEquals(2, repository.load().personalRecipes.size)
        purchased = true
        save(recipe("e"))
        assertEquals(3, repository.load().personalRecipes.size)
    }

    @Test fun refusedTweaksDoNotSaveTheJournalEntry() = runBlocking {
        save(recipe("a")); save(recipe("b"))
        val before = repository.load()
        val entry = JournalEntry(title = "Kept tweaks")
        assertTrue(refused { repository.saveJournal(entry, keeping = recipe("c")) })
        assertEquals(before, repository.load())
        repository.saveJournal(entry)
        assertEquals(listOf(entry.id), repository.load().journal.map { it.id })
    }
}
