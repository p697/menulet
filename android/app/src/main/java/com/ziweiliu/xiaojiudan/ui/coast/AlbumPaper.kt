package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Verified
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import androidx.compose.ui.zIndex
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.core.CocktailAtlas.Plate
import com.ziweiliu.xiaojiudan.ui.LocalWords
import com.ziweiliu.xiaojiudan.ui.art.artColor
import com.ziweiliu.xiaojiudan.ui.ink.*
import kotlin.math.*
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

private val corners = RoundedCornerShape(6.dp)

@Composable internal fun Modifier.bookStack(): Modifier {
    val ink = LocalInk.current
    return shadow(8.dp, corners, clip = false, ambientColor = sepia, spotColor = sepia)
        .drawWithCache {
            val edge = CornerRadius(5.dp.toPx())
            val rule = ink.inkSoft.copy(alpha = .48f)
            onDrawBehind {
                for (i in 3 downTo 1) {
                    val inset = i.dp.toPx() * .55f
                    val at = Offset(inset, i * 1.65.dp.toPx())
                    val area = Size((size.width - inset * 2).coerceAtLeast(0f), size.height)
                    drawRoundRect(rule, at, area, edge)
                    drawRoundRect(ink.paperShade, at - Offset(0f, .7.dp.toPx()), area, edge)
                }
            }
        }.clip(corners).border(.55.dp, ink.inkFaint.copy(alpha = .58f), corners)
}

/** The next sheet stays almost still underneath the turning one. Draw and layer reads only during a drag. */
@Composable internal fun Modifier.turnPaper(
    number: Int, motion: Boolean, overlay: Boolean = false, offsetOf: () -> Float,
): Modifier {
    if (!motion) return this
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val sign = if (rtl) -1f else 1f
    fun delta() = offsetOf().coerceIn(-1f, 1f)
    return zIndex(if (overlay) 1f else -number.toFloat()).graphicsLayer {
        val offset = delta()
        translationX = if (overlay) -offset * size.width * sign else min(offset, 0f) * size.width * .84f * sign
        transformOrigin = TransformOrigin(if (rtl) 1f else 0f, .5f)
        rotationY = -15f * max(offset, 0f) * sign
        cameraDistance = 24f * density
        clip = true
    }.drawWithCache {
        val ink = Color(0xFF392408)
        val shades = listOf(Color.Transparent, ink.copy(alpha = .18f), Color(0x85FFFBE9), ink.copy(alpha = .21f))
        val seam = Brush.horizontalGradient(if (rtl) shades.asReversed() else shades,
            if (rtl) 0f else size.width * .80f, if (rtl) size.width * .20f else size.width)
        onDrawWithContent {
            drawContent()
            val offset = delta()
            if (offset < 0f) drawRect(ink.copy(alpha = -.21f * offset))
            if (offset > 0f) drawRect(seam, alpha = sin(offset * PI.toFloat()).coerceAtLeast(0f))
        }
    }
}

