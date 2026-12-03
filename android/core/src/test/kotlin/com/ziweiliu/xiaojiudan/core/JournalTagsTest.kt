package com.ziweiliu.xiaojiudan.core

import org.junit.Assert.*
import org.junit.Test
import java.util.Base64

class JournalTagsTest {
    @Test fun swiftPresetsRoundTripWithoutTranslatingCustomText() {
        val labels = JournalTags()
        val swift = "menulet:tag:v1:" + Base64.getEncoder().encodeToString("{\"preset\":{\"_0\":\"justRight\"}}".toByteArray())
        assertEquals("justRight", labels.decode(swift).preset)
        assertEquals(swift, labels.decode(swift).stored)
        val custom = JournalTags.Tag(custom = "刚刚好")
        assertEquals(custom, labels.decode(custom.stored))
        assertNull(labels.decode(custom.stored).preset)
    }
    @Test fun legacyAliasesMustBeUnambiguousAndFutureFormatsRemainReadable() {
        val labels = JournalTags(listOf(mapOf("刚刚好" to "Perfect", "淡了" to "Ambiguous"), mapOf("再甜一点" to "Ambiguous")))
        assertEquals("justRight", labels.decode("Perfect").preset)
        assertNull(labels.decode("Ambiguous").preset)
        assertEquals("menulet:tag:v2:future", labels.decode("menulet:tag:v2:future").custom)
        assertEquals("menulet:tag:v1:broken", labels.decode("menulet:tag:v1:broken").custom)
    }
}
