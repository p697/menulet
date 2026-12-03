package com.ziweiliu.xiaojiudan.data

import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.file.Files
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import java.util.concurrent.CancellationException

class BackupCodecTest {
    private val date = "2026-10-23T10:00:00Z"
    private val uuid = "E33729C4-2949-48D9-95E1-26BFC13E4C31"
    private fun archive(state: AppState = AppState()) = StorageJson.format.encodeToString(BackupArchive.from(state)).toByteArray()
    private inline fun temporary(block: (File) -> Unit) {
        val root = Files.createTempDirectory("menulet-backup-test").toFile()
        try { block(root) } finally { root.deleteRecursively() }
    }
    private inline fun fails(reason: BackupFailure, block: () -> Unit) {
        try { block(); fail("Expected backup failure: $reason") } catch (error: BackupException) { assertEquals(reason, error.reason) }
    }
    private fun zip(vararg entries: Pair<String, ByteArray>): ByteArray = ByteArrayOutputStream().also { bytes ->
        ZipOutputStream(bytes).use { zip -> entries.forEach { (name, data) ->
            val entry = ZipEntry(name).apply { method = ZipEntry.STORED; size = data.size.toLong(); compressedSize = size; crc = CRC32().also { it.update(data) }.value }
            zip.putNextEntry(entry); zip.write(data); zip.closeEntry()
        } }
    }.toByteArray()
    private fun prepare(bytes: ByteArray, root: File) = BackupCodec.prepare(ByteArrayInputStream(bytes), root, validatePhoto = { })

    @Test fun readsIOSSchemaOneWithoutAndroidExtensions() {
        val json = """{"schemaVersion":1,"exportedAt":"$date","app":"Menulet 1.0","cabinet":[],"customIngredients":[],"shoppingList":[],"favorites":[{"recipe":"negroni","addedAt":"$date"}],"personalRecipes":[],"preferredVersions":[],"journal":[]}"""
        val parsed = BackupValidation.decode(json.toByteArray())
        assertEquals("negroni", parsed.favorites.single().recipe)
        assertEquals(date, parsed.favorites.single().addedAt)
        assertNull(parsed.androidSettings)
    }

    @Test fun newDatesMatchSwiftISO8601WithoutFractionalSeconds() {
        assertTrue(nowISO().matches(Regex("\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}Z")))
    }

    @Test fun rejectsFutureSchemaAndMissingRequiredArrays() {
        fails(BackupFailure.UNSUPPORTED) { BackupValidation.decode("""{"schemaVersion":999}""".toByteArray()) }
        fails(BackupFailure.INVALID) { BackupValidation.decode("""{"schemaVersion":1}""".toByteArray()) }
    }

    @Test fun zipRoundTripPreservesUUIDDateRecordsAndPhotoBytes() = temporary { root ->
        val photo = File(root, "photo").apply { writeBytes(byteArrayOf(1, 2, 3, 4)) }
        val state = AppState(favorites = listOf(FavoriteRecord("martini", date)),
            cabinet = listOf(CabinetItem("gin", brand = "Local", addedAt = date)),
            journal = listOf(JournalEntry(uuid, title = "我的酒", date = date, note = "记录", photo = "photos/$uuid.jpg")))
        val output = ByteArrayOutputStream(); BackupCodec.write(state, output) { photo }
        prepare(output.toByteArray(), root).use { imported ->
            assertEquals(state, imported.archive.toState())
            assertArrayEquals(photo.readBytes(), imported.photoFiles.getValue(uuid).readBytes())
            assertEquals(1, imported.counts.photos)
        }
    }

    @Test fun supportsIOSSingleRootFolderAndRejectsAmbiguousJSON() = temporary { root ->
        prepare(zip("Menulet-2026-10-23/data.json" to archive()), root).close()
        fails(BackupFailure.INVALID) { prepare(zip("data.json" to archive(), "Other/data.json" to archive()), root) }
        fails(BackupFailure.INVALID) { prepare(zip("one/two/data.json" to archive()), root) }
    }

