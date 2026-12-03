package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.content.ContextWrapper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.NavigationSnapshotFile
import com.ziweiliu.xiaojiudan.scan.*
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.nio.file.Files
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class ScanReviewInteractionTest {
    @get:Rule val compose = createComposeRule()
    private val app: Context get() = ApplicationProvider.getApplicationContext()
    private fun isolated(root: File) = object : ContextWrapper(app) {
        override fun getApplicationContext(): Context = this
        override fun getNoBackupFilesDir(): File = root
        override fun getCacheDir(): File = File(root, "cache").apply { mkdirs() }
    }
    private val gin = Ingredient("gin", "金酒", "Gin", IngredientKind.spirit)

    @Test fun uncertainChoiceAndEditedBrandSurviveNativeSavedStateRestoration() {
        val directory = Files.createTempDirectory(app.cacheDir.toPath(), "scan-review-test-").toFile()
        val context = isolated(directory)
        val initial = ScanDraft(review = ScanReview().append(listOf(LabelMatch("gin", null, "DRY GIN", .4)), emptyList(), listOf("DRY GIN")))
        val id = initial.review.entries.single().id
        var state: ScanSavedState? = null
        var confirmationRequests = 0
        val restoration = StateRestorationTester(compose)
        try {
            restoration.setContent {
                CompositionLocalProvider(LocalContext provides context, LocalWords provides L10n("zh-Hans")) {
                    MenuletTheme("light") {
                        val saved = rememberScanSavedState(initial); state = saved
                        if (!saved.ready) CircularProgressIndicator()
                        else {
                            val row = saved.value.review.entries.single()
                            ScanReviewCard(row, gin, false, true,
                                onChoose = { saved.update(saved.value.copy(review = saved.value.review.edit(id) { it.choosing(gin) })) },
                                onSelect = { selected -> if (!row.confirmed) confirmationRequests++ else saved.update(saved.value.copy(review = saved.value.review.edit(id) { it.copy(selected = selected) })) },
                                onBrand = { brand -> saved.update(saved.value.copy(review = saved.value.review.edit(id) { it.editingBrand(brand) })) }, onRemove = {})
                        }
                    }
                }
            }
            compose.waitUntil(10_000) { state?.ready == true }
            compose.onNodeWithTag("scan-select-$id").assertIsOff().performClick().assertIsOff()
            compose.runOnIdle { assertEquals(1, confirmationRequests) }
            compose.onNodeWithTag("scan-category-$id").performClick()
            compose.onNodeWithTag("scan-select-$id").assertIsOn()
            compose.onNodeWithTag("scan-brand-$id").performTextReplacement("My corrected brand")
            restoration.emulateSavedInstanceStateRestore()
            compose.waitUntil(10_000) { state?.ready == true }
            compose.onNodeWithTag("scan-select-$id").assertIsOn()
            compose.onNodeWithTag("scan-brand-$id").assertTextContains("My corrected brand")
            compose.runOnIdle {
                val row = state!!.value.review.entries.single()
                assertTrue(row.confirmed); assertEquals("My corrected brand", row.brand)
                assertEquals(listOf("DRY GIN"), state!!.value.review.originalLines)
                state!!.finish()
            }
        } finally { compose.runOnIdle { state?.finish() }; directory.deleteRecursively() }
    }

    @Test fun clearDataRevokesAnActiveScanWriterAndLateFlushCannotRecreatePrivateText() {
        val directory = Files.createTempDirectory(app.cacheDir.toPath(), "scan-reset-test-").toFile()
        val context = isolated(directory)
        var state: ScanSavedState? = null
        try {
            compose.runOnIdle { state = ScanSavedState(context, UUID.randomUUID().toString(), false, ScanDraft()) }
            compose.waitUntil(10_000) { state?.ready == true }
            val capture = File(File(context.cacheDir, "exports").apply { mkdirs() }, "scan-${UUID.randomUUID()}.jpg").apply { writeText("private test image") }
            compose.runOnIdle { state!!.update(ScanDraft(paste = "Private raw OCR text", camera = "content://test/exports/${capture.name}")); assertTrue(state!!.save()) }
            val snapshots = File(directory, "navigation-snapshots")
            assertTrue(snapshots.listFiles().orEmpty().isNotEmpty())
            NavigationSnapshotFile.clearAll(snapshots)
            compose.waitUntil(10_000) { state?.invalidated == true }
            compose.runOnIdle { state!!.update(ScanDraft(paste = "Late old write")); assertFalse(state!!.save()); state!!.close() }
            assertFalse(snapshots.exists()); assertFalse(capture.exists())
        } finally { compose.runOnIdle { state?.finish() }; directory.deleteRecursively() }
    }
}
