package com.ziweiliu.xiaojiudan.scan

import android.icu.text.Transliterator
import android.os.Build
import androidx.annotation.RequiresApi
import com.ziweiliu.xiaojiudan.core.Catalog

class AndroidHanNormalizer private constructor(val mode: HanNormalization, private val transform: (String) -> String) {
    fun simplify(text: String): String = transform(text)
    companion object {
        fun create(catalog: Catalog, traditionalTranslations: Map<String, String> = emptyMap()): AndroidHanNormalizer {
            if (Build.VERSION.SDK_INT >= 29) {
                try { return SystemHan.create() } catch (_: IllegalArgumentException) { /* An unavailable transform keeps the exact vocabulary fallback. */ }
            }
            val sourceNames = catalog.ingredients.values.flatMap { listOf(it.name, it.nameEn) + it.aliases } +
                catalog.products.flatMap { listOf(it.brand, it.brandEn) + it.keywords }
            val pairs = sourceNames.distinct().mapNotNull { source ->
                traditionalTranslations[source]?.takeIf { it != source && it.length >= 2 }?.let { it to source }
            }
            val unambiguous = pairs.groupBy { it.first }.mapNotNull { (traditional, entries) ->
                entries.map { it.second }.distinct().singleOrNull()?.let { traditional to it }
            }.toMap()
            val vocabulary = HanVocabulary(unambiguous)
            return AndroidHanNormalizer(HanNormalization.CATALOG_VOCABULARY, vocabulary::simplify)
        }
    }
    @RequiresApi(29)
    private object SystemHan {
        fun create(): AndroidHanNormalizer {
            val transliterator = Transliterator.getInstance("Hant-Hans")
            // ICU documents a mutable transliterator; one adapter may be used from multiple coroutine dispatchers.
            return AndroidHanNormalizer(HanNormalization.SYSTEM_ICU) { text -> synchronized(transliterator) { transliterator.transliterate(text) } }
        }
    }
}

/** API 26–28: only exact translations from the app's catalog, never a guessed character table. */
internal class HanVocabulary(entries: Map<String, String>) {
    private class Node(val children: MutableMap<Char, Node> = mutableMapOf(), var replacement: String? = null)
    private val root = Node()
    init { entries.forEach { (from, to) ->
        if (from.isNotEmpty()) { var node = root; from.forEach { node = node.children.getOrPut(it) { Node() } }; node.replacement = to }
    } }
    fun simplify(text: String): String = buildString {
        var index = 0
        while (index < text.length) {
            var node = root; var end = index; var matchedEnd = index; var replacement: String? = null
            while (end < text.length) {
                node = node.children[text[end]] ?: break
                end++
                node.replacement?.let { replacement = it; matchedEnd = end }
            }
            if (replacement != null) { append(replacement); index = matchedEnd } else append(text[index++])
        }
    }
}
