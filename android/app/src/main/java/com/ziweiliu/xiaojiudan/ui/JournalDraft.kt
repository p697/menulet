package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.data.JournalEntry
import com.ziweiliu.xiaojiudan.data.nowISO
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.UUID

/** Only the draft file token is saved in the Activity Bundle, including for imported long notes/tags. */
@Serializable internal data class JournalDraft(
    val id: String = UUID.randomUUID().toString().uppercase(),
    val rating: Int = 0,
    val note: String = "",
    val title: String = "",
    val initialDate: String = nowISO(),
    val date: String = initialDate,
    val tags: List<String> = emptyList(),
    val customTag: String = "",
    val photoUri: String? = null,
    val cameraUri: String? = null,
    val removePhoto: Boolean = false,
    val keepTweaks: Boolean = false,
    val pickingRecipe: Boolean = false,
    val adjusting: Boolean = false,
    val snapshotEdited: Boolean = false,
    val versionID: String = "personal_" + UUID.randomUUID().toString(),
    val dateInput: String = date,
    val showDate: Boolean = false,
    val showTime: Boolean = false,
) {
    companion object {
        fun create(existing: JournalEntry?, title: String, tags: List<String>) = JournalDraft(
            id = existing?.id ?: UUID.randomUUID().toString().uppercase(), rating = existing?.rating ?: 0,
            note = existing?.note.orEmpty(), title = existing?.title ?: title,
            initialDate = existing?.date ?: nowISO(), tags = tags,
        )
    }
}

internal data class JournalPickerDate(val date: LocalDate, val millis: Long, val years: IntRange)

/** Material's default 1900..2100 rejects valid imported dates. Wider civil dates keep their year. */
internal fun journalPickerDate(value: String, zone: ZoneId): JournalPickerDate? = runCatching {
    val date = Instant.parse(value).atZone(zone).toLocalDate()
    // Extreme ISO Instants do not fit the platform calendar. The editor offers ISO input for them.
    require(date.year in 1..9999)
    JournalPickerDate(date, date.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
        minOf(1900, date.year)..maxOf(2100, date.year))
}.getOrNull()
