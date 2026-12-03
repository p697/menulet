package com.ziweiliu.xiaojiudan.scan

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.net.Uri
import android.os.Build
import androidx.exifinterface.media.ExifInterface
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.Catalog
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class LocalTextScannerTest {
    private val context: Context get() = ApplicationProvider.getApplicationContext()

    @Test fun exifRotationIsAppliedBeforeRecognitionAndLeaseWaitsForItsLastOwner() = runBlocking {
        val file = File(context.cacheDir, "scan-test-${UUID.randomUUID()}.jpg")
        try {
            val source = Bitmap.createBitmap(80, 40, Bitmap.Config.ARGB_8888)
            Canvas(source).apply {
                drawColor(Color.RED)
                drawRect(40f, 0f, 80f, 40f, Paint().apply { color = Color.BLUE })
            }
            file.outputStream().use { source.compress(Bitmap.CompressFormat.JPEG, 100, it) }; source.recycle()
            ExifInterface(file).apply { setAttribute(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_ROTATE_90.toString()); saveAttributes() }
            val decoded = ScanImageDecoder.decode(context.contentResolver, Uri.fromFile(file))
            val bitmap = decoded.lease.bitmap
            assertEquals(40, bitmap.width); assertEquals(80, bitmap.height)
            assertTrue(Color.red(bitmap.getPixel(20, 10)) > 200)
            assertTrue(Color.blue(bitmap.getPixel(20, 70)) > 200)
            decoded.lease.retain(); decoded.lease.release()
            assertFalse(bitmap.isRecycled)
            decoded.lease.release(); assertTrue(bitmap.isRecycled)
        } finally { file.delete() }
    }

    @Test fun bundledLatinAndChineseModelsReturnReviewableBottleResults() = runBlocking {
        val catalog = loadCatalog()
        val file = File(context.cacheDir, "scan-test-${UUID.randomUUID()}.png")
        try {
            val bitmap = Bitmap.createBitmap(1200, 400, Bitmap.Config.ARGB_8888)
            Canvas(bitmap).apply {
                drawColor(Color.WHITE)
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK; textSize = 68f }
                drawText("BOMBAY SAPPHIRE", 40f, 130f, paint)
                drawText("孟买蓝宝石", 40f, 260f, paint)
            }
            file.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }; bitmap.recycle()
            val result = LocalTextScanner(context, catalog).scan(Uri.fromFile(file))
            assertEquals(setOf(RecognitionScript.LATIN, RecognitionScript.CHINESE), result.images.single().completedScripts)
            assertTrue(result.matches.any { it.product?.id == "bombay_sapphire" })
            assertTrue(result.images.single().originalLines.isNotEmpty())
            assertTrue(result.requiresUserConfirmation)
            if (Build.VERSION.SDK_INT >= 29) {
                assertEquals(HanNormalization.SYSTEM_ICU, result.hanNormalization)
                assertEquals("龙舌兰", AndroidHanNormalizer.create(catalog).simplify("龍舌蘭"))
            }
        } finally { file.delete() }
    }

    private fun loadCatalog(): Catalog {
        fun text(name: String): String = context.assets.open(name).bufferedReader().use { it.readText() }
        val recipes = context.assets.list("").orEmpty().filter { it.startsWith("recipes") && it.endsWith(".json") }.sorted().map(::text)
        return Catalog.load(text("ingredients.json"), text("products.json"), recipes, text("famous.json"))
    }
}
