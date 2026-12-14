package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import com.ziweiliu.xiaojiudan.core.BarCup
import kotlin.math.*

// Separate one leaf along its teeth. Vary its twist and fold independently of the garnish sprig.
private val leafEdge = Path().apply {
    moveTo(127f, 23f)
    cubicTo(174f, 55f, 160f, 79f, 125f, 110f)
    cubicTo(83f, 92f, 91f, 58f, 127f, 23f)
    close()
}

internal fun DrawScope.herbs(p: GlassProfile, cup: BarCup, materials: StageMaterials, f: BarFrame, level: Float) {
    val leaves = materials.leaves ?: return
    val adding = f.motion == Motion.Drop && f.effect == "mintLeaves"
    val pressing = f.motion == Motion.Muddle
    val compress = when {
        pressing -> f.aim * smooth(f.phase * 5f)
        cup.pressed -> .8f
        else -> 0f
    }
    val depth = (p.floor - level) * .22f
    val wash = smooth(depth * .14f)
    val count = cup.mintLeaves
    for (i in 0 until count) {
        val t = if (adding) ((f.phase - .29f * i / count) / .7f).coerceIn(0f, 1f) else 1f
        val bend = sin(i * 4.17f)
        val height = if (i % 4 == 2) depth else 0f
        val base = p.floor - 19f - height + bend * 9f + compress * 5f
        val y = (-115f).mixTo(base, t * t * (.94f + .06f * t))
        val span = (p.width(base - 8f) - 18f).coerceAtLeast(4f)
        val x = 240 + span * (.58f + .15f * compress) * cos(i * 2.38f) + (1f - t) * 14f * sin(13f * t + i)
        val drift = if (f.motion == Motion.Stir) sin(6.28f * f.laps + i) * sin(PI.toFloat() * f.phase) else 0f
        val fold = (.56f + .1f * bend - .08f * compress) * (p.width(base) / 46f).coerceIn(.46f, 1f)
        fun DrawScope.leaf() {
            withTransform({
                translate(x + drift * 12f, y)
                scale(fold, fold * (.64f + .53f * (1f - t)), Offset.Zero)
                rotate(77f + bend * 33f + i * 145f + 280f * (1 - t) + drift * 40f, Offset.Zero)
                translate(-126f, -67f)
            }) {
                clipPath(leafEdge) { drawImage(leaves, alpha = 1f - .34f * wash, filterQuality = FilterQuality.Medium) }
                drawPath(leafEdge, crystal.copy(alpha = .48f), style = Stroke(1.1f))
            }
        }
        if (y < p.rim) leaf() else clipPath(p.body) { leaf() }
    }
}

internal fun DrawScope.muddler(p: GlassProfile, materials: StageMaterials, f: BarFrame) {
    if (materials.muddler == null) return
    val compress = f.aim * smooth(f.phase * 5f)
    val enter = smooth(f.phase / .27f)
    val leave = smooth((f.phase - .77f) / .23f)
    val y = (-68f).mixTo(p.floor - 57f + 42f * compress, enter - leave)
    withTransform({
        translate(240 + sin(f.time * 6f) * 6f * compress, y)
        rotate(5f - compress * 6f, Offset.Zero)
        scale((p.width(p.floor - 25f) / 96f).coerceIn(.57f, .94f), (p.floor - 36f) / 217f, Offset.Zero)
    }) {
        clipRect(-49f, -246f, 48f, 5f) {
            rotate(-41f, Offset.Zero) {
                translate(-51f, -181f) { drawImage(materials.muddler, filterQuality = FilterQuality.Medium) }
            }
        }
    }
}
