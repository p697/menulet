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

/** Personal recipes are part of the free app: the real repository keeps as many as are written, and never asks Google Play. */
@RunWith(AndroidJUnit4::class)
class PersonalRecipeStorageTest {
    private lateinit var directory: File
    private lateinit var database: MenuletDatabase
    private lateinit var repository: LocalRepository

    @Before fun setUp() {
        val base = InstrumentationRegistry.getInstrumentation().targetContext
        directory = File(base.cacheDir, "personal-recipes-${UUID.randomUUID()}").apply { mkdirs() }
        val context = object : ContextWrapper(base) {
            override fun getApplicationContext(): Context = this
            override fun getDatabasePath(name: String) = File(directory, name)
            override fun getFilesDir() = File(directory, "files").apply { mkdirs() }
            override fun getCacheDir() = File(directory, "cache").apply { mkdirs() }
            override fun getNoBackupFilesDir() = File(directory, "no-backup").apply { mkdirs() }
        }
        database = Room.databaseBuilder(context, MenuletDatabase::class.java, "test.db").addMigrations(MenuletDatabase.MIGRATION_1_2).build()
        repository = LocalRepository(context, database)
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

    @Test fun aThirdRecipeIsKeptLikeTheFirst() = runBlocking {
        val recipes = listOf("a", "b", "c", "d").map(::recipe)
        recipes.forEach { save(it) }
        assertEquals(recipes, repository.load().personalRecipes)
        save(recipes[2].copy(recipe = JsonObject(recipes[2].recipe + ("name" to JsonPrimitive("Edited")))))
        assertEquals("Edited", repository.load().personalRecipes.single { it.id == recipes[2].id }.recipe["name"]!!.jsonPrimitive.content)
    }

    @Test fun keptTweaksAreSavedWithTheirEntry() = runBlocking {
        save(recipe("a")); save(recipe("b"))
        val entry = JournalEntry(title = "Kept tweaks")
        val version = recipe("c")
        repository.saveJournal(entry, keeping = version)
        assertEquals(listOf(entry.id), repository.load().journal.map { it.id })
        assertTrue(version in repository.load().personalRecipes)
    }
}
