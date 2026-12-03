@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.content.ContextWrapper
import android.os.Bundle
import android.os.Parcel
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.LocalSaveableStateRegistry
import androidx.compose.runtime.saveable.SaveableStateRegistry
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.test.junit4.createComposeRule
import com.ziweiliu.xiaojiudan.data.NavigationSnapshotFile
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.time.ZoneOffset
import java.util.UUID

/** UUID sandbox only: never reads or deletes installed user's drafts. */
class JournalDraftRestorationTest {
    @get:Rule val compose = createComposeRule()
    private lateinit var directory: File
    private lateinit var context: Context
    private val sessions = mutableListOf<JournalDraftSession>()

    @Before fun setUp() {
        val base = androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().targetContext
        directory = File(base.cacheDir, "journal-draft-test-${UUID.randomUUID()}").apply { mkdirs() }
        context = object : ContextWrapper(base) {
            override fun getApplicationContext(): Context = this
            override fun getNoBackupFilesDir() = directory
        }
    }
    @After fun tearDown() {
        compose.runOnIdle { sessions.forEach { it.close() } }
        directory.deleteRecursively()
    }

    @Test fun compositionRecreationCarriesOnlyATokenAndRestoresTheEntireLargeDraft() {
        val visible = mutableStateOf(true)
        var registry = SaveableStateRegistry(null) { true }
        lateinit var active: JournalDraftSession
        compose.setContent {
            if (visible.value) CompositionLocalProvider(LocalContext provides context, LocalSaveableStateRegistry provides registry) {
                active = rememberJournalDraft("large-history") { JournalDraft(title = "Before") }
            }
        }
        compose.waitForIdle()
        compose.waitUntil { active.ready }
        val expected = JournalDraft(title = "Changed", note = "笔记".repeat(50_000),
            tags = List(100) { "$it" + "legacy tag ".repeat(750) }, photoUri = "content://photo/1",
            cameraUri = "content://camera/2", customTag = "待写入", rating = 5, keepTweaks = true,
            adjusting = true, snapshotEdited = true, showDate = true)
        lateinit var saved: Map<String, List<Any?>>
        compose.runOnIdle {
            active.update { expected }; active.flush()
            assertFalse(active.failed)
            saved = registry.performSave()
            assertEquals(1, saved.values.sumOf { it.size })
            val token = saved.values.single().single() as String
            assertEquals(36, token.length)
            val parcel = Parcel.obtain()
            try { parcel.writeBundle(Bundle().apply { putString("journal-draft", token) }); assertTrue(parcel.dataSize() < 512) }
            finally { parcel.recycle() }
            visible.value = false
        }
        compose.waitForIdle()
        compose.runOnIdle { registry = SaveableStateRegistry(saved) { true }; visible.value = true }
        compose.waitForIdle()
        compose.waitUntil { active.ready }
        compose.runOnIdle { assertFalse(active.failed); assertEquals(expected, active.value); active.finish() }
    }

    @Test fun clearingRevokesAnOldWriterAndDoesNotResurrectPrivateDraft() {
        lateinit var session: JournalDraftSession
        val token = UUID.randomUUID().toString()
        compose.runOnIdle { session = JournalDraftSession(context, token, false, JournalDraft(note = "private")); sessions += session }
        compose.waitUntil { session.ready }
        compose.runOnIdle { session.flush(); session.update { it.copy(note = "late write") } }
        NavigationSnapshotFile.clearAll(File(directory, JournalDraftSession.DIRECTORY))
        compose.waitUntil { session.invalidated }
        compose.runOnIdle { session.update { it.copy(note = "must not return") }; session.flush(); session.close() }
        assertFalse(File(directory, JournalDraftSession.DIRECTORY).exists())
    }

    @Test fun unreadRecoveryRemainsOnDiskWhenUserLeaves() {
        val token = UUID.randomUUID().toString()
        val file = File(directory, "${JournalDraftSession.DIRECTORY}/$token.json").apply { parentFile!!.mkdirs(); writeText("unread history") }
        lateinit var session: JournalDraftSession
        compose.runOnIdle { session = JournalDraftSession(context, token, true, JournalDraft()); sessions += session }
        compose.waitUntil { session.ready }
        compose.runOnIdle { assertTrue(session.restorationFailed); session.finish(); session.close() }
        assertEquals("unread history", file.readText())
    }

    @Test fun materialDatePickerAcceptsBothSidesOfItsDefaultYearRange() {
        var years: List<Int> = emptyList()
        compose.setContent {
            years = listOf("1899-06-15T12:00:00Z", "2101-06-15T12:00:00Z").map { value ->
                val date = requireNotNull(journalPickerDate(value, ZoneOffset.UTC))
                val picker = rememberDatePickerState(initialSelectedDateMillis = date.millis, yearRange = date.years)
                assertEquals(date.millis, picker.selectedDateMillis)
                date.date.year
            }
        }
        compose.runOnIdle { assertEquals(listOf(1899, 2101), years) }
    }
}
