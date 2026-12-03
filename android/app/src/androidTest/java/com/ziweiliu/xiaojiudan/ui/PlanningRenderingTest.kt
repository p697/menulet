package com.ziweiliu.xiaojiudan.ui

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Color
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.*
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class PlanningRenderingTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val catalog by lazy { Catalog.load(asset("ingredients.json"), asset("products.json"),
        context.assets.list("").orEmpty().filter { it.startsWith("recipes-") && it.endsWith(".json") }.sorted().map(::asset)) }
    private fun asset(name: String) = context.assets.open(name).bufferedReader().use { it.readText() }

    @Test fun fullPartyNoteExportsWithoutCroppingAtChineseEnglishAndRtlLayouts() = runBlocking {
        val chosen = listOf("negroni", "daiquiri", "gin_tonic").mapNotNull(catalog::recipe)
        val plan = PartyPrep.plan(chosen, 23, 3, Pantry(), catalog)
        listOf("zh-Hans", "en", "ar").forEach { language ->
            val tables = context.assets.list("").orEmpty().filter { it == "locale-$language.json" || it == "android-locale-$language.json" }
                .flatMap { Catalog.json.decodeFromString<Map<String, String>>(asset(it)).entries }.associate { it.key to it.value }
            val words = L10n(language, mapOf(language to tables))
            val note = planningPartyNote(plan, PlanningPartyDraft(guests = 23, perGuest = 3, recipeIDs = chosen.map { it.id }, checked = setOf("ice", "prepare")), catalog, words, language == "en")
            val layout = PlanningNoteExporter.layout(context, note, words)
            assertEquals(note.rows.size, layout.rows.size)
            assertTrue(layout.height > layout.rows.sumOf { it.height.toDouble() })
            layout.rows.forEach { row -> assertTrue(row.title.getLineEnd(row.title.lineCount - 1) == row.row.title.length) }
            val file = PlanningNoteExporter.export(context, note, words)
            try {
                val bitmap = requireNotNull(BitmapFactory.decodeFile(file.path))
                try {
                    assertTrue(bitmap.width in 1..880); assertTrue(bitmap.height <= 16000)
                    assertTrue(bitmap.width.toLong() * bitmap.height <= 16_000_000L)
                    assertTrue(bitmap.height > 1000)
                    var footerInk = 0
                    for (y in bitmap.height - 90 until bitmap.height - 10) for (x in 20 until minOf(bitmap.width - 20, 280)) {
                        val pixel = bitmap.getPixel(x, y)
                        if (Color.red(pixel) < 180 && Color.green(pixel) < 180 && Color.blue(pixel) < 180) footerInk++
                    }
                    assertTrue("Complete footer must remain inside image: $language", footerInk > 10)
                } finally { bitmap.recycle() }
            } finally { file.delete() }
        }
    }

    @Test fun checkedMarksChangeTheNativeRasterWithoutChangingQuantities() = runBlocking {
        val row = PlanningNoteRow("冰块", "2.5 kg", "ice")
        val note = PlanningNote("朋友要来", "Friday", listOf(row))
        val first = PlanningNoteExporter.export(context, note, L10n("zh-Hans"))
        val second = PlanningNoteExporter.export(context, note.copy(checked = setOf("ice")), L10n("zh-Hans"))
        try {
            val a = requireNotNull(BitmapFactory.decodeFile(first.path)); val b = requireNotNull(BitmapFactory.decodeFile(second.path))
            try { assertEquals(a.width, b.width); assertEquals(a.height, b.height); assertFalse(a.sameAs(b)) }
            finally { a.recycle(); b.recycle() }
        } finally { first.delete(); second.delete() }
    }
}
