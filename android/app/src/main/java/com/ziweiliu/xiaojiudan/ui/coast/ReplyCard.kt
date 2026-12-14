package com.ziweiliu.xiaojiudan.ui.coast

import android.animation.ValueAnimator
import android.content.ClipData
import android.content.Intent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Flip
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.ziweiliu.xiaojiudan.core.BarCup
import com.ziweiliu.xiaojiudan.core.BarLetter
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

@Composable internal fun ReplyCard(letter: BarLetter, cup: BarCup?, catalog: Catalog) {
    val words = LocalWords.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var failed by remember { mutableStateOf(false) }
    var unavailable by remember(letter, cup) { mutableStateOf(false) }
    var exporting by remember { mutableStateOf(false) }
    val packet by produceState<Postcard?>(null, letter, cup, words, catalog) {
        value = null
        try {
            value = ReplyPress.render(context.applicationContext, letter, cup, catalog, words)
        } catch (cancelled: CancellationException) { throw cancelled }
        catch (_: Exception) { unavailable = true }
    }
    val art = packet
    if (failed) AlertDialog(onDismissRequest = { failed = false }, title = { Text(words.tr("分享失败，请重试。")) },
        confirmButton = { TextButton(onClick = { failed = false }) { Text(words.tr("好")) } })
    if (art == null) {
        // The thumbnail is already warm when opening from a served drink. Show the picture while
        // measuring the reverse instead of flashing a spinner or changing the sheet's height twice.
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(7.dp)) {
            Column(Modifier.fillMaxWidth().aspectRatio(.84f).shadow(4.dp).background(cream).padding(7.dp)) {
                CoastImage("reply${letter.guest}.webp", Modifier.fillMaxWidth().aspectRatio(1.5f), sample = 2)
                if (unavailable) Text(words.tr(letter.note.ifBlank { letter.reply }) + "  —  " + words.tr(guests[letter.guest]),
                    style = LocalInkType.current.item(17f), color = pine, modifier = Modifier.padding(10.dp))
            }
            Spacer(Modifier.height(60.dp))
        }
        return
    }
    var reverse by rememberSaveable(letter.id) { mutableStateOf(false) }
    val turn = animateFloatAsState(if (reverse && art.back != null) 180f else 0f,
        animationSpec = tween(if (ValueAnimator.areAnimatorsEnabled()) 450 else 0), label = "postcard")
    val backside by remember { derivedStateOf { turn.value >= 90f } }
    val face = art.back?.takeIf { backside } ?: art.front
    val flip = words.tr(if (reverse) "翻到正面" else "翻到背面")
    val share = words.tr("分享明信片")
    val scroll = rememberScrollState()
    LaunchedEffect(reverse) { scroll.scrollTo(0) }

    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().weight(1f, fill = false).verticalScroll(scroll).padding(7.dp),
            contentAlignment = Alignment.Center) {
            val image = remember(face) { face.art.asImageBitmap() }
            val control = if (art.back == null) Modifier else Modifier.clickable(role = Role.Button,
                onClickLabel = flip, enabled = !exporting) { reverse = !reverse }
            Image(image, face.description, Modifier.fillMaxWidth().aspectRatio(image.width.toFloat() / image.height)
                .testTag(if (backside) "bar.reply.back" else "bar.reply.front")
                .graphicsLayer {
                    val angle = turn.value
                    rotationY = if (angle < 90f) angle else angle - 180f
                    cameraDistance = 26f * density
                    shadowElevation = 4.dp.toPx() * (1f - kotlin.math.abs(rotationY) / 12f).coerceIn(0f, 1f)
                    clip = true
                }.then(control))
        }
        val narrow = LocalDensity.current.fontScale > 1.22f
        Row(Modifier.fillMaxWidth().padding(top = 13.dp), horizontalArrangement = Arrangement.spacedBy(9.dp),
            verticalAlignment = Alignment.CenterVertically) {
            if (art.back != null) {
                InkButton(flip, { reverse = !reverse }, Modifier.weight(1f).testTag("bar.reply.flip"),
                    kind = InkButtonKind.Secondary, icon = if (narrow) null else Icons.Outlined.Flip, enabled = !exporting)
            }
            InkButton(share, {
                exporting = true
                scope.launch {
                    try {
                        val file = ReplyPress.export(context.applicationContext, face)
                        val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "image/png"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            clipData = ClipData.newUri(context.contentResolver, share, uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        context.startActivity(Intent.createChooser(send, share))
                    } catch (cancelled: CancellationException) { throw cancelled }
                    catch (_: Exception) { failed = true }
                    finally { exporting = false }
                }
            }, Modifier.weight(1.1f).testTag("bar.reply.share"), icon = if (narrow) null else Icons.Outlined.Share,
                enabled = !exporting && backside == reverse)
        }
    }
}
