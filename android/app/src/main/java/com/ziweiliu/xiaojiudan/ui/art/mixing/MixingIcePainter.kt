package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure

/**
 * Use the finished drink's crystal geometry and optical material while retaining tutorial choreography.
 * All hand-inked edges are cached in local space; animation changes only the particle's rigid transform.
 */
internal object MixingIcePainter {
    private data class Key(
        val size: Double, val id: Int, val variant: Int, val sphere: Boolean = false, val crushed: Boolean, val seed: Long,
    )

    class Drawing(
        val crystal: DrinkIce.Piece, val outline: Path, val highlight: Path, val crushed: Boolean, val frosted: Boolean,
    )

    private val pen = Pens.hairline.scaled(1f, minimumWidth = 0.35f)
    private val defaultColor = RGB("#EEF2EC")

    private fun drawing(key: Key): Drawing {
        val crushed = key.crushed
        val crystal = DrinkIce.piece(Pt.zero, key.size, 0.0, key.sphere, crushed, key.variant)
        val seed = key.seed
        return Drawing(
            crystal,
            outline = inkOnce(trimmed(crystal.shape, 0.07, 0.87), pen, seed),
            highlight = if (!crushed || key.id % 3 == 0) inkOnce(crystal.highlight, pen, seed + 1) else Path(),
            crushed = crushed, frosted = crushed && key.id % 4 == 0,
        )
    }

    /** SwiftUI `trimmedPath(from:to:)` for the single closed contour of a crystal. */
    private fun trimmed(path: Path, from: Double, to: Double): Path {
        val measure = PathMeasure()
        measure.setPath(path, false)
        val length = measure.length
        val result = Path()
        if (length > 0f) measure.getSegment((length * from).toFloat(), (length * to).toFloat(), result, true)
        return result
    }

    // Bound retained ink paths when browsing many recipes and both art styles (oldest first, as iOS).
    private val drawings = object : LinkedHashMap<Key, Drawing>(64, .75f, false) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Key, Drawing>?) = size > 1024
    }

    fun artwork(size: Double, id: Int, sphere: Boolean = false, crushed: Boolean? = null, seed: Long? = null, variant: Int? = null): Drawing {
        val key = Key(size, id, variant ?: id, sphere, crushed ?: (size <= 14 && !sphere), seed ?: (872L + id))
        synchronized(drawings) { drawings[key]?.let { return it } }
        val art = drawing(key)
        synchronized(drawings) { return drawings.getOrPut(key) { art } }
    }

    fun draw(
        size: Double, id: Int, sphere: Boolean = false, theme: MixTheme,
        color: RGB = defaultColor, crushed: Boolean? = null, seed: Long? = null,
        submergedClip: Path? = null, variant: Int? = null, context: Gfx,
    ) {
        val art = artwork(size, id, sphere, crushed, seed, variant)
        DrinkIce.fill(art.crystal, context, Affine.identity, theme, color, art.frosted)
        if (submergedClip != null) {
            val liquid = context.copy()
            liquid.clip(submergedClip)
            liquid.fill(art.crystal.shape, color.color.opacity(if (theme.isNight) 0.10 else 0.07))
        }
        context.fill(art.outline, theme.inkSoft.opacity(if (art.crushed) 0.22 else 0.40))
        context.fill(art.highlight, theme.shine.opacity(0.88))
    }
}
