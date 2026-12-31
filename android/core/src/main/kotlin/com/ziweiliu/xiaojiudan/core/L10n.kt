package com.ziweiliu.xiaojiudan.core

import java.text.Normalizer
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor

/** Uses the same Chinese source keys, fallback and cardinal rules as Catalog/Localization.swift. */
class L10n(
    language: String = "zh-Hans",
    private val tables: Map<String, Map<String, String>> = emptyMap(),
    val ounces: Boolean = false,
) {
    val language: String = resolve(listOf(language))
    val locale: Locale = Locale.forLanguageTag(this.language)
    val isChinese: Boolean get() = language.startsWith("zh")
    val isRTL: Boolean get() = language == "ar"
    /** Keep a complete numeric readout in display order, even inside a right-to-left sentence. */
    fun reading(text: String): String = if (isRTL) "\u2066$text\u2069" else text
    val listSeparator: String get() = when (language) { "zh-Hans", "zh-Hant", "ja" -> "、"; "ar" -> "، "; else -> ", " }
    /** Between the parts of one short line. */
    val clauseSeparator: String get() = if (isChinese) "，" else listSeparator
    fun tr(source: String, vararg args: Any?): String = substitute(translate(source), args)
    fun content(source: String): String = Serving.inline(tr(source), ounces, this)
    fun recipeName(recipe: Recipe): String = if (recipe.isPersonal) recipe.name else tr(recipe.name)
    fun ingredientName(ingredient: Ingredient): String = if (ingredient.isCustom) ingredient.name else tr(ingredient.name)
    fun recipeContent(recipe: Recipe, source: String): String = if (recipe.isPersonal) source else content(source)
    fun label(value: Enum<*>): String = tr(EnumLabels.source[value.javaClass.simpleName + "." + value.name] ?: value.name)
    fun plural(source: String, count: Double, formatted: String): String = substitute(translate(source, count), arrayOf(formatted))
    fun count(source: String, count: Int, vararg args: Any?): String = substitute(translate(source, count.toDouble()), arrayOf(count, *args))
    private fun translate(source: String, count: Double? = null): String {
        if (language == "zh-Hans") return source
        fun lookup(lang: String): String? = count?.let { tables[lang]?.get(source + "|" + pluralCategory(it, lang)) } ?: tables[lang]?.get(source)
        return lookup(language) ?: lookup("en") ?: source
    }
    companion object {
        val languages: Map<String, String> = linkedMapOf(
            "en" to "English", "zh-Hans" to "简体中文", "zh-Hant" to "繁體中文", "ja" to "日本語", "ko" to "한국어",
            "de" to "Deutsch", "es" to "Español (España)", "tr" to "Türkçe", "fr-FR" to "Français (France)",
            "pt-BR" to "Português (Brasil)", "ru-RU" to "Русский", "uk-UA" to "Українська", "vi-VN" to "Tiếng Việt",
            "th-TH" to "ไทย", "hi-IN" to "हिन्दी", "es-419" to "Español (Latinoamérica)", "it-IT" to "Italiano",
            "pt-PT" to "Português (Portugal)", "ar" to "العربية",
        )
        fun resolve(preferred: List<String>): String {
            for (raw in preferred) {
                val tag = raw.replace('_', '-')
                if (tag in languages) return tag
                val parts = tag.split('-'); val base = parts.first()
                if (base == "zh") return when { "Hans" in parts -> "zh-Hans"; "Hant" in parts || parts.any { it in setOf("TW", "HK", "MO") } -> "zh-Hant"; else -> "zh-Hans" }
                if (base == "pt") return if ("PT" in parts) "pt-PT" else "pt-BR"
                if (base == "es") return if (parts.size == 1 || "ES" in parts) "es" else "es-419"
                languages.keys.firstOrNull { it.substringBefore('-') == base }?.let { return it }
            }
            return "en"
        }
        private val combiningMarks = Regex("\\p{M}+")
        fun searchKey(text: String): String {
            val trimmed = text.trim()
            if (trimmed.all { it.code < 128 }) return trimmed.lowercase(Locale.ROOT)
            return Normalizer.normalize(Normalizer.normalize(trimmed, Normalizer.Form.NFKC), Normalizer.Form.NFD)
                .replace(combiningMarks, "").lowercase(Locale.ROOT)
        }
        fun decimal(text: String): Double? = buildString {
            text.trim().forEach { char ->
                val digit = Character.digit(char, 10)
                append(when { digit >= 0 -> digit.toString(); char == ',' || char == '٫' -> "."; else -> char.toString() })
            }
        }.toDoubleOrNull()?.takeIf { it.isFinite() }
        fun pluralCategory(count: Double, language: String): String {
            val n = abs(count); val integer = floor(n)
            if (language in setOf("ja", "ko", "zh-Hans", "zh-Hant", "th-TH", "vi-VN")) return "other"
            if (language == "ar") {
                if (n == 0.0) return "zero"; if (n == 1.0) return "one"; if (n == 2.0) return "two"
                if (n == integer) { val tail = (n % 100).toInt(); if (tail in 3..10) return "few"; if (tail in 11..99) return "many" }
                return "other"
            }
            if (language == "ru-RU" || language == "uk-UA") {
                if (n != integer) return "other"
                val last = (n % 10).toInt(); val tail = (n % 100).toInt()
                if (last == 1 && tail != 11) return "one"
                if (last in 2..4 && tail !in 12..14) return "few"
                return "many"
            }
            if (language == "fr-FR" || language == "pt-BR") return if (integer == 0.0 || integer == 1.0) "one" else "other"
            if (language == "hi-IN") return if (integer == 0.0 || n == 1.0) "one" else "other"
            return if (n == 1.0) "one" else "other"
        }
        private val placeholder = Regex("\\{(\\d+)\\}")
        private fun substitute(text: String, arguments: Array<out Any?>): String = placeholder.replace(text) { match ->
            match.groupValues[1].toIntOrNull()?.let { arguments.getOrNull(it)?.toString() } ?: match.value
        }
    }
}