    @Test fun previewCloseKeepsFilesAliveUntilActiveMergeLeaseCloses() = temporary { root ->
        val prepared = prepare(zip("data.json" to archive()), root)
        val lease = prepared.retain()
        prepared.close()
        prepared.close()
        assertTrue(prepared.directory.exists())
        lease.close()
        lease.close()
        assertFalse(prepared.directory.exists())
        fails(BackupFailure.INVALID) { prepared.retain() }
    }

    @Test fun rejectsTraversalWindowsPathsAndEmptyComponents() = temporary { root ->
        listOf("../data.json", "/data.json", "root/../data.json", "root//data.json", "root\\data.json", "C:/data.json", "root/./data.json").forEach { path ->
            fails(BackupFailure.INVALID) { prepare(zip(path to archive()), root) }
        }
        assertTrue(root.listFiles().orEmpty().isEmpty())
    }

    @Test fun checksCRCSymlinksAndLocalHeaderName() = temporary { root ->
        val original = zip("data.json" to archive())
        val central = original.indices.first { i -> i + 3 < original.size && original[i] == 0x50.toByte() && original[i + 1] == 0x4b.toByte() && original[i + 2] == 1.toByte() && original[i + 3] == 2.toByte() }
        val corrupt = original.copyOf(); corrupt[30 + "data.json".length] = (corrupt[30 + "data.json".length].toInt() xor 1).toByte()
        fails(BackupFailure.INVALID) { prepare(corrupt, root) }
        val link = original.copyOf(); link[central + 41] = 0xa0.toByte()
        fails(BackupFailure.UNSUPPORTED) { prepare(link, root) }
        val mismatched = original.copyOf(); mismatched[30] = 'x'.code.toByte()
        fails(BackupFailure.INVALID) { prepare(mismatched, root) }
    }

    @Test fun boundsExpandedSizesAndJSONDepth() = temporary { root ->
        val bytes = zip("data.json" to archive())
        val central = bytes.indices.first { i -> i + 3 < bytes.size && bytes[i] == 0x50.toByte() && bytes[i + 1] == 0x4b.toByte() && bytes[i + 2] == 1.toByte() && bytes[i + 3] == 2.toByte() }
        val claimed = BackupValidation.MAX_BYTES + 1
        repeat(4) { bytes[central + 24 + it] = (claimed ushr (8 * it)).toByte() }
        fails(BackupFailure.TOO_LARGE) { prepare(bytes, root) }
        fails(BackupFailure.INVALID) { BackupValidation.decode(("[".repeat(129) + "0" + "]".repeat(129)).toByteArray()) }
    }

    @Test fun cancellationDuringCopyClosesInputAndRemovesPreparation() = temporary { root ->
        var closed = false
        val input = object : ByteArrayInputStream(ByteArray(128 * 1024)) {
            override fun close() { closed = true; super.close() }
        }
        var checks = 0
        try {
            BackupCodec.prepare(input, root, validatePhoto = { }, checkActive = {
                if (++checks == 3) throw CancellationException("test cancellation")
            })
            fail("Cancellation must propagate")
        } catch (_: CancellationException) { }
        assertTrue(closed)
        assertTrue(root.listFiles().orEmpty().isEmpty())
    }

    @Test fun cancellationWhileValidatingPhotoRemovesPreparedFiles() = temporary { root ->
        val data = archive(AppState(journal = listOf(JournalEntry(uuid, title = "Drink", photo = "photos/$uuid.jpg"))))
        try {
            BackupCodec.prepare(ByteArrayInputStream(zip("data.json" to data, "photos/$uuid.jpg" to byteArrayOf(1, 2))), root,
                validatePhoto = { throw CancellationException("cancel photo decode") })
            fail("Cancellation must propagate")
        } catch (_: CancellationException) { }
        assertTrue(root.listFiles().orEmpty().isEmpty())
    }

    @Test fun persistentTextLimitsPreventAnUnexportableState() {
        fails(BackupFailure.INVALID) { BackupValidation.validate(BackupArchive.from(AppState(journal = listOf(JournalEntry(uuid, title = "Drink", note = "x".repeat(100_001)))))) }
        fails(BackupFailure.INVALID) { BackupValidation.validate(BackupArchive.from(AppState(customIngredients = listOf(CustomIngredientRecord("custom_a", "x".repeat(1_001), "spirit"))))) }
    }

