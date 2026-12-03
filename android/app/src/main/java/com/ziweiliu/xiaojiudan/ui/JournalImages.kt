package com.ziweiliu.xiaojiudan.ui

import android.content.ContentResolver
import android.graphics.Bitmap
import android.net.Uri
import android.util.LruCache
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.BrokenImage
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import com.ziweiliu.xiaojiudan.scan.ScanImageDecoder
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream

/** Shared bounded EXIF decode; compress off the main thread and keep at most two native decodes in flight. */
internal object JournalImages {
    private val slots = Semaphore(2)
    private val cache = object : LruCache<String, Bitmap>(8 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap) = value.allocationByteCount
        // Compose may still display an evicted entry; GC owns its lifetime instead of premature recycle().
    }
    suspend fun jpeg(resolver: ContentResolver, uri: Uri): ByteArray = slots.withPermit {
        val image = ScanImageDecoder.decode(resolver, uri)
        try { withContext(Dispatchers.IO) {
            currentCoroutineContext().ensureActive()
            ByteArrayOutputStream().use { output -> check(image.lease.bitmap.compress(Bitmap.CompressFormat.JPEG, 92, output)); output.toByteArray() }
        } } finally { image.lease.release() }
    }
    suspend fun thumbnail(resolver: ContentResolver, uri: Uri, edge: Int): ImageBitmap = slots.withPermit {
        val key = "$uri@$edge"
        cache.get(key)?.let { return@withPermit it.asImageBitmap() }
        val image = ScanImageDecoder.decode(resolver, uri)
        try { withContext(Dispatchers.Default) {
            currentCoroutineContext().ensureActive()
            val original = image.lease.bitmap
            val scale = minOf(1.0, edge.toDouble() / maxOf(original.width, original.height))
            val thumbnail = Bitmap.createScaledBitmap(original, maxOf(1, (original.width * scale).toInt()), maxOf(1, (original.height * scale).toInt()), true)
            // copy when no scaling was necessary: the decoder lease is released below.
            val owned = if (thumbnail === original) thumbnail.copy(Bitmap.Config.ARGB_8888, false) else thumbnail
            cache.put(key, owned)
            owned.asImageBitmap()
        } } finally { image.lease.release() }
    }
}

@Composable internal fun JournalPhoto(uri: String, modifier: Modifier, description: String, edge: Int = 1024) {
    val resolver = LocalContext.current.contentResolver
    var failed by remember(uri, edge) { mutableStateOf(false) }
    val image by produceState<ImageBitmap?>(null, uri, edge) {
        value = null
        try { value = JournalImages.thumbnail(resolver, Uri.parse(uri), edge) }
        catch (cancelled: CancellationException) { throw cancelled }
        catch (_: Exception) { value = null; failed = true }
    }
    Box(modifier.background(MaterialTheme.colorScheme.surfaceContainerHigh), contentAlignment = Alignment.Center) {
        image?.let { Image(it, description, Modifier.matchParentSize(), contentScale = ContentScale.Crop) }
            ?: if (failed) Icon(Icons.Outlined.BrokenImage, tr("无法读取照片")) else CircularProgressIndicator()
    }
}