@Composable internal fun AlbumSpread(
    plates: List<Plate>, catalog: Catalog, split: Boolean, compare: Boolean,
    short: Boolean, open: (String) -> Unit, modifier: Modifier,
) {
    val ink = LocalInk.current
    val words = LocalWords.current
    val wash = if (ink.night) Color(0xFF18372F) else Color(0xFFFFFCF4)
    val page = ink.copy(paper = wash)
    val details = remember(plates, catalog, compare, words) {
        if (!compare) emptyMap() else plates.groupBy { it.recipe.cocktailID }.values.flatMap { family ->
            val versions = family.map { it.recipe }
            versions.map { it.id to CocktailAtlas.difference(it, versions, catalog, words) }
        }.toMap()
    }
    val spread = split && plates.size > 1 && !(compare && plates.size == 3)
    Box(modifier.paper(page).drawWithCache {
        val spine = if (ink.night) Color(0xB100100B) else Color(0x685E3D13)
        val edge = Brush.horizontalGradient(listOf(spine.copy(alpha = .05f), Color.Transparent,
            Color.Transparent, spine.copy(alpha = .045f)))
        val width = min(size.width * .064f, 44.dp.toPx())
        val gutter = Brush.horizontalGradient(
            0f to Color.Transparent, .43f to spine.copy(alpha = .11f), .50f to spine,
            .53f to ink.shine.copy(alpha = .15f), .55f to spine.copy(alpha = .12f), 1f to Color.Transparent,
            startX = size.width / 2f - width, endX = size.width / 2f + width)
        onDrawWithContent {
            drawRect(edge)
            drawContent()
            if (spread) drawRect(gutter)
        }
    }.padding(horizontal = if (short) 4.dp else 9.dp, vertical = if (short) 3.dp else 8.dp)) {
        val hero = !compare || !split && plates.size == 3
        val rest = if (hero) plates.drop(1) else plates
        val compact = short || plates.size == 4
        val companions = @Composable { area: Modifier ->
            val rows = if (rest.size > 3) 2 else 1
            val perRow = if (rows == 2) 2 else rest.size
            Column(area) {
                for (row in 0 until rows) {
                    Row(Modifier.weight(1f).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        for (plate in rest.drop(row * perRow).take(perRow)) {
                            AlbumPlate(plate, Modifier.weight(1f).fillMaxHeight(), open,
                                compact = compact, difference = details[plate.recipe.id])
                        }
                    }
                    if (row + 1 < rows && compare) HandRule(Modifier.height(3.dp).padding(horizontal = 10.dp),
                        color = ink.inkFaint.copy(alpha = .6f))
                }
            }
        }
        val lead = @Composable { area: Modifier ->
            val first = plates.first()
            AlbumPlate(first, area, open, main = true, numbered = true, compact = short,
                difference = details[first.recipe.id])
        }
        when {
            !hero -> companions(Modifier.fillMaxSize())
            rest.isEmpty() -> lead(Modifier.fillMaxSize())
            split -> Row(Modifier.fillMaxSize()) {
                lead(Modifier.weight(1f).fillMaxHeight())
                companions(Modifier.weight(1f).fillMaxHeight())
            }
            else -> Column(Modifier.fillMaxSize()) {
                val fraction = if (compare) .53f else .64f
                lead(Modifier.weight(fraction).fillMaxWidth())
                HandRule(Modifier.padding(horizontal = 11.dp, vertical = 4.dp).height(2.dp),
                    seed = 140L, color = ink.inkFaint.copy(alpha = .76f))
                companions(Modifier.weight(1f - fraction).fillMaxWidth())
            }
        }
    }
}