    @Test fun standaloneJSONReportsMissingPhotosWithoutCreatingData() = temporary { root ->
        val data = archive(AppState(journal = listOf(JournalEntry(uuid, title = "Drink", photo = "photos/$uuid.jpg"))))
        prepare(data, root).use { assertEquals(1, it.missingPhotos); assertTrue(it.photoFiles.isEmpty()) }
        fails(BackupFailure.MISSING_PHOTO) { prepare(zip("data.json" to data), root) }
        assertTrue(root.listFiles().orEmpty().isEmpty())
    }

    @Test fun rejectsDuplicateUUIDsAndCyclicCustomIngredients() {
        val entry = JournalEntry(uuid, title = "Drink")
        fails(BackupFailure.INVALID) { BackupValidation.decode(archive(AppState(journal = listOf(entry, entry.copy(id = uuid.lowercase()))))) }
        val ingredients = listOf(CustomIngredientRecord("custom_a", "A", "spirit", "custom_b"), CustomIngredientRecord("custom_b", "B", "spirit", "custom_a"))
        fails(BackupFailure.INVALID) { BackupValidation.decode(archive(AppState(customIngredients = ingredients))) }
    }

    @Test fun defaultMergeKeepsLocalEditsAndCompletesMissingPhoto() {
        val old = JournalEntry(uuid, title = "Local", note = "Keep me")
        val incoming = old.copy(title = "Imported", note = "Replace?", photo = "photos/$uuid.jpg")
        val local = AppState(journal = listOf(old), favorites = listOf(FavoriteRecord("gin", date)), settings = AppSettings(theme = "dark"))
        val result = StateMerger.merge(local, AppState(journal = listOf(incoming), favorites = listOf(FavoriteRecord("gin", date), FavoriteRecord("rum", date))), setOf(uuid))
        assertEquals("Keep me", result.state.journal.single().note)
        assertEquals("Local", result.state.journal.single().title)
        assertEquals("photos/$uuid.jpg", result.state.journal.single().photo)
        assertEquals(2, result.state.favorites.size)
        assertEquals("dark", result.state.settings.theme)
        assertEquals(result.state, StateMerger.merge(result.state, result.state, setOf(uuid)).state)
    }

    @Test fun mergeChecksCyclesAcrossLocalAndIncomingRecords() {
        val local = AppState(customIngredients = listOf(CustomIngredientRecord("custom_a", "A", "spirit", "custom_b")))
        val incoming = AppState(customIngredients = listOf(CustomIngredientRecord("custom_b", "B", "spirit", "custom_a")))
        fails(BackupFailure.INVALID) { StateMerger.merge(local, incoming) }
    }

    @Test fun unknownRecipePayloadFieldsSurviveRoundTripAndNewerUpdatesAreExplicit() {
        val recipe = buildJsonObject { put("id", "personal_a"); put("name", "Recipe"); put("futureMetadata", "preserve")
            put("items", buildJsonArray { add(buildJsonObject { put("ingredient", "gin"); put("amount", buildJsonObject { put("value", 30); put("unit", "ml") }) }) })
            put("steps", buildJsonArray { add("Mix") }) }
        val old = PersonalRecipeRecord("personal_a", date, recipe)
        val newer = old.copy(modifiedAt = "2026-10-24T00:00:00Z", recipe = JsonObject(recipe + ("name" to JsonPrimitive("Updated"))))
        val local = AppState(personalRecipes = listOf(old)); val incoming = AppState(personalRecipes = listOf(newer))
        assertEquals(old, StateMerger.merge(local, incoming).state.personalRecipes.single())
        assertEquals(newer, StateMerger.merge(local, incoming, updateNewer = true).state.personalRecipes.single())
        assertEquals("preserve", BackupValidation.decode(archive(incoming)).personalRecipes.single().recipe["futureMetadata"]!!.jsonPrimitive.content)
    }
}
