package com.ziweiliu.xiaojiudan.platform

import java.util.Locale

/** IDs match Catalog/L10n and locale_config.xml. The empty framework list means system. */
internal object LanguageSelection {
    val supported = setOf("en", "zh-Hans", "zh-Hant", "ja", "ko", "de", "es", "tr", "fr-FR", "pt-BR",
        "ru-RU", "uk-UA", "vi-VN", "th-TH", "hi-IN", "es-419", "it-IT", "pt-PT", "ar")

    fun canonical(tag: String?): String {
        if (tag.isNullOrBlank() || tag == "system") return "system"
        val locale = Locale.forLanguageTag(tag.replace('_', '-'))
        val normalized = locale.toLanguageTag()
        if (normalized in supported) return normalized
        return when (locale.language) {
            "zh" -> if (locale.script == "Hant" || locale.country in setOf("TW", "HK", "MO")) "zh-Hant" else "zh-Hans"
            "es" -> if (locale.country.isBlank() || locale.country == "ES") "es" else "es-419"
            "pt" -> if (locale.country == "PT") "pt-PT" else "pt-BR"
            else -> supported.firstOrNull { it.substringBefore('-') == locale.language } ?: "system"
        }
    }

    fun initialSelection(migrated: Boolean, framework: String, legacy: String): String =
        if (!migrated && framework == "system" && legacy in supported) legacy else framework
}