@Composable internal fun AlbumPlate(
    plate: Plate, modifier: Modifier, open: (String) -> Unit,
    main: Boolean = false, thumb: Boolean = false, compact: Boolean = false, numbered: Boolean = false,
    difference: String? = null,
) {
    val item = plate.recipe
    val ink = LocalInk.current
    val type = LocalInkType.current
    val words = LocalWords.current
    val name = words.recipeName(item)
    val subtitle = item.nameEn.takeIf { it.isNotBlank() && !it.equals(name, true) }
    val edition = if (plate.versioned) words.tr(item.versionName) else null
    val scale = LocalDensity.current.fontScale
    BoxWithConstraints(modifier.testTag("album.plate." + item.id)
        .clickable(role = Role.Button, onClickLabel = words.tr("查看配方")) { open(item.id) }
        .padding(horizontal = if (compact) 4.dp else 7.dp, vertical = 4.dp), contentAlignment = Alignment.Center) {
        val tight = maxHeight < 192.dp || maxWidth < 148.dp || scale > 1.35f
        val tall = maxHeight > 244.dp
        val narrow = maxWidth < 229.dp
        val titleSize = when {
            main && !compact && !narrow && name.length <= 17 -> if (maxWidth > 420.dp) 34f else 26f
            main && !tight -> if (compact) 20f else 21f
            tight -> 14f
            narrow || compact -> 16f
            else -> 19f
        }
        val sideways = maxHeight < 182.dp && maxWidth > maxHeight * 1.36f
        val note = if (main && (!compact || maxHeight > 346.dp) && maxHeight > 281.dp && difference == null)
            words.recipeContent(item, item.tagline) else null
        val caption = @Composable { area: Modifier ->
            Column(area, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                Text(name, style = type.item(titleSize), color = ink.ink, textAlign = TextAlign.Center,
                    maxLines = if (tight && !tall && difference != null) 1 else 2, overflow = TextOverflow.Ellipsis)
                if (subtitle != null && !thumb && (!tight || scale < 1.20f && difference == null)) {
                    Text(subtitle, color = if (ink.night) ink.inkSoft else Color(0xFF754A27),
                        style = type.english(if (main && !compact) 21f else if (tight) 13f else 16f),
                        maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
                }
                if (edition != null) Text(edition, style = type.caption(if (tight) 11.5f else 13f),
                    maxLines = if (tall) 3 else if (tight) 1 else 2, color = ink.accent, overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center)
                if (!note.isNullOrBlank() || difference != null) {
                    Text(difference ?: note.orEmpty(), Modifier.padding(top = if (main) 6.dp else 2.dp, start = 2.dp, end = 2.dp),
                        style = type.body(if (main && !compact) 15f else if (tight) 12.5f else 13f),
                        textAlign = TextAlign.Center, color = ink.ink,
                        maxLines = if (tall && difference != null) 4 else if (tight && !tall) 1 else 2,
                        overflow = TextOverflow.Ellipsis)
                }
            }
        }
        if (sideways) Row(Modifier.fillMaxSize(), verticalAlignment = Alignment.CenterVertically) {
            AlbumImage(item, Modifier.weight(1f).fillMaxHeight(), main, thumb)
            caption(Modifier.weight(1f))
        } else Column(Modifier.fillMaxWidth().height(minOf(maxHeight, maxWidth * 1.10f + if (main) 149.dp else 102.dp)),
            horizontalAlignment = Alignment.CenterHorizontally) {
            AlbumImage(item, Modifier.weight(1f).fillMaxWidth(), main, thumb)
            caption(Modifier.fillMaxWidth())
        }
        if (numbered) Text("Fig. " + plate.figure.toString().padStart(3, '0'),
            Modifier.align(Alignment.TopStart).padding(top = 2.dp), color = ink.inkSoft,
            style = type.hand(if (thumb || compact) 12f else 16f), maxLines = 1)
        if (plate.stamped) {
            Box(Modifier.align(Alignment.TopEnd).rotate(-11f).size(if (main) 33.dp else 25.dp), contentAlignment = Alignment.Center) {
                HandCircle(Modifier.fillMaxSize(), color = ink.accent)
                Icon(Icons.Outlined.Verified, words.tr("已试调"), tint = ink.accent, modifier = Modifier.fillMaxSize(.68f))
            }
        } else if (main && !tight) {
            ColorSamples(item, Modifier.align(Alignment.TopEnd).padding(top = 5.dp))
        }
    }
}

@Composable internal fun ColorSamples(item: Recipe, modifier: Modifier) {
    val samples = remember(item.look.colors) { item.look.colors.take(3).map { artColor(it) } }
    Canvas(modifier.size(49.dp, 14.dp)) {
        samples.forEachIndexed { i, color ->
            val at = Offset(size.width - (i + .52f) * 16.dp.toPx(), size.height / 2)
            rotate(15f - i * 11, at) {
                drawOval(color.copy(alpha = .56f), at - Offset(6.5.dp.toPx(), 6.dp.toPx()),
                    Size(13.dp.toPx(), 12.dp.toPx()))
                drawCircle(color, 5.dp.toPx(), at, alpha = .68f)
            }
        }
    }
}

private fun sampleFor(path: String?, main: Boolean, thumb: Boolean): Int = if (path?.endsWith(".jpg") == true) {
    if (main) 2 else if (thumb) 8 else 4
} else if (main) 1 else if (thumb) 4 else 2

/** Jump directly to a prepared sheet. Native long-distance pager seeking can expose an empty, unrelated page. */
internal suspend fun prepareSpread(
    context: android.content.Context, entries: List<Plate>, main: Boolean,
) = withContext(CoastArt.worker) {
    entries.forEachIndexed { i, plate ->
        ensureActive()
        val path = CoastArt.original(plate.recipe) ?: return@forEachIndexed
        CoastArt.load(context, path, sampleFor(path, main && i == 0, false))
    }
}

@Composable private fun AlbumImage(item: Recipe, modifier: Modifier, main: Boolean, thumb: Boolean) {
    val path = CoastArt.original(item)
    val night = LocalInk.current.night
    if (night && path != null) {
        // By lamplight the print is lifted off its paper, so it needs no light behind it.
        val plate = rememberPlate(item.id, small = !main)
        Box(modifier, contentAlignment = Alignment.Center) { if (plate != null) Image(plate, null, Modifier.fillMaxSize().scale(1.065f)) }
        return
    }
    val sample = sampleFor(path, main, thumb)
    val image = coastBitmap(path, sample) ?: path?.let { CoastArt.cached(it, sampleFor(it, false, true)) }
    Box(modifier, contentAlignment = Alignment.Center) {
        if (night) Box(Modifier.fillMaxSize().drawBehind {
            drawCircle(Brush.radialGradient(listOf(cream.copy(alpha = .80f), cream.copy(alpha = .48f),
                cream.copy(alpha = 0f)), center, size.minDimension * .53f), radius = size.minDimension * .53f)
        })
        if (image != null) Image(image, null, Modifier.fillMaxSize().scale(1.065f))
    }
}
