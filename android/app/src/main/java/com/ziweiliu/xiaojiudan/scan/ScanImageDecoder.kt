package com.ziweiliu.xiaojiudan.scan

import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import androidx.exifinterface.media.ExifInterface
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.util.concurrent.atomic.AtomicInteger

internal data class DecodedScanImage(val lease: BitmapLease, val originalWidth: Int, val originalHeight: Int, val orientation: Int)

/** A cancelled coroutine releases its ownership; an in-flight native ML task keeps its own lease until completion. */
internal class BitmapLease(val bitmap: Bitmap) {
    private val owners = AtomicInteger(1)
    fun retain() {
        while (true) {
            val current = owners.get()
            check(current > 0) { "Cannot retain a released bitmap" }
            if (owners.compareAndSet(current, current + 1)) return
        }
    }
    fun release() { if (owners.decrementAndGet() == 0) bitmap.recycle() }
}

internal object ScanImageDecoder {
    suspend fun decode(resolver: ContentResolver, uri: Uri): DecodedScanImage {
        var completed: DecodedScanImage? = null
        try {
            return withContext(Dispatchers.IO) {
                if (uri.scheme !in setOf(ContentResolver.SCHEME_CONTENT, ContentResolver.SCHEME_FILE)) throw ScanImageException(ScanImageException.Reason.UNSUPPORTED_URI)
                currentCoroutineContext().ensureActive()
                val bytes = try {
                    val output = ByteArrayOutputStream()
                    resolver.openInputStream(uri)?.use { stream ->
                        val buffer = ByteArray(32 * 1024)
                        while (true) {
                            currentCoroutineContext().ensureActive()
                            val count = stream.read(buffer)
                            if (count < 0) break
                            if (output.size().toLong() + count > ScanImagePolicy.maximumBytes) throw ScanImageException(ScanImageException.Reason.TOO_LARGE)
                            output.write(buffer, 0, count)
                        }
                    } ?: throw ScanImageException(ScanImageException.Reason.UNREADABLE)
                    output.toByteArray()
                } catch (failure: ScanImageException) { throw failure }
                catch (failure: IOException) { throw ScanImageException(ScanImageException.Reason.UNREADABLE, failure) }
                catch (failure: SecurityException) { throw ScanImageException(ScanImageException.Reason.UNREADABLE, failure) }
                currentCoroutineContext().ensureActive()
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                val plan = ScanImagePolicy.plan(bounds.outWidth, bounds.outHeight)
                val orientation = try { ExifInterface(ByteArrayInputStream(bytes)).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL) }
                    catch (_: IOException) { ExifInterface.ORIENTATION_NORMAL }
                currentCoroutineContext().ensureActive()
                var bitmap: Bitmap? = null
                try {
                    bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply {
                        inSampleSize = plan.sampleSize; inPreferredConfig = Bitmap.Config.ARGB_8888; inScaled = false
                    }) ?: throw ScanImageException(ScanImageException.Reason.INVALID_IMAGE)
                    if (bitmap.width.toLong() * bitmap.height > ScanImagePolicy.maximumPixels || maxOf(bitmap.width, bitmap.height) > ScanImagePolicy.maximumEdge)
                        throw ScanImageException(ScanImageException.Reason.TOO_LARGE)
                    currentCoroutineContext().ensureActive()
                    val matrix = orientationMatrix(orientation)
                    if (!matrix.isIdentity) {
                        val oriented = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
                        if (oriented !== bitmap) bitmap.recycle()
                        bitmap = oriented
                    }
                    currentCoroutineContext().ensureActive()
                    DecodedScanImage(BitmapLease(bitmap), bounds.outWidth, bounds.outHeight, orientation).also { completed = it }
                } catch (failure: Throwable) { bitmap?.recycle(); throw failure }
            }
        } catch (failure: Throwable) {
            // withContext may cancel while handing a successfully decoded resource back to its caller.
            completed?.lease?.release()
            throw failure
        }
    }

    /** Bitmap.createBitmap translates the transformed bounds back to the origin. */
    private fun orientationMatrix(orientation: Int): Matrix = Matrix().apply {
        val values = when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> floatArrayOf(-1f, 0f, 0f, 0f, 1f, 0f, 0f, 0f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> floatArrayOf(-1f, 0f, 0f, 0f, -1f, 0f, 0f, 0f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> floatArrayOf(1f, 0f, 0f, 0f, -1f, 0f, 0f, 0f, 1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> floatArrayOf(0f, 1f, 0f, 1f, 0f, 0f, 0f, 0f, 1f)
            ExifInterface.ORIENTATION_ROTATE_90 -> floatArrayOf(0f, -1f, 0f, 1f, 0f, 0f, 0f, 0f, 1f)
            ExifInterface.ORIENTATION_TRANSVERSE -> floatArrayOf(0f, -1f, 0f, -1f, 0f, 0f, 0f, 0f, 1f)
            ExifInterface.ORIENTATION_ROTATE_270 -> floatArrayOf(0f, 1f, 0f, -1f, 0f, 0f, 0f, 0f, 1f)
            else -> null
        }
        if (values != null) setValues(values)
    }
}
