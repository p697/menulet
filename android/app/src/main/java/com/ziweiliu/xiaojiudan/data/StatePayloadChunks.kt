package com.ziweiliu.xiaojiudan.data

/** Each SQLite row stays at most 256 KiB in UTF-8, well below Android's CursorWindow. */
internal object StatePayloadChunks {
    const val MAX_CODE_POINTS = 65_536
    const val MAX_UTF8_BYTES = MAX_CODE_POINTS * 4

    fun split(payload: String): List<String> {
        if (payload.isEmpty()) return listOf("")
        val chunks = mutableListOf<String>()
        var start = 0
        while (start < payload.length) {
            var end = start
            var points = 0
            while (end < payload.length && points < MAX_CODE_POINTS) {
                end += Character.charCount(payload.codePointAt(end))
                points++
            }
            chunks += payload.substring(start, end)
            start = end
        }
        return chunks
    }
}
