package com.ziweiliu.xiaojiudan.ui.art

import android.content.Context
import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import kotlinx.coroutines.withContext

internal fun tablePrint(context: Context, asset: String, words: L10n, ink: Int): ImageBitmap? {
    val file = when (asset) {
        "sugar" -> "tool-sugarCube.webp"
        "salt" -> "tool-salt.webp"
        "egg" -> "tool-egg_white.webp"
        else -> CoastArt.objectArt(asset)
    }
    if (file != null) return CoastArt.load(context, "Coast/$file", 2)
    val name = when (asset) {
        "strawberry" -> "草莓"
        "basil" -> "罗勒"
        "cucumber" -> "黄瓜"
        else -> MenuStickerAsset.fromID(asset)?.sourceName ?: return null
    }
    val text = words.tr(name)
    val bitmap = createBitmap(160, 160)
    val pen = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.create("serif", Typeface.ITALIC)
        color = ink
        textAlign = Paint.Align.CENTER
        textSize = 44f
        textSize *= minOf(1f, 152f / measureText(text).coerceAtLeast(1f))
    }
    android.graphics.Canvas(bitmap).drawText(text, 80f, 80f - (pen.ascent() + pen.descent()) / 2, pen)
    return bitmap.asImageBitmap()
}

@Composable
fun MenuStickerArtwork(asset: String, modifier: Modifier = Modifier) {
    val context = LocalContext.current.applicationContext
    val words = LocalWords.current
    val art by produceState<ImageBitmap?>(null, asset, words) {
        value = withContext(CoastArt.worker) { tablePrint(context, asset, words, 0xFF193C33.toInt()) }
    }
    art?.let { Image(it, null, modifier) } ?: Box(modifier)
}
