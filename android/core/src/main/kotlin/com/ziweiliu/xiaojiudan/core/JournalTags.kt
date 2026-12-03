package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.json.*
import java.util.Base64

/** Swift's synthesized associated-value Codable representation, kept in schema-1 String fields. */
class JournalTags(tables: Collection<Map<String, String>> = emptyList()) {
    data class Tag(val preset: String? = null, val custom: String = "") {
        fun text(words: L10n): String = preset?.let { sources[it] }?.let(words::tr) ?: custom
        val stored: String get() {
            val json = buildJsonObject { put(if (preset == null) "custom" else "preset", buildJsonObject { put("_0", preset ?: custom) }) }
            return prefix + Base64.getEncoder().encodeToString(json.toString().toByteArray(Charsets.UTF_8))
        }
    }
    private val legacy = buildMap<String, MutableSet<String>> {
        sources.forEach { (id, source) ->
            (listOf(source) + tables.mapNotNull { it[source] }).forEach { getOrPut(it) { mutableSetOf() }.add(id) }
        }
    }
    fun decode(value: String): Tag {
        if (value.startsWith(prefix)) runCatching {
            val json = Json.parseToJsonElement(String(Base64.getDecoder().decode(value.removePrefix(prefix)), Charsets.UTF_8)).jsonObject
            if (json.size == 1) {
                val preset = json["preset"]?.jsonObject?.get("_0")?.jsonPrimitive?.content
                if (preset in sources) return Tag(preset = preset)
                json["custom"]?.jsonObject?.get("_0")?.jsonPrimitive?.content?.let { return Tag(custom = it) }
            }
        }
        return legacy[value]?.singleOrNull()?.let { Tag(preset = it) } ?: Tag(custom = value)
    }
    companion object {
        private const val prefix = "menulet:tag:v1:"
        val sources = linkedMapOf("justRight" to "刚刚好", "sweeter" to "再甜一点", "moreSour" to "再酸一点", "tooStrong" to "酒味重了", "tooLight" to "淡了", "makeAgain" to "下次还调", "share" to "适合分享")
        val suggested: List<String> get() = sources.keys.map { Tag(preset = it).stored }
    }
}
