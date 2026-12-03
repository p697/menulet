package com.ziweiliu.xiaojiudan.ui

import android.app.Application
import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.exifinterface.media.ExifInterface
import androidx.core.graphics.createBitmap
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.io.File
import java.io.FilterOutputStream
import java.io.OutputStream
import java.util.UUID
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlin.math.roundToInt

internal enum class ShareAction { share, gallery, document }
internal enum class SharePhase { idle, rendering, saving }
internal data class ShareDelivery(val id: String = UUID.randomUUID().toString(), val action: ShareAction, val files: List<File>, val publicURL: String?, val key: String)
internal data class ShareWork(val phase: SharePhase = SharePhase.idle, val delivery: ShareDelivery? = null, val savedKey: String? = null, val error: String? = null)
internal data class SharePhotoState(val key: String? = null, val loading: Boolean = false, val bitmap: Bitmap? = null, val failed: Boolean = false)

/** Only the active share sheet is retained; rotation never replays an unfinished save or recycles a bitmap in use. */
internal class ShareWorker(application: Application) : AndroidViewModel(application) {
    private val context get() = getApplication<Application>()
    private val photoDecode = Mutex()
    private val _work = MutableStateFlow(ShareWork()); val work = _work.asStateFlow()
    private val _photo = MutableStateFlow(SharePhotoState()); val photo = _photo.asStateFlow()
    private var session: String? = null; private var generation = 0; private var job: Job? = null; private var photoJob: Job? = null
    fun activate(id: String, photoKey: String?, file: File?) {
        if (session == id) return
        session = id; cancel(); _work.value = ShareWork(); photoJob?.cancel()
        _photo.value = SharePhotoState(photoKey, loading = photoKey != null)
        if (photoKey != null) loadPhoto(photoKey, file)
    }
    fun loadPhoto(key: String, file: File?) {
        photoJob?.cancel(); _photo.value = SharePhotoState(key, loading = true)
        photoJob = viewModelScope.launch {
            var unpublished: Bitmap? = null
            try {
                // A native decoder is not interruptible; serialize it so a cancelled sheet cannot pile up decodes.
                val bitmap = withContext(Dispatchers.IO) { photoDecode.withLock {
                    currentCoroutineContext().ensureActive()
                    SharePhotos.decode(requireNotNull(file)).also { unpublished = it }
                } }
                currentCoroutineContext().ensureActive()
                _photo.value = SharePhotoState(key, bitmap = bitmap)
                unpublished = null // A published bitmap may still be in a preview or an in-flight export.
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { _photo.value = SharePhotoState(key, failed = true) }
            finally { unpublished?.recycle() }
        }
    }
    fun export(action: ShareAction, key: String, pages: List<PreparedSharePage>, watercolor: Boolean, publicURL: String?) {
        if (job?.isActive == true) return
        _work.value = ShareWork(phase = SharePhase.rendering, savedKey = _work.value.savedKey)
        val image = _photo.value.bitmap; val ticket = ++generation
        job = viewModelScope.launch {
            try {
                val files = ShareImageExporter.export(context, pages, image, watercolor)
                currentCoroutineContext().ensureActive()
                if (ticket != generation) throw CancellationException()
                if (action == ShareAction.gallery) {
                    _work.value = _work.value.copy(phase = SharePhase.saving)
                    ShareImageExporter.saveGallery(context, files)
                    _work.value = ShareWork(savedKey = key)
                } else {
                    val delivered = if (action == ShareAction.document && files.size > 1) listOf(ShareImageExporter.archive(context, files)) else files
                    _work.value = _work.value.copy(phase = SharePhase.idle, delivery = ShareDelivery(action = action, files = delivered, publicURL = publicURL, key = key))
                }
            } catch (cancelled: CancellationException) { if (ticket == generation) _work.value = _work.value.copy(phase = SharePhase.idle); throw cancelled }
            catch (error: Exception) { if (ticket == generation) _work.value = _work.value.copy(phase = SharePhase.idle, error = if (error is ShareTooLarge) "分享内容过长，请缩短内容后重试。" else if (_work.value.phase == SharePhase.saving) "保存失败，请重试。" else "生成分享图片失败，请重试。") }
        }
    }
    fun saveDocument(uri: Uri, file: File, key: String) {
        if (job?.isActive == true) return
        _work.value = _work.value.copy(phase = SharePhase.saving, error = null)
        val ticket = ++generation
        job = viewModelScope.launch {
            try { ShareImageExporter.saveDocument(context, file, uri); if (ticket == generation) _work.value = ShareWork(savedKey = key) }
            catch (cancelled: CancellationException) { if (ticket == generation) _work.value = _work.value.copy(phase = SharePhase.idle); throw cancelled }
            catch (_: Exception) { if (ticket == generation) _work.value = _work.value.copy(phase = SharePhase.idle, error = "保存失败，请重试。") }
        }
    }
    fun consumed(id: String) { if (_work.value.delivery?.id == id) _work.value = _work.value.copy(delivery = null) }
    fun error(message: String) { _work.value = _work.value.copy(error = message) }
    fun clearError() { _work.value = _work.value.copy(error = null) }
    fun cancel() { generation++; job?.cancel(); job = null; _work.value = _work.value.copy(phase = SharePhase.idle, delivery = null) }
}

internal object SharePhotos {
    /** Private journal photos only. Dimensions and decode size are bounded before allocating pixels; EXIF is applied once. */
    fun decode(file: File): Bitmap {
        require(file.isFile && file.length() in 1..50_000_000)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        require(bounds.outWidth in 1..30000 && bounds.outHeight in 1..30000 && bounds.outWidth.toLong() * bounds.outHeight <= 300_000_000)
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 1200) sample *= 2
        val image = requireNotNull(BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample; inPreferredConfig = Bitmap.Config.ARGB_8888 }))
        try {
            val exif = ExifInterface(file); val matrix = Matrix()
            if (exif.isFlipped) matrix.postScale(-1f, 1f)
            matrix.postRotate(exif.rotationDegrees.toFloat())
            if (matrix.isIdentity) return image
            val upright = Bitmap.createBitmap(image, 0, 0, image.width, image.height, matrix, true)
            if (upright !== image) image.recycle()
            return upright
        } catch (error: Exception) { image.recycle(); throw error }
    }
}

