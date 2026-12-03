package com.ziweiliu.xiaojiudan.data

import android.content.Context
import android.content.ContextWrapper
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

/** Fixture is generated and validated using the original Swift DTO, ZIP writer and DataImport.read. */
@RunWith(AndroidJUnit4::class)
class IOSBackupInteropTest {
    private lateinit var directory: File
    private lateinit var repository: LocalRepository
    private lateinit var database: MenuletDatabase
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()

    @Before fun setUp() {
        val base = instrumentation.targetContext
        directory = File(base.cacheDir, "ios-interop-${UUID.randomUUID()}").apply { mkdirs() }
        val context = object : ContextWrapper(base) {
            override fun getApplicationContext(): Context = this
            override fun getDatabasePath(name: String) = File(directory, name)
            override fun getFilesDir() = File(directory, "files").apply { mkdirs() }
            override fun getCacheDir() = File(directory, "cache").apply { mkdirs() }
        }
        database = MenuletDatabase.create(context, "interop.db")
        repository = LocalRepository(context, database) { false }
    }

    @After fun tearDown() { database.close(); directory.deleteRecursively() }

    @Test fun swiftArchiveImportsAllEntitiesAndExportsForOriginalSwiftValidation() = runBlocking {
        val fixture = "backup-interop/ios-schema1-complete.zip"
        repository.prepareImport(instrumentation.context.assets.open(fixture)).use { prepared ->
            assertEquals(ImportCounts(cabinet = 1, ingredients = 1, shopping = 1, favorites = 1, recipes = 1,
                preferences = 1, journal = 2, photos = 1, menus = 1, defaultMenuDeletions = 1), prepared.counts)
            assertEquals(0, prepared.missingPhotos)
            repository.mergeImport(prepared)
            assertEquals(0, repository.mergeImport(prepared).total)
            val expected = prepared.archive.toState()
            val actual = repository.load()
            // Physical revision is Android-only; all schema-1 business fields remain identical.
            assertEquals(expected, actual.copy(journal = actual.journal.map { it.copy(photoRevision = null) }))
            val historical = actual.journal.single { it.recipeSnapshot != null }
            assertArrayEquals(prepared.photoFiles.getValue(historical.id.uppercase()).readBytes(), repository.photoFile(historical)!!.readBytes())
            assertEquals(3, historical.recipeSnapshot!!["servings"]!!.jsonPrimitive.int)
            assertEquals("negroni", historical.recipeSnapshot!!["baseline"]!!.jsonObject["recipe"]!!.jsonObject["id"]!!.jsonPrimitive.content)
            assertTrue(actual.shoppingList.single().storedReason!!.startsWith("menulet:reason:v1:"))
            assertTrue(historical.storedTags!!.all { it.startsWith("menulet:tag:v1:") })
            val design = actual.drinkMenus.single()["design"]!!.jsonObject
            assertEquals(1, design["stickers"]!!.jsonArray.single().jsonObject["page"]!!.jsonPrimitive.int)
            val outputDirectory = File(instrumentation.targetContext.filesDir, "schema-interop").apply { mkdirs() }
            val output = File(outputDirectory, "android-roundtrip.zip")
            output.outputStream().use { repository.exportBackup(it) }
            repository.prepareImport(output.inputStream()).use { reimported ->
                assertEquals(actual, reimported.archive.toState())
                assertEquals(1, reimported.counts.photos)
            }
            println("ANDROID_SWIFT_SCHEMA_ROUNDTRIP=${output.absolutePath}")
        }
    }

    @Test fun swiftJSONWarnsAboutPhotoThenZIPAddsItWithoutOverwritingNotes() = runBlocking {
        repository.prepareImport(instrumentation.context.assets.open("backup-interop/ios-schema1-data.json")).use { json ->
            assertEquals(1, json.missingPhotos)
            repository.mergeImport(json)
        }
        val entry = repository.load().journal.single { it.recipeSnapshot != null }
        assertNull(entry.photo)
        repository.saveJournal(entry.copy(note = "Android local note stays"))
        repository.prepareImport(instrumentation.context.assets.open("backup-interop/ios-schema1-complete.zip")).use { zip ->
            assertEquals(1, repository.mergeImport(zip).photos)
        }
        val restored = repository.load().journal.single { it.id == entry.id }
        assertEquals("Android local note stays", restored.note)
        assertNotNull(restored.photo)
        assertTrue(repository.photoFile(restored)!!.isFile)
    }
}
