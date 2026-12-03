package com.ziweiliu.xiaojiudan.ui.art

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

class BottlePortraitsTest {
    /** The shelf heights are copied from iOS `BottleArtwork.height`; a portrait added there must not stand full height here. */
    @Test fun heightsMatchIOS() {
        val source = File("../../Kit/Sources/Catalog/BottleArtwork.swift").readText()
        val switch = source.substringAfter("public var height: Double {").substringBefore("default:")
        val expected = buildMap {
            Regex("""case ((?:\.\w+,?\s*)+):\s*([0-9.]+)""").findAll(switch).forEach { match ->
                Regex("""\.(\w+)""").findAll(match.groupValues[1]).forEach { putIfAbsent(it.groupValues[1], match.groupValues[2].toFloat()) }
            }
        }
        assertEquals(expected, BottlePortraits.heights)
    }
}
