package com.ziweiliu.xiaojiudan.scan

import android.content.Context
import android.content.Intent
import android.net.Uri
import java.io.File

/** Only camera captures created by this feature are removable; gallery originals are never deleted. */
internal object ScanMedia {
    fun removeCamera(context: Context, uri: String?) {
        val name = uri?.let(Uri::parse)?.lastPathSegment ?: return
        if (name.matches(Regex("scan-[0-9a-fA-F-]{36}\\.jpg"))) File(context.cacheDir, "exports/$name").delete()
    }
    fun releaseGrants(context: Context, uris: List<String>) {
        uris.forEach { raw -> runCatching { context.contentResolver.releasePersistableUriPermission(Uri.parse(raw), Intent.FLAG_GRANT_READ_URI_PERMISSION) } }
    }
    fun clear(context: Context, draft: ScanDraft) { removeCamera(context, draft.camera); releaseGrants(context, draft.acquiredGrants) }
}
