package com.ziweiliu.xiaojiudan.data

import kotlinx.serialization.encodeToString
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.io.RandomAccessFile
import java.nio.file.Files
import java.util.UUID

class BackupFootprintTest {
    private fun entry(index: Int, note: String = "", photo: Boolean = false): JournalEntry {
        val id = UUID.nameUUIDFromBytes("footprint-$index".toByteArray()).toString()
        return JournalEntry(id, title = "Drink", date = "2026-10-23T10:00:00Z", note = note,
            photo = if (photo) "photos/$id.jpg" else null)
    }
    private fun tooLarge(block: () -> Unit) {
        try { block(); fail("Expected export capacity rejection") }
        catch (error: BackupException) { assertEquals(BackupFailure.TOO_LARGE, error.reason) }
    }

    @Test fun acceptsExactlySixteenMiBJSONAndRejectsOneByteOver() {
        val base = AppState(journal = List(168) { entry(it, "x".repeat(99_500)) } + entry(168))
        val baseSize = StorageJson.format.encodeToString(BackupArchive.from(base)).toByteArray().size
        val remaining = BackupValidation.MAX_JSON_BYTES.toInt() - baseSize
        assertTrue(remaining in 1..99_999)
        val exact = base.copy(journal = base.journal.dropLast(1) + entry(168, "x".repeat(remaining)))
        assertEquals(BackupValidation.MAX_JSON_BYTES.toInt(), BackupCodec.validateExport(exact) { null }.size)
        val over = exact.copy(journal = exact.journal.dropLast(1) + exact.journal.last().copy(note = "x".repeat(remaining + 1)))
        tooLarge { BackupCodec.validateExport(over) { null } }
    }

    @Test fun photosCountTowardExpandedArchiveLimitBeforeAnyCopy() {
        val root = Files.createTempDirectory("menulet-footprint").toFile()
        try {
            val sparse = File(root, "large.jpg")
            RandomAccessFile(sparse, "rw").use { it.setLength(BackupValidation.MAX_PHOTO_BYTES) }
            val fitting = AppState(journal = List(15) { entry(it, photo = true) })
            BackupCodec.validateExport(fitting) { sparse }
            tooLarge { BackupCodec.validateExport(fitting.copy(journal = fitting.journal + entry(15, photo = true))) { sparse } }
        } finally { root.deleteRecursively() }
    }

    @Test fun exportedEntryCountMustAlsoFitTheImporter() {
        val state = AppState(journal = List(9_999) { entry(it, photo = true) })
        tooLarge { BackupCodec.validateExport(state) { error("Must reject before reading photos") } }
    }
}
