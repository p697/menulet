package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class ChineseLineBreaksTest {
    /** The places a setting still lets the line break. */
    private fun pieces(text: String): List<String> = buildList {
        val piece = StringBuilder()
        text.forEachIndexed { i, c ->
            if (c != '\u2060') piece.append(c)
            if (c != '\u2060' && text.getOrNull(i + 1) != '\u2060') { add(piece.toString()); piece.clear() }
        }
    }

    @Test fun keepsWholeClausesThenNeverStrandsACharacter() {
        val settings = ChineseLineBreaks.settings("不用摇壶，也能开吧")
        assertEquals(listOf("不用摇壶，", "也能开吧"), pieces(settings.first().text))
        assertEquals(listOf("不用", "摇壶，", "也能", "开吧"), pieces(settings.last().text))
        assertEquals(listOf("倒第一杯，", "就开始画"), pieces(ChineseLineBreaks.settings("倒第一杯，就开始画").first().text))
    }

    @Test fun shortTitlesAndLatinRunsStayTogether() {
        assertEquals(listOf("酒", "单"), pieces(ChineseLineBreaks.settings("酒单").last().text))
        assertEquals("Gin\u00A0之夜", ChineseLineBreaks.settings("Gin 之夜").first().text.replace("\u2060", ""))
    }
}
