package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.content.ContextWrapper
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.RecipeSnapshot
import com.ziweiliu.xiaojiudan.data.BackupArchive
import com.ziweiliu.xiaojiudan.data.StorageJson
import kotlinx.coroutines.*
import kotlinx.serialization.json.decodeFromJsonElement
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class NavigationSnapshotsStorageTest {
    private lateinit var directory: File
    private lateinit var context: Context
    private val sessions = mutableListOf<NavigationSnapshots>()

    @Before fun setUp() {
        val base = InstrumentationRegistry.getInstrumentation().targetContext
        directory = File(base.cacheDir, "navigation-test-${UUID.randomUUID()}").apply { mkdirs() }
        context = object : ContextWrapper(base) {
            override fun getApplicationContext(): Context = this
            override fun getNoBackupFilesDir() = directory
        }
    }

    @After fun tearDown() = runBlocking {
        withContext(Dispatchers.Main) { sessions.forEach { it.close() } }
        directory.deleteRecursively()
        Unit
    }

    private suspend fun create(token: String, restoring: Boolean) = withContext(Dispatchers.Main) {
        NavigationSnapshots(context, token, restoring) {}.also { sessions += it }
    }

    private suspend fun awaitReady(value: NavigationSnapshots) = withTimeout(10_000) {
        while (!withContext(Dispatchers.Main) { value.ready }) delay(10)
    }

    @Test fun multiMegabyteHistoricalSnapshotSurvivesFinalFlushAndReopen() = runBlocking {
        val archive = InstrumentationRegistry.getInstrumentation().context.assets.open("backup-interop/ios-schema1-data.json")
            .bufferedReader().use { StorageJson.format.decodeFromString<BackupArchive>(it.readText()) }
        val original = Catalog.json.decodeFromJsonElement<RecipeSnapshot>(archive.journal.single { it.recipeSnapshot != null }.recipeSnapshot!!)
        val large = original.copy(recipe = original.recipe.copy(story = "历史🍸".repeat(400_000)))
        val token = UUID.randomUUID().toString()
        assertEquals(36, token.length) // This is the only value carried in the Activity Bundle.
        val first = create(token, false)
        awaitReady(first)
        withContext(Dispatchers.Main) {
            first["history"] = large
            first["follow"] = original
            first["demo"] = original
            first["log"] = original
            first["beforeTasting"] = original
            first.flush()
            assertFalse(first.error)
            first.close()
        }
        assertTrue(File(directory, "navigation-snapshots/$token.json").length() > 3 * 1024 * 1024)
        val restored = create(token, true)
        awaitReady(restored)
        withContext(Dispatchers.Main) {
            assertFalse(restored.error)
            assertEquals(large, restored["history"])
            assertEquals(original, restored["beforeTasting"])
            assertEquals(original, restored["follow"])
            assertEquals(original, restored["demo"])
            assertEquals(original, restored["log"])
        }
    }

    @Test fun corruptedRestoreReportsErrorAndDiscardPreservesOriginalFile() = runBlocking {
        val token = UUID.randomUUID().toString()
        val file = File(directory, "navigation-snapshots/$token.json").apply { parentFile!!.mkdirs(); writeText("broken private history") }
        val original = file.readBytes()
        val restored = create(token, true)
        awaitReady(restored)
        withContext(Dispatchers.Main) {
            assertTrue(restored.error)
            assertNull(restored["history"])
            restored.flush()
            restored.discard()
            assertFalse(restored.error)
            restored.flush()
        }
        assertArrayEquals(original, file.readBytes())
    }
}
