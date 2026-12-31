package com.ziweiliu.xiaojiudan.ui.shelf

import android.app.Application
import android.graphics.Bitmap
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.core.graphics.scale
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.scan.*
import java.util.UUID
import kotlin.math.max
import kotlin.math.roundToInt
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * One photo of the shelf at home being read, on the phone alone (iOS `ShelfScan`). It outlives a turn of the phone. The
 * picture is never kept: one taken here is deleted as soon as it is put away, one from the gallery is only looked at.
 */
internal class ShelfScan(app: Application) : AndroidViewModel(app) {
    var id by mutableStateOf<String?>(null); private set
    var stage by mutableStateOf<ShelfPhoto.Stage>(ShelfPhoto.Stage.Found); private set
    var picture by mutableStateOf<ImageBitmap?>(null); private set
    var reading by mutableStateOf(ShelfReading())
    private var source: Uri? = null
    private var job: Job? = null

    fun read(uri: Uri, catalog: Catalog, words: L10n, translations: Map<String, String>, owned: () -> Set<String>) {
        close()
        source = uri
        id = UUID.randomUUID().toString()
        again(catalog, words, translations, owned)
    }

    fun again(catalog: Catalog, words: L10n, translations: Map<String, String>, owned: () -> Set<String>) {
        val uri = source ?: return
        job?.cancel()
        reading = ShelfReading()
        stage = ShelfPhoto.Stage.Reading(words.tr("正在准备照片"))
        job = viewModelScope.launch {
            stage = try {
                if (picture == null) picture = thumbnail(uri)
                stage = ShelfPhoto.Stage.Reading(words.tr("正在读酒标"))
                val result = LocalTextScanner(getApplication(), catalog, words, translations).scan(uri, ScanMode.BOTTLE_LABELS)
                reading = withContext(Dispatchers.Default) { ShelfReading.of(result.matches, owned(), catalog, words) }
                ShelfPhoto.Stage.Found
            } catch (_: TimeoutCancellationException) { ShelfPhoto.Stage.Failed(words.tr("识别失败，请重试或手动添加。"), canRetry = true) }
            catch (cancelled: CancellationException) { throw cancelled }
            catch (_: ScanImageException) { ShelfPhoto.Stage.Failed(words.tr("这张图片无法读取，请换一张。"), canRetry = false) }
            catch (_: Exception) { ShelfPhoto.Stage.Failed(words.tr("识别失败，请重试或手动添加。"), canRetry = true) }
        }
    }

    fun refuse(words: String) { close(); id = UUID.randomUUID().toString(); stage = ShelfPhoto.Stage.Failed(words, canRetry = false) }

    fun close() {
        job?.cancel(); job = null
        source?.let { ScanMedia.removeCamera(getApplication(), it.toString()) }
        source = null; id = null; picture = null; reading = ShelfReading()
    }

    override fun onCleared() = close()

    /** Small enough to hold while it is shown; the reader decodes its own. */
    private suspend fun thumbnail(uri: Uri): ImageBitmap {
        val decoded = ScanImageDecoder.decode(getApplication<Application>().contentResolver, uri)
        try {
            return withContext(Dispatchers.Default) {
                val full = decoded.lease.bitmap; val share = 1100f / max(full.width, full.height)
                (if (share < 1) full.scale((full.width * share).roundToInt().coerceAtLeast(1), (full.height * share).roundToInt().coerceAtLeast(1))
                    else full.copy(Bitmap.Config.ARGB_8888, false)).asImageBitmap()
            }
        } finally { decoded.lease.release() }
    }

    /** As the shelf shows it. */
    fun shown(catalog: Catalog): ShelfPhoto? = id?.let { id ->
        ShelfPhoto(id, stage, picture, reading.fresh.mapNotNull { catalog[it.ingredient] }, reading.known.mapNotNull(catalog::ingredient),
            reading.unsettled.firstOrNull()?.let { ShelfPhoto.Question(it.id, it.label, it.guess?.let(catalog::ingredient)) }, reading.refused)
    }
}