internal class ShareTooLarge : IllegalArgumentException()
internal object ShareImageExporter {
    private const val cacheBudget = 64L * 1024 * 1024
    private val mutex = Mutex()
    private fun directory(context: Context) = File(context.cacheDir, "exports/share-cards").apply { check(isDirectory || mkdirs()) }
    private fun trim(directory: File): Long {
        val now = System.currentTimeMillis()
        directory.listFiles().orEmpty().filter { it.isFile && (it.name.endsWith(".part") || now - it.lastModified() > 24 * 60 * 60 * 1000L) }.forEach(File::delete)
        return directory.listFiles().orEmpty().sumOf(File::length)
    }
    suspend fun export(context: Context, pages: List<PreparedSharePage>, photo: Bitmap?, watercolor: Boolean): List<File> = mutex.withLock {
        withContext(Dispatchers.Default) {
            if (pages.isEmpty() || pages.size > 128) throw ShareTooLarge()
            val directory = directory(context); var remaining = cacheBudget - trim(directory)
            val files = mutableListOf<File>(); val stamp = UUID.randomUUID().toString()
            try {
                pages.forEachIndexed { index, page ->
                    currentCoroutineContext().ensureActive()
                    val width = 1080; val height = (page.layout.height * 3).roundToInt()
                    if (height !in 1..16000 || width.toLong() * height > 16_000_000) throw ShareTooLarge()
                    val bitmap = createBitmap(width, height, Bitmap.Config.ARGB_8888)
                    val file = File(directory, "Menulet-$stamp-${index + 1}.png"); val temporary = File(file.path + ".part")
                    try {
                        CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, Canvas(bitmap.asImageBitmap()), Size(width.toFloat(), height.toFloat())) { paintShareCard(page, photo?.asImageBitmap(), watercolor) }
                        currentCoroutineContext().ensureActive()
                        withContext(Dispatchers.IO) { temporary.outputStream().use { output -> check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, BoundedOutput(output, remaining))) } }
                        currentCoroutineContext().ensureActive(); check(temporary.renameTo(file)); files += file; remaining -= file.length()
                    } finally { bitmap.recycle(); temporary.delete() }
                }
                files
            } catch (failure: Throwable) { files.forEach(File::delete); throw failure }
        }
    }
    suspend fun archive(context: Context, files: List<File>): File = mutex.withLock { withContext(Dispatchers.IO) {
        val directory = directory(context); val file = File(directory, "Menulet-${UUID.randomUUID()}.zip"); val temporary = File(file.path + ".part")
        try {
            val remaining = cacheBudget - trim(directory)
            ZipOutputStream(BoundedOutput(temporary.outputStream(), remaining)).use { zip -> files.forEach { image ->
                currentCoroutineContext().ensureActive(); zip.putNextEntry(ZipEntry(image.name)); image.inputStream().use { copy(it, zip) }; zip.closeEntry()
            } }
            currentCoroutineContext().ensureActive(); check(temporary.renameTo(file)); file
        } catch (failure: Throwable) { file.delete(); throw failure } finally { temporary.delete() }
    } }
    suspend fun saveGallery(context: Context, files: List<File>): List<Uri> = withContext(Dispatchers.IO) {
        check(Build.VERSION.SDK_INT >= 29)
        val pending = mutableListOf<Uri>()
        try {
            files.forEach { file ->
                currentCoroutineContext().ensureActive()
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, file.name); put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Menulet")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = requireNotNull(context.contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)); pending += uri
                requireNotNull(context.contentResolver.openOutputStream(uri, "w")).use { output -> file.inputStream().use { copy(it, output) } }
            }
            currentCoroutineContext().ensureActive()
            // Publishing a completed batch is atomic with respect to cancellation: no half-visible set is left behind.
            withContext(NonCancellable) { pending.forEach { uri -> check(context.contentResolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null) > 0) } }
            pending.toList()
        } catch (failure: Throwable) { withContext(NonCancellable) { pending.forEach { runCatching { context.contentResolver.delete(it, null, null) } } }; throw failure }
    }
    suspend fun saveDocument(context: Context, file: File, uri: Uri) = withContext(Dispatchers.IO) {
        try { require(file.isFile); requireNotNull(context.contentResolver.openOutputStream(uri, "w")).use { output -> file.inputStream().use { copy(it, output) } } }
        catch (failure: Throwable) { withContext(NonCancellable) { runCatching { DocumentsContract.deleteDocument(context.contentResolver, uri) } }; throw failure }
    }
    private suspend fun copy(input: java.io.InputStream, output: OutputStream) {
        val buffer = ByteArray(64 * 1024)
        while (true) { currentCoroutineContext().ensureActive(); val count = input.read(buffer); if (count < 0) break; output.write(buffer, 0, count) }
    }
    private class BoundedOutput(output: OutputStream, private val limit: Long) : FilterOutputStream(output) {
        private var count = 0L
        override fun write(value: Int) { if (++count > limit) throw ShareTooLarge(); out.write(value) }
        override fun write(bytes: ByteArray, offset: Int, length: Int) { count += length; if (count > limit) throw ShareTooLarge(); out.write(bytes, offset, length) }
    }
}
