package com.ziweiliu.xiaojiudan.platform

import org.junit.Assert.*
import org.junit.Test

class LanguageSelectionTest {
    @Test fun legacyPreferenceOnlyMigratesOnceAndNeverOverridesAnOSSelection() {
        assertEquals("ja", LanguageSelection.initialSelection(false, "system", "ja"))
        assertEquals("de", LanguageSelection.initialSelection(false, "de", "ja"))
        assertEquals("system", LanguageSelection.initialSelection(true, "system", "ja"))
        assertEquals("ar", LanguageSelection.initialSelection(true, "ar", "ja"))
    }
    @Test fun localeVariantsResolveToTheSameNineteenCatalogLanguages() {
        val cases = mapOf("zh_TW" to "zh-Hant", "zh-Hans-CN" to "zh-Hans", "zh-HK" to "zh-Hant",
            "pt-PT" to "pt-PT", "pt" to "pt-BR", "es-MX" to "es-419", "es-ES" to "es",
            "fr-CA" to "fr-FR", "ru" to "ru-RU", "hi" to "hi-IN", "de-DE" to "de")
        cases.forEach { (tag, expected) -> assertEquals(expected, LanguageSelection.canonical(tag)) }
        assertEquals(19, LanguageSelection.supported.size)
        LanguageSelection.supported.forEach { assertEquals(it, LanguageSelection.canonical(it)) }
    }
    @Test fun emptyAndUnsupportedFrameworkLanguagesDoNotInventAnOverride() {
        assertEquals("system", LanguageSelection.canonical(null))
        assertEquals("system", LanguageSelection.canonical(""))
        assertEquals("system", LanguageSelection.canonical("zz"))
        assertEquals("system", LanguageSelection.initialSelection(false, "system", "obsolete"))
    }
}
