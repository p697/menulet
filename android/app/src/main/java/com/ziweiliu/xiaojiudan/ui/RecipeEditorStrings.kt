package com.ziweiliu.xiaojiudan.ui

import androidx.compose.runtime.Composable
import com.ziweiliu.xiaojiudan.core.L10n

/** Android-only entrances absent from the shared catalog still follow the catalog's English fallback policy. */
internal fun recipeEditorText(words: L10n, source: String): String {
    val translated = words.tr(source)
    if (translated != source || words.language == "zh-Hans") return translated
    if (words.language == "zh-Hant") return when (source) {
        "粘贴配方" -> "貼上配方"
        "粘贴" -> "貼上"
        "识别配方" -> "辨識配方"
        "使用这份配方" -> "使用這份配方"
        "内容太长，请缩短后重试。" -> "內容太長，請縮短後重試。"
        "无法恢复上次的草稿，已保留原文件。" -> "無法還原上次的草稿，已保留原始檔案。"
        else -> translated
    }
    return when (source) {
        "粘贴配方" -> "Paste a recipe"
        "粘贴" -> "Paste"
        "识别配方" -> "Read recipe"
        "使用这份配方" -> "Use this recipe"
        "内容太长，请缩短后重试。" -> "The text is too long. Shorten it and try again."
        "无法恢复上次的草稿，已保留原文件。" -> "The previous draft could not be restored. Its original file has been kept."
        else -> translated
    }
}
@Composable internal fun recipeEditorTr(source: String): String = recipeEditorText(LocalWords.current, source)
