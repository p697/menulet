package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.data.JournalEntry
import kotlinx.serialization.encodeToString
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset

class JournalDraftTest {
    @Test fun extendedCivilYearRangeIncludesImportedDateWithoutChangingItsValue() {
        for (year in listOf(1, 1899, 1900, 2026, 2100, 2101, 9999)) {
            val source = "%04d-06-15T12:34:56Z".format(year)
            val picker = requireNotNull(journalPickerDate(source, ZoneOffset.UTC))
            assertTrue(year in picker.years)
            assertEquals(year, picker.date.year)
            assertEquals(picker.date, Instant.ofEpochMilli(picker.millis).atZone(ZoneOffset.UTC).toLocalDate())
        }
    }

    @Test fun localCivilDayAndExtremeInstantFallbackPreserveTheStoredDate() {
        val value = "2100-12-31T23:15:00Z"
        assertEquals(2101, journalPickerDate(value, ZoneId.of("Asia/Tokyo"))!!.date.year)
        for (source in listOf("0000-01-01T00:00:00Z", "+10000-01-01T00:00:00Z", Instant.MAX.toString())) {
            assertNull(journalPickerDate(source, ZoneOffset.UTC))
            val draft = JournalDraft.create(JournalEntry(title = "History", date = source), "", emptyList())
            assertEquals(source, draft.date)
            assertEquals(source, draft.initialDate)
            assertEquals(source, draft.dateInput)
        }
    }

    @Test fun largeDraftPreservesAllEditableValuesAcrossSerialization() {
        val source = JournalDraft(note = "记录".repeat(50_000), title = "历史记录", rating = 4,
            tags = List(100) { index -> "$index" + "long legacy tag ".repeat(500) }, customTag = "待加入标签",
            photoUri = "content://test/photo", cameraUri = "content://test/camera", removePhoto = true,
            keepTweaks = true, pickingRecipe = true, adjusting = true, snapshotEdited = true,
            showDate = true, showTime = true, dateInput = "1899-12-31T00:00:00Z")
        val encoded = Catalog.json.encodeToString(source)
        assertTrue(encoded.toByteArray().size > 1_000_000)
        assertEquals(source, Catalog.json.decodeFromString<JournalDraft>(encoded))
    }
}
