package com.ziweiliu.xiaojiudan.core

import kotlin.test.Test
import kotlin.test.assertTrue

class EnumLabelsTest {
    /** A chip must never show a raw key such as "spirit". */
    @Test fun everyIngredientKindHasAChineseLabel() {
        val words = L10n()
        IngredientKind.entries.forEach { kind -> assertTrue(words.label(kind) != kind.name, "IngredientKind.${kind.name}") }
    }
}
