package com.ziweiliu.xiaojiudan.ui.paint

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import com.ziweiliu.xiaojiudan.core.Pigment
import com.ziweiliu.xiaojiudan.core.PrintEdge
import com.ziweiliu.xiaojiudan.core.PrintOrder
import java.io.*
import java.security.MessageDigest

/**
 * Dry sheets kept in the cache folder, so a menu painted yesterday is there at once today. A sheet is named after everything it
 * was painted from and the build that painted it; the ones looked at longest ago go first. The system may empty it at any time.
 */
internal object PigmentShelf {
    private const val ROOM = 48L * 1024 * 1024
    private const val FORM = 1
    @Volatile private var build: String? = null

    private fun folder(context: Context) = File(context.cacheDir, "press").apply { mkdirs() }

    /** A new build may paint differently, or bring other pictures. */
    private fun build(context: Context): String = build ?: context.packageManager.getPackageInfo(context.packageName, 0).let { "${it.versionName} ${it.lastUpdateTime}" }.also { build = it }

    private fun file(context: Context, order: PrintOrder, width: Int, edge: PrintEdge): File {
        val name = MessageDigest.getInstance("SHA-256").digest("$FORM|${build(context)}|$width|$edge|$order".toByteArray())
        return File(folder(context), name.take(20).joinToString("") { "%02x".format(it) })
    }

    fun find(context: Context, order: PrintOrder, width: Int, edge: PrintEdge): PigmentPress.Sheet? {
        val file = file(context, order, width, edge)
        if (!file.exists()) return null
        return runCatching {
            DataInputStream(BufferedInputStream(FileInputStream(file), 1 shl 16)).use { input ->
                val spare = input.readFloat()
                val inks = List(input.readInt().also { check(it in 0..64) }) { Pigment(input.readDouble(), input.readDouble(), input.readDouble()) }
                val image = checkNotNull(BitmapFactory.decodeStream(input))
                file.setLastModified(System.currentTimeMillis())
                image.prepareToDraw()
                PigmentPress.Sheet(image.asImageBitmap(), inks, spare)
            }
        }.onFailure { file.delete() }.getOrNull()
    }

    fun keep(context: Context, order: PrintOrder, width: Int, edge: PrintEdge, sheet: PigmentPress.Sheet) {
        val file = file(context, order, width, edge)
        val draft = File(file.path + ".part")
        runCatching {
            DataOutputStream(BufferedOutputStream(FileOutputStream(draft), 1 shl 16)).use { output ->
                output.writeFloat(sheet.spare)
                output.writeInt(sheet.inks.size)
                sheet.inks.forEach { output.writeDouble(it.r); output.writeDouble(it.g); output.writeDouble(it.b) }
                // Flat colour stays exact and small as it is; paint is all grain, which nothing packs without loss.
                val flat = order.style == com.ziweiliu.xiaojiudan.core.MenuPosterStyle.shape
                @Suppress("DEPRECATION")
                val form = if (flat) Bitmap.CompressFormat.PNG else if (Build.VERSION.SDK_INT >= 30) Bitmap.CompressFormat.WEBP_LOSSY else Bitmap.CompressFormat.WEBP
                check(sheet.image.asAndroidBitmap().compress(form, 95, output))
            }
            check(draft.renameTo(file))
        }.onFailure { draft.delete() }
        trim(context)
    }

    private fun trim(context: Context) {
        val files = folder(context).listFiles().orEmpty().sortedByDescending { it.lastModified() }
        var sum = 0L
        for (file in files) { sum += file.length(); if (sum > ROOM) file.delete() }
    }

    fun clear(context: Context) { folder(context).listFiles()?.forEach(File::delete) }
}
