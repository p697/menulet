package com.ziweiliu.xiaojiudan.data

import org.junit.Assert.*
import org.junit.Test

class StatePayloadChunksTest {
    @Test fun unicodeChunksAreBoundedAndReassembleExactly() {
        val value = "a".repeat(StatePayloadChunks.MAX_CODE_POINTS - 1) + "🍸酒😀".repeat(100_000)
        val chunks = StatePayloadChunks.split(value)
        assertTrue(chunks.size > 1)
        assertEquals(value, chunks.joinToString(""))
        chunks.forEach {
            assertTrue(it.toByteArray().size <= StatePayloadChunks.MAX_UTF8_BYTES)
            assertFalse(it.first().isLowSurrogate())
            assertFalse(it.last().isHighSurrogate())
        }
    }
    @Test fun emptyStringStillHasOneChunk() {
        assertEquals(listOf(""), StatePayloadChunks.split(""))
    }
}
