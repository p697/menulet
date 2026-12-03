package com.ziweiliu.xiaojiudan.ui.art.mixing

import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import com.ziweiliu.xiaojiudan.core.DrinkLook
import com.ziweiliu.xiaojiudan.core.Garnish
import com.ziweiliu.xiaojiudan.core.Glassware
import com.ziweiliu.xiaojiudan.core.Ice
import com.ziweiliu.xiaojiudan.core.VesselShape
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingMotion.Pose
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import com.ziweiliu.xiaojiudan.ui.ink.InkRandom
import com.ziweiliu.xiaojiudan.ui.ink.Pen
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * One uninterrupted, hand-drawn counter performance (iOS `MixingRenderer`). The renderer uses the choreography's actual
 * contact points. `draw` expects a context already mapped into `MixingStage.bounds`.
 */
internal class MixingRenderer(
    val storyboard: MixingStoryboard,
    val time: Double,
    val theme: MixTheme,
    val symbols: MixingSymbols,
) {
    val frame: MixingStoryboard.Frame = storyboard.frame(time)
    val emphasis: MixingEmphasis = MixingEmphasis(storyboard, time)
    val motion: MixingMotion.Snapshot
    val geometry: MixGlass = MixGlass.make(storyboard.drink.glass).preparation
    private val total: Double
    private val measureCapacity: Double
    private val layeredBatches: List<Pair<Int, String>>
    private val bucketOcclusion: Path
    private val bucketOcclusionBounds: Rct
    private val vessel: Vessel = storyboard.vessel(time)
    private val transfer: MixingVesselTransfer? = MixingVesselTransfer(storyboard, time)
    private val servingCrystals: List<MixingServingIce.Crystal> = MixingServingIce.crystals(storyboard.drink)

    init {
        // A complete bar needs the finished glass to keep its own clear space on
        // the counter. Hold the serving pose; the final emphasis and caption
        // provide the reveal without moving the glass through parked utensils.
        val serve = storyboard.beats.indexOfFirst { it.action == Action.Serve }
        val stageTime = if (serve >= 0) min(time, storyboard.start(serve)) else time
        val stageFrame = storyboard.frame(stageTime)
        val snapshot = MixingMotion.sample(storyboard, stageTime)
        // Undo only the existing presentation dim, then apply a gentle, reversible focus.
        // Semantic visibility (e.g. an unused receiver) remains exactly as in production.
        for (key in snapshot.poses.keys.toList()) {
            val hero = key == "shaker" || key == "lid" || key == "receiver"
            val oldFocus = if (hero) 1.0 else 1 - snapshot.focus * MixingStage.backgroundFade
            val oldPresentation = if (key == "glass" || key == "sidecar" || key == "straw" || key.startsWith("garnish.")) 1.0
                else 1 - stageFrame.presented * 0.8
            val pose = snapshot.poses.getValue(key)
            snapshot.poses[key] = pose.copy(opacity = pose.opacity / max(0.001, oldFocus * oldPresentation) * emphasis.opacity(key))
        }
        motion = snapshot
        val bucket = motion.poses.getValue("ice.bucket")
        bucketOcclusion = MixingToolPainter.bucketFront.applying(
            Affine.translation(bucket.x, bucket.y).rotated(bucket.rotation * PI / 180).scaledBy(bucket.scale, bucket.scale))
        bucketOcclusionBounds = bucketOcclusion.boundingRect
        // Separately blended batches keep their own palette while they are still in the jug.
        // The finished glass receives those batches in order; its first layer cannot recolor the next batch.
        layeredBatches = if (storyboard.drink.look.layered && storyboard.beats.count { it.action == Action.Blend } > 1) {
            val transfers = storyboard.beats.indices.filter { storyboard.beats[it].action == Action.Dump }
            transfers.zip(storyboard.drink.look.colors)
        } else emptyList()
        measureCapacity = MixingJigger.capacity(storyboard)
        total = max(1.0, storyboard.frame(storyboard.duration).liquids.sumOf { it.serving })
    }

    // Every derived quantity depends only on (storyboard, time); each is computed once per frame instead of per use.
    private val serving: Double by lazy(LazyThreadSafetyMode.NONE) { frame.liquids.sumOf { it.serving } }
    private val mixing: Double by lazy(LazyThreadSafetyMode.NONE) { frame.liquids.sumOf { it.mixing } }
    private val measured: Double by lazy(LazyThreadSafetyMode.NONE) { frame.liquids.sumOf { it.measure } }
    private val mixed: RGB by lazy(LazyThreadSafetyMode.NONE) {
        val batch = layeredBatches.firstOrNull { time < storyboard.start(it.first) + storyboard.beats[it.first].duration }
            ?: layeredBatches.lastOrNull()
        if (batch != null) return@lazy RGB(batch.second)
        var sum = 0.0
        var color = RGB("#EEF2EC")
        for ((ingredient, liquid) in storyboard.ingredients.zip(frame.liquids)) {
            val weight = liquid.mixing + liquid.serving
            if (weight <= 0) continue
            color = color.mix(RGB(ingredient.color), weight / (sum + weight))
            sum += weight
        }
        color.mix(RGB(storyboard.drink.look.colors.firstOrNull() ?: "#EEF2EC"), blended)
    }
    private val blended: Double by lazy(LazyThreadSafetyMode.NONE) {
        val index = storyboard.beats.indexOfFirst {
            it.action == Action.Shake || it.action == Action.Stir || it.action == Action.Blend || it.action == Action.Whisk
        }
        if (index < 0) return@lazy frame.additions.minOrNull() ?: 0.0
        val beat = storyboard.beats[index]
        val progress = (time - storyboard.start(index)) / beat.duration
        max(frame.additions.minOrNull() ?: 0.0, MixingStoryboard.ease(MixingStoryboard.unit(progress, 0.15, 0.78)))
    }
    private val measureColor: RGB
        get() {
            val i = frame.liquids.indices.firstOrNull { frame.liquids[it].measure > 0 } ?: return mixed
            return RGB(storyboard.ingredients[i].color)
        }

    private fun pose(key: String): Pose = motion.poses.getValue(key)
    private fun transform(pose: Pose): Affine =
        Affine.translation(pose.x, pose.y).rotated(pose.rotation * PI / 180).scaledBy(pose.scale, pose.scale)
    private val glassTransform: Affine by lazy(LazyThreadSafetyMode.NONE) {
        Affine.translation(-50.0, -134.0).concatenating(transform(pose("glass")))
    }
    private fun layer(context: Gfx, pose: Pose): Gfx {
        val result = context.copy()
        result.concatenate(transform(pose))
        result.opacity *= pose.opacity
        return result
    }
    private val glassSurface: Pt by lazy(LazyThreadSafetyMode.NONE) {
        val fill = min(max(storyboard.drink.look.fill, 0.2), 1.0) * max(0.0, serving / total)
        Pt(50.0, geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * fill).applying(glassTransform)
    }
    private val vesselPainter: MixingVesselPainter by lazy(LazyThreadSafetyMode.NONE) { MixingVesselPainter(vessel, theme) }
    private val shakerPolygon: List<Pt> get() = vesselPainter.polygon
    private val shakerBody: Path get() = vesselPainter.interior
    private val rolling: Double by lazy(LazyThreadSafetyMode.NONE) {
        if (storyboard.beats[frame.beat].action == Action.Roll) MixingStoryboard.rollingPortion(frame.progress) else 0.0
    }
    private val batter: Double by lazy(LazyThreadSafetyMode.NONE) {
        val egg = storyboard.ingredients.indexOfFirst { it.vessel == VesselShape.egg && it.isSolid }
        val shake = storyboard.beats.indexOfFirst { it.action == Action.Shake }
        if (vessel == Vessel.shaker && egg >= 0 && shake >= 0) {
            val progress = (time - storyboard.start(shake)) / storyboard.beats[shake].duration
            return@lazy 0.10 * frame.additions[egg] *
                MixingStoryboard.ease(MixingStoryboard.unit(progress, 0.0, 0.75)) *
                (1 - frame.strained)
        }
        val whisk = storyboard.beats.indexOfFirst { it.action == Action.Whisk }
        if (vessel != Vessel.bowl || whisk < 0) return@lazy 0.0
        val progress = (time - storyboard.start(whisk)) / storyboard.beats[whisk].duration
        0.28 * MixingStoryboard.ease(MixingStoryboard.unit(progress, 0.0, 0.75)) * (1 - frame.strained)
    }
    private val shakerFraction: Double by lazy(LazyThreadSafetyMode.NONE) {
        val base = batter + mixing * (1 - rolling) * (1 - (transfer?.poured ?: 0.0)) / max(210.0, total / 0.64)
        MixingIceDisplacement.fraction(base, frame.mixingIce * 0.11 * min(mixing / 12, 1.0),
            shakerPolygon, pose("shaker"), motion.ice)
    }

    fun draw(context: Gfx) {
        val stage = context.copy()
        stage.opacity *= 0.9
        val holdsGarnish = storyboard.drink.garnish.any { MixingGarnishDish.holds(it) }
        MixingStagePainter(theme).draw(holdsGarnish, stage)
        rackLabels(context)
        ingredients(false, context)
        val usesIce = storyboard.beats.any { it.action == Action.Ice }
        if (usesIce) iceBucket(context)
        garnishes(true, context)
        if (holdsGarnish) {
            MixingStagePainter(theme).dishFront(stage)
        }
        val shadow = layer(context, pose("glass.shadow"))
        shadow.translateBy(-50.0, -134.0)
        val shadowSpec = storyboard.drink.copy(pour = serving / total)
        DrinkPainter(shadowSpec, theme).drawShadow(shadow)
        workingTools(context)
        processTools(context)
        if (storyboard.usesMixingVessel) {
            val appliance = layer(context, pose("appliance"))
            appliance.opacity *= 1 - (transfer?.replacement ?: 0.0)
            vesselPainter.appliance(processing, appliance)
            shaker(context)
        }
        transfer?.let { transfer ->
            val receiver = layer(context, transfer.receiver)
            val painter = MixingVesselPainter(transfer.destination, theme)
            receiver.fill(painter.body, theme.shine.opacity(0.15))
            freeLiquid(receiver, painter.interior, painter.polygon, 0.0,
                min(0.82, mixing * transfer.poured / max(210.0, total / 0.64)), mixed)
            receiver.ink(painter.outline, theme.line, theme.ink, 2480)
            painter.details(0.0, time, receiver)
            val motor = layer(context, pose("appliance"))
            motor.opacity *= transfer.replacement
            painter.appliance(0.0, motor)
        }
        cup(context)
        if (storyboard.hasSidecar) sidecar(context)
        receiver(context)
        val submerged = context.copy()
        val current = storyboard.beats[frame.beat]
        submerged.clip(
            if (storyboard.target(current) == Destination.mixing) shakerBody.applying(transform(pose("shaker")))
            else geometry.bowl.applying(glassTransform))
        submerged.opacity *= 0.27
        workingTools(submerged)
        if (storyboard.beats.any { (it.action as? Action.Pour)?.measured == true }) {
            jigger(context)
        }
        if (usesIce) scoop(context)
        if (storyboard.shaken) lid(context)
        if (vessel == Vessel.blender || storyboard.beats.any { it.action == Action.Decant(Vessel.blender) }) {
            val lid = layer(context, pose("blender.lid"))
            lid.fill(blenderLid, theme.paperShade)
            lid.ink(blenderLid, theme.line, theme.inkSoft, 2465)
        }
        // Far ice first, near ice last. Its orbit changes projected depth continuously.
        for (particle in motion.ice.filter { it.landed && it.target != "glass" }.sortedBy { it.pose.scale }) {
            ice(particle, context)
        }
        for (particle in motion.ice) if (!particle.landed) ice(particle, context)
        for (particle in motion.solids) solid(particle, context)
        if (geometry.opaqueBody != null) {
            val finish = layer(context, pose("glass"))
            finish.translateBy(-50.0, -134.0)
            finish.opacity *= max(frame.garnished, frame.presented)
            DrinkPainter(storyboard.drink.copy(garnish = emptyList()), theme).draw(finish, castsShadow = false)
        }
        if (storyboard.usesMixingVessel) {
            val glassWall = layer(context, pose("shaker"))
            vesselPainter.reflections(glassWall)
        }
        // The steel plate and spring sit in front of the retained ice and the glass reflections.
        if (vessel == Vessel.shaker || vessel == Vessel.mixingGlass || vessel == Vessel.pitcher) strainer(context)
        for (drop in motion.drops) {
            if (drop.pose.opacity <= 0.001) continue
            val index = drop.ingredient ?: continue
            val local = layer(context, drop.pose)
            val r = drop.size
            val shape = ellipsePath(Rct(-r, -r, r * 2, if (drop.landed) r * 1.2 else r * 2.8))
            local.fill(shape, theme.illustrationPaper.mix(RGB(storyboard.ingredients[index].color), 0.9).color)
            local.stroke(shape, theme.inkSoft.opacity(0.35), 0.35)
        }
        // An ingredient in the bartender's foreground must pass in front of parked utensils
        // as well as glassware; returning bottles can cross the back-bar strainer's silhouette.
        ingredients(true, context)
        for (stream in motion.streams) pour(stream, context)
        settlingRipples(context)
        motion.poses["fineStrainer"]?.let { position ->
            val filter = layer(context, position)
            MixingProcessPainter(theme).fineStrainer(filter)
        }
        motion.poses["straw"]?.let { position ->
            val straw = layer(context, position)
            val height = geometry.liquidBottom - geometry.rim.center.y + 30
            val stem = roundedPath(Rct(-2.0, -height, 4.0, height), 1.5)
            straw.fill(stem, theme.illustrationPaper.color)
            straw.ink(stem, theme.line, theme.inkSoft, 2750)
        }
        garnishes(false, context)
    }

    private fun rackLabels(context: Gfx) {
        for (i in storyboard.ingredients.indices) {
            val weight = emphasis.ingredient(i)
            val rack = pose("rack.$i")
            val x = rack.x
            // Preserve the shelf's edge fade for recipes with more than five items.
            val visibility = rack.opacity / emphasis.opacity("rack.$i")
            for (accent in booleanArrayOf(false, true)) {
                val alpha = if (accent) weight else 0.86 * (1 - weight)
                val label = context.copy()
                label.opacity *= alpha * visibility
                symbols.label(label, i, accent = accent, top = Pt(x, -1.5 * weight))
            }
            if (weight > 0.001) {
                val line = Path()
                line.move(Pt(x - 18, 35.0))
                line.quad(Pt(x - 18 + 36 * weight, 35.0), Pt(x, 34.5))
                context.stroke(line, theme.accent.opacity(0.9 * weight * visibility), 1.0, StrokeCap.Round)
            }
        }
    }

    private fun ingredients(foreground: Boolean, context: Gfx) {
        for (i in storyboard.ingredients.indices) {
            val ingredient = storyboard.ingredients[i]
            val bottlePose = pose("bottle.$i")
            val rackPose = pose("rack.$i")
            val isForeground = !ingredient.isSolid && (abs(bottlePose.x - rackPose.x) + abs(bottlePose.y - rackPose.y) > 1)
            if (foreground != isForeground) continue
            if (ingredient.isSolid && storyboard.beats.none { it.action == Action.Add(i) }) {
                val rack = pose("rack.$i")
                val prepared = layer(context, Pose(rack.x, MixingStage.shelf - 8, opacity = rack.opacity))
                prepared.opacity *= 1 - frame.additions[i]
                MixingIngredientPainter(theme).draw(ingredient, 13.0, prepared)
            }
            if (!ingredient.isSolid) {
                val bottle = layer(context, pose("bottle.$i"))
                val outlet = MixingMotion.bottleOutlet(ingredient.vessel)
                symbols.bottle(bottle, i, center = Pt(30 - outlet.x, 50 - outlet.y))
            }
        }
    }

    private fun cup(context: Gfx) {
        val cup = layer(context, pose("glass"))
        cup.translateBy(-50.0, -134.0)
        val look = storyboard.drink.look
        if (geometry.opaqueBody != null) {
            val spec = storyboard.drink.copy(
                pour = serving / total, garnish = emptyList(), ice = Ice.none,
                look = DrinkLook(colors = listOf(mixed.hex), opacity = look.opacity, foam = false, bubbles = false, fill = look.fill),
            )
            DrinkPainter(spec, theme).draw(cup, revealInterior = true, castsShadow = false)
        } else {
            var spec = storyboard.drink.copy(pour = serving / total, garnish = emptyList(), ice = Ice.none)
            if (spec.pour < 0.999 || blended < 1) {
                spec = spec.copy(look = DrinkLook(colors = listOf(mixed.hex), opacity = look.opacity,
                    foam = false, bubbles = look.bubbles, fill = look.fill))
            }
            val floatIndices = storyboard.beats.mapNotNull { beat ->
                val action = beat.action
                if (action is Action.Float && storyboard.target(beat) == Destination.serving) action.index else null
            }
            if (floatIndices.isNotEmpty()) {
                val floated = floatIndices.toSet()
                val base = frame.liquids.withIndex().filter { it.index !in floated }.sumOf { it.value.serving }
                val colors = mutableListOf<String>()
                val weights = mutableListOf<Double>()
                if (base > 0.001) {
                    colors += look.colors.firstOrNull() ?: mixed.hex
                    weights += base
                }
                for (i in floatIndices) {
                    if (frame.liquids[i].serving <= 0.001) continue
                    colors += storyboard.ingredients[i].color
                    weights += frame.liquids[i].serving
                }
                if (colors.isNotEmpty()) {
                    spec = spec.copy(
                        look = DrinkLook(colors = colors, layered = true, opacity = look.opacity, foam = look.foam,
                            bubbles = look.bubbles, fill = look.fill),
                        layerWeights = weights,
                    )
                }
            }
            if (layeredBatches.isNotEmpty()) {
                val colors = mutableListOf<String>()
                val weights = mutableListOf<Double>()
                for ((beat, color) in layeredBatches) {
                    val start = storyboard.start(beat)
                    if (time < start) continue
                    val before = storyboard.frame(start).liquids.sumOf { it.serving }
                    val until = min(time, start + storyboard.beats[beat].duration)
                    val after = storyboard.frame(until).liquids.sumOf { it.serving }
                    if (after - before > 0.001) {
                        colors += color
                        weights += after - before
                    }
                }
                if (colors.isNotEmpty()) {
                    spec = spec.copy(
                        look = DrinkLook(colors = colors, layered = true, opacity = look.opacity, foam = look.foam,
                            bubbles = look.bubbles, fill = look.fill),
                        layerWeights = weights,
                    )
                }
            }
            // Keep the same vessel material before, during and after filling. Only the liquid
            // gets a gravity-aware override when the glass tilts; its walls never switch painters.
            val tilted = abs(pose("glass").rotation) > 0.1
            val meltwater = MixingMeltwater.fraction(storyboard, time)
            DrinkPainter(spec, theme).draw(
                cup, castsShadow = false,
                liquidOverride = if (tilted || meltwater > 0) { liquid -> tiltedLiquid(liquid, meltwater) } else null,
                iceOverride = { ice -> servingIce(ice) },
            )
        }
        if (motion.stir > 0 && storyboard.target(storyboard.beats[frame.beat]) == Destination.serving) {
            val whirl = context.copy()
            whirl.clip(geometry.bowl.applying(glassTransform))
            val surface = glassSurface
            val angle = MixingStirring(frame.progress).angle
            for (i in 0 until 2) {
                val arc = path { arc(Pt.zero, 15 + i * 6.0, angle + i * 2.7, angle + i * 2.7 + 2.4, clockwise = false) }
                    .applying(Affine.scale(1.0, 0.22))
                    .applying(Affine.translation(surface.x, surface.y + i * 5.0))
                whirl.stroke(arc, theme.shine.opacity(motion.stir * 0.7), 1.1)
            }
        }
    }

    /** The glass's liquid layer while it tilts or holds meltwater (iOS `liquidOverride` closure). */
    private fun tiltedLiquid(liquid: Gfx, meltwater: Double) {
        if (!(serving > 0 || meltwater > 0)) return
        val polygon = bowlPolygon(geometry)
        if (polygon.size <= 2) return
        freeLiquid(liquid, geometry.bowl, polygon, pose("glass").rotation,
            storyboard.drink.look.fill * serving / total + meltwater,
            if (serving > 0) mixed else RGB(MixingMeltwater.color))
    }

    private fun receiver(context: Gfx) {
        val position = motion.poses["receiver"] ?: return
        if (position.opacity <= 0.001) return
        val body = layer(context, position)
        body.fill(vesselPainter.body, theme.shine.opacity(0.15))
        if (rolling > 0.001) {
            freeLiquid(body, shakerBody, shakerPolygon, position.rotation,
                min(0.82, mixing * rolling / max(210.0, total / 0.64)), mixed)
        }
        body.ink(vesselPainter.outline, theme.line, theme.ink, 2430)
        vesselPainter.details(0.0, time, body)
    }

    private fun sidecar(context: Gfx) {
        val cup = layer(context, pose("sidecar"))
        cup.translateBy(-50.0, -134.0)
        val amount = frame.liquids.sumOf { it.sidecar }
        val index = frame.liquids.indexOfFirst { it.sidecar > 0 }.takeIf { it >= 0 } ?: 0
        val spec = DrinkSpec(Glassware.shot, DrinkLook(colors = listOf(storyboard.ingredients[index].color), fill = 0.76),
            Ice.none, emptyList(), 824L,
            pour = amount / max(1.0, storyboard.frame(storyboard.duration).liquids.sumOf { it.sidecar }))
        val shadow = layer(context, MixingMotion.groundShadow(pose("sidecar")))
        shadow.translateBy(-50.0, -134.0)
        DrinkPainter(spec, theme).drawShadow(shadow)
        DrinkPainter(spec, theme).draw(cup, castsShadow = false)
    }

    private val processing: Double by lazy(LazyThreadSafetyMode.NONE) {
        val action = storyboard.beats[frame.beat].action
        if (action == Action.Blend) {
            return@lazy MixingStoryboard.ease(MixingStoryboard.unit(frame.progress, 0.20, 0.28)) *
                (1 - MixingStoryboard.ease(MixingStoryboard.unit(frame.progress, 0.72, 0.80)))
        }
        if (action == Action.Heat || action == Action.Whisk) sin(frame.progress * PI) else 0.0
    }

    private fun shaker(context: Gfx) {
        val position = pose("shaker")
        val body = layer(context, position)
        body.fill(vesselPainter.body.offsetBy(1.3, 1.0), theme.shine.opacity(if (theme.isNight) 0.06 else 0.28))
        if (mixing > 0.001 || batter > 0.001) {
            val closed = vessel == Vessel.shaker && frame.sealed >= 0.999
            val shake = MixingShake(if (storyboard.beats[frame.beat].action == Action.Shake) frame.progress else -1.0)
            val polygon = if (closed) MixingVesselGeometry(vessel).sealedPolygon else shakerPolygon
            // Conserve the same liquid area in the complete two-part chamber. Paint only the
            // visible lower glass; the metal tin legitimately hides what strikes the far end.
            val ratio = MixingLiquidSurface.area(shakerPolygon) / MixingLiquidSurface.area(polygon)
            val angle = position.rotation
            val fraction = if (closed) MixingIceDisplacement.fraction(
                (batter + mixing / max(210.0, total / 0.64)) * ratio,
                frame.mixingIce * 0.11 * min(mixing / 12, 1.0) * ratio,
                polygon, position, motion.ice, angle, ratio) else shakerFraction
            if (closed && shake.surfaceActivity > 0) {
                // A thin wet film stays on the glass while the bulk strikes the opaque tin.
                // Its opacity follows the same envelope and drains away before opening.
                val wetWall = body.copy()
                wetWall.clip(shakerBody)
                val tint = (if (mixing > 0.001) mixed else RGB("#F1E7C9")).color
                wetWall.fill(shakerBody, tint.opacity(0.07 * shake.surfaceActivity))
                wetWall.stroke(vesselPainter.outline, tint.opacity(0.18 * shake.surfaceActivity), 8.0, StrokeCap.Round, StrokeJoin.Round)
            }
            val color = if (mixing > 0.001) mixed else RGB("#F1E7C9")
            if (closed && shake.surfaceActivity > 0) {
                shakenLiquid(body, polygon, angle, fraction, color, shake)
            } else {
                freeLiquid(body, shakerBody, polygon, angle, fraction, color)
            }
        }
        body.ink(vesselPainter.outline, if (theme.watercolor) Pens.nib else Pens.regular, theme.ink, 811)
        vesselPainter.details(processing, time, body)
    }

    private fun jigger(context: Gfx) {
        if (pose("jigger").opacity <= 0.001) return
        val tool = layer(context, pose("jigger"))
        MixingToolPainter(theme).jigger(measured / measureCapacity, pose("jigger").rotation, measureColor, tool)
    }

    private fun lid(context: Gfx) {
        if (pose("lid").opacity <= 0.001) return
        val tool = layer(context, pose("lid"))
        MixingToolPainter(theme).tin(pose("lid").rotation, tool)
    }

    private fun strainer(context: Gfx) {
        if (pose("strainer").opacity <= 0.001) return
        val tool = layer(context, pose("strainer"))
        val mouth = pose("shaker").point(Pt(0.0, vesselPainter.mouthY - 1))
        val held = pose("strainer")
        val lift = min(1.0, hypot(held.x - mouth.x, held.y - mouth.y) / 75)
        val vesselShape = MixingVesselGeometry(vessel)
        MixingToolPainter(theme).strainer(lift, vesselShape.halfWidth, vesselShape.rim.ry, tool)
        val seated = 1 - min(1.0, hypot(held.x - mouth.x, held.y - mouth.y) / 12)
        if (seated > 0) {
            val front = layer(context, pose("shaker"))
            front.opacity *= held.opacity * seated
            vesselPainter.strainerSeat(front)
        }
    }

    private fun iceBucket(context: Gfx) {
        if (pose("ice.bucket").opacity <= 0.001) return
        val bucket = layer(context, pose("ice.bucket"))
        val painter = MixingToolPainter(theme)
        painter.bucketInside(bucket)
        painter.bucket(bucket)
    }

    private fun scoop(context: Gfx) {
        if (pose("scoop").opacity <= 0.001) return
        val behindRim = context.copy()
        if (scoopIsBehindBucket(time)) {
            behindRim.clip(bucketOcclusion, inverse = true)
        }
        val tool = layer(behindRim, pose("scoop"))
        MixingToolPainter(theme).scoop(tool)
    }

    /**
     * iOS `MixingStoryboard.scoopIsBehindBucket(at:)` (MixingIce.swift). The scoop is behind the bucket rim only while
     * dipping or parking. After lifting out it travels in front of the back-bar bucket, including when pouring into a
     * glass on the left.
     */
    private fun scoopIsBehindBucket(time: Double): Boolean {
        val additions = storyboard.beats.indices.filter { storyboard.beats[it].action == Action.Ice }
        val event = additions.lastOrNull { storyboard.start(it) <= time } ?: additions.firstOrNull() ?: return false
        val phase = (time - storyboard.start(event)) / storyboard.beats[event].duration
        return phase < MixingMotion.scoopClearsBucket || phase > MixingMotion.scoopReturnsToBucket
    }

    private fun processTools(context: Gfx) {
        val beat = storyboard.beats[frame.beat]
        val processor = MixingProcessPainter(theme)
        if (storyboard.beats.any { it.action == Action.Whisk }) {
            val tool = layer(context, pose("whisk"))
            processor.whisk(tool)
        }
        motion.poses["rinseBowl"]?.takeIf { it.opacity > 0.001 }?.let { position ->
            val bowl = layer(context, position)
            bowl.fill(rinseBowl, theme.paperShade.opacity(0.4))
            bowl.ink(rinseBowl, theme.line, theme.inkSoft, 2480)
            bowl.ink(rinseBowlRim, theme.line, theme.inkSoft, 2481)
        }
        if (beat.action == Action.Rim) {
            val standing = Pose(MixingStage.servingX(storyboard.usesMixingVessel), MixingStage.standing)
            processor.rimDish(MixingStage.rimDish(standing), frame.progress, context)
        }
        if (beat.action == Action.Heat || storyboard.drink.ice == Ice.hot) {
            val glass = layer(context, pose("glass"))
            vesselPainter.steam(Pt(0.0, geometry.rim.center.y - 134), min(1.0, serving / 30), time, glass)
        }
        if (beat.action == Action.Chill) {
            val center = pose("glass").point(Pt(0.0, geometry.rim.center.y - 110))
            processor.chill(center, frame.progress, storyboard.drink.ice == Ice.hot, context)
        }
        if (beat.action == Action.Rest) {
            processor.clock(Pt(178.0, 164.0), frame.progress, context)
        }
        (beat.action as? Action.Prep)?.let { prep ->
            processor.preparation(prep.technique, frame.progress, time, context)
        }
    }

    private fun workingTools(context: Gfx) {
        for ((action, key) in workingToolKeys) {
            val used = storyboard.beats.any { beat ->
                beat.action == action ||
                    (key == "spoon" && beat.action is Action.Float) ||
                    (key == "spoon" && beat.technique == Technique.alongSpoon)
            }
            if (!used) continue
            val tool = layer(context, pose(key))
            if (key == "spoon") {
                MixingToolPainter(theme).spoon(tool)
            } else {
                MixingToolPainter(theme).muddler(tool)
            }
        }
    }

    private fun servingIce(context: Gfx) {
        // Stable ordering at rest matches the finished illustration; stirring supplies depth.
        val particles = sortedStable(motion.ice.filter { it.landed && it.target == "glass" }) { a, b ->
            if (abs(a.pose.scale - b.pose.scale) > 0.000001) a.pose.scale < b.pose.scale else a.id < b.id
        }
        for (particle in particles) ice(particle, context, insideGlass = true)
    }

    private fun ice(particle: MixingMotion.Particle, context: Gfx, insideGlass: Boolean = false) {
        val clipped = context.copy()
        if (particle.pose.opacity <= 0.001) return
        val event = particle.introducedAt
        if (!particle.landed && event != null &&
            time < storyboard.start(event) + storyboard.beats[event].duration * MixingMotion.scoopClearsBucket
        ) {
            val bounds = Rct(particle.pose.x - particle.size, particle.pose.y - particle.size, particle.size * 2, particle.size * 2)
            if (bounds.intersects(bucketOcclusionBounds)) {
                clipped.clip(bucketOcclusion, inverse = true)
            }
        }
        if (particle.landed && particle.target != "air") {
            clipped.clip(
                if (particle.target == "shaker") shakerBody.applying(transform(pose("shaker")))
                else (if (insideGlass) geometry.bowl else geometry.bowl.applying(glassTransform)))
        }
        if (particle.target == "shaker" && frame.sealed >= 0.999) {
            val tin = pose("lid")
            clipped.clip(MixingToolPainter.tinMask(tin.rotation).applying(transform(tin)), inverse = true)
        }
        var placement = particle.pose
        if (insideGlass) {
            val point = Pt(placement.x, placement.y).applying(glassTransform.inverted())
            val parent = pose("glass")
            placement = Pose(point.x, point.y, placement.rotation - parent.rotation,
                placement.scale / parent.scale, placement.opacity / max(0.001, parent.opacity))
        }
        val cube = layer(clipped, placement)
        val servingCrystal = particle.id >= 100 && particle.id - 100 < servingCrystals.size
        val iceColor = if (servingCrystal) mixed.mix(RGB(storyboard.drink.look.colors.lastOrNull() ?: mixed.hex), blended) else mixed
        val materialColor = if (theme.watercolor) iceColor
            else theme.illustrationPaper.mix(iceColor, 0.42 + 0.58 * storyboard.drink.look.opacity)
        val seed = if (servingCrystal) (storyboard.drink.seed xor (if (theme.watercolor) 0x1CE5L else 0x1CEL)) +
            ((particle.id - 100) * 31).toLong() else null
        val surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) *
            min(max(storyboard.drink.look.fill, 0.2), 1.0) * min(1.0, serving / total)
        val underwater = if (insideGlass && serving > 0)
            rectPath(Rct(0.0, surface, 100.0, 150.0)).applying(transform(placement).inverted()) else null
        MixingIcePainter.draw(
            size = particle.size, id = if (servingCrystal) particle.id - 100 else particle.id,
            sphere = storyboard.drink.ice == Ice.sphere && particle.id >= 100, theme = theme,
            color = if (particle.landed) materialColor else iceWhite,
            crushed = if (servingCrystal) storyboard.drink.ice == Ice.crushed else null,
            seed = seed, submergedClip = underwater,
            variant = if (servingCrystal) servingCrystals[particle.id - 100].variant else null, context = cube,
        )
    }

    private fun solid(particle: MixingMotion.Particle, context: Gfx) {
        val index = particle.ingredient ?: return
        val clipped = context.copy()
        if (particle.landed && particle.target != "air") {
            clipped.clip(
                if (particle.target == "shaker") shakerBody.applying(transform(pose("shaker")))
                else geometry.bowl.applying(glassTransform))
        }
        val local = layer(clipped, particle.pose)
        val ingredient = storyboard.ingredients[index]
        val dissolves = ingredient.identity in dissolving
        val introduced = particle.introducedAt ?: -1
        val destination = if (introduced >= 0) storyboard.target(storyboard.beats[introduced]) else Destination.serving
        val process = storyboard.beats.indices.firstOrNull {
            if (it <= introduced || storyboard.start(it) >= time || storyboard.target(storyboard.beats[it]) != destination) return@firstOrNull false
            val action = storyboard.beats[it].action
            action == Action.Blend || (dissolves && (action == Action.Stir || action == Action.Muddle ||
                action == Action.Shake || action == Action.Heat || action == Action.Whisk))
        }
        if (process != null) {
            local.opacity *= 1 - MixingStoryboard.ease(
                MixingStoryboard.unit(time - storyboard.start(process), 0.0, storyboard.beats[process].duration))
        }
        MixingIngredientPainter(theme).draw(storyboard.ingredients[index], particle.size, local)
    }

    private fun garnishes(resting: Boolean, context: Gfx) {
        val garnishes = storyboard.drink.garnish
        for (i in MixingGarnishGeometry.paintOrder(garnishes)) {
            val garnish = garnishes[i]
            if (garnish == Garnish.saltRim || garnish == Garnish.sugarRim) {
                if (resting || frame.rimmed <= 0) continue
                val local = layer(context, pose("glass"))
                local.translateBy(-50.0, -134.0)
                local.opacity *= frame.rimmed
                val painter = GarnishPainter(local, theme, geometry.rim, geometry.rim.center.y, Affine.identity, 1.0,
                    InkRandom(storyboard.drink.seed))
                painter.draw(garnish, geometry, occludeInVessel = false)
                continue
            }
            val beat = storyboard.beats.indexOfFirst { it.action == Action.Garnish }
            val phase = if (beat >= 0) (time - storyboard.start(beat)) / storyboard.beats[beat].duration else -1.0
            val progress = MixingGarnishGeometry.progress(phase, i, garnishes.size)
            // Each piece stays on the dish until its own pickup, including later pieces in a set.
            if (resting != (progress == 0.0)) continue
            if (progress == 0.0) {
                val home = pose("garnish.$i")
                val destination = MixingGarnishGeometry.placement(garnish, i, garnishes, geometry, geometry.rim.center.y)
                val footprint = MixingGarnishDish.footprint(garnish, geometry, destination.x < geometry.rim.center.x)
                val support = home.point(Pt(footprint.midX, footprint.maxY))
                val width = min(20.0, footprint.width * home.scale * 0.72)
                context.fill(ellipsePath(Rct(support.x - width / 2, support.y - 0.7, width, 1.4)),
                    theme.ink.opacity(0.12 * home.opacity))
            }
            val behindWall = context.copy()
            if (!resting && MixingGarnishGeometry.isInserted(garnish)) {
                MixingGarnishGeometry.frontWall(geometry)?.let { wall -> behindWall.clip(wall.applying(glassTransform), inverse = true) }
            }
            val local = layer(behindWall, pose("garnish.$i"))
            val liquidSurface = if (geometry.opaqueBody != null) geometry.rim.center.y else
                geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) *
                    storyboard.drink.look.fill *
                    min(1.0, serving / total)
            // The plate's stems/fruit must not stretch as the serving glass fills elsewhere.
            val surface = geometry.rim.center.y + (liquidSurface - geometry.rim.center.y) * MixingGarnishDish.lift(progress)
            local.concatenate(MixingGarnishDish.presentation(garnish, progress))
            val contact = MixingGarnishGeometry.contact(garnish, geometry, surface)
            local.translateBy(-contact.x, -contact.y)
            val destination = MixingGarnishGeometry.placement(garnish, i, garnishes, geometry, surface)
            val painter = GarnishPainter(local, theme, geometry.rim, surface, Affine.identity, 1.0,
                InkRandom(storyboard.drink.seed + i))
            // A small prep pick need not span the eventual glass while still on the dish.
            painter.pickHalfWidth = MixingGarnishDish.pickHalfWidth(geometry, progress)
            painter.draw(garnish, geometry, onLeft = destination.x < geometry.rim.center.x, occludeInVessel = false)
        }
        if (resting) return
        val oilColor = theme.illustrationPaper.mix(RGB("#D9AB45"), 0.7).color
        for ((key, position) in motion.poses) {
            if (!key.startsWith("oil.") || position.opacity <= 0.001) continue
            val oil = layer(context, position)
            oil.fill(oilDrop, oilColor)
        }
    }

    private fun pour(stream: MixingMotion.Stream, context: Gfx) {
        val color = if (stream.target == "rinseBowl" && stream.ingredient == null) RGB(MixingMeltwater.color)
            else stream.ingredient?.let { RGB(storyboard.ingredients[it].color) } ?: mixed
        val ingredient = stream.ingredient?.let { storyboard.ingredients[it] }
        val viscosity = ingredient?.let { if (it.vessel == VesselShape.syrupBottle) 1.15 else 1.0 } ?: 1.0
        val (clip, surface) = liquidReceiver(stream.target, stream.to)
        val jet = MixingLiquidJet(stream, surface, viscosity)
        if (clip != null) {
            // One continuous curve through the rim. Two visibility layers avoid the old kink
            // where the outside stream and its underwater extension met at unrelated tangents.
            val outside = context.copy()
            outside.clip(clip, inverse = true)
            jet.draw(theme, color, outside)
            val inside = context.copy()
            inside.clip(clip)
            inside.opacity *= if (stream.target == "jigger") 0.85 else 0.78
            jet.draw(theme, color, inside)
            jet.impact(theme, color, inside)
        } else {
            jet.draw(theme, color, context)
        }
    }

    private fun liquidReceiver(key: String, entry: Pt): Pair<Path?, Pt> {
        val clip: Path?
        val surface: Pt
        if (key == "glass") {
            clip = geometry.bowl.applying(glassTransform)
            surface = Pt(entry.x, max(entry.y, glassSurface.y))
        } else if (key == "shaker") {
            val target = pose("shaker")
            clip = shakerBody.applying(transform(target))
            surface = Pt(entry.x, max(entry.y, target.y + liquidLevel(shakerPolygon, target.rotation, shakerFraction) * target.scale))
        } else if (key == "jigger") {
            val target = pose("jigger")
            clip = MixingToolPainter.jiggerOpening.applying(transform(target))
            surface = target.point(Pt(0.0, -24.0))
        } else if (key == "sidecar") {
            val target = pose("sidecar")
            val g = MixGlass.make(Glassware.shot)
            val t = Affine.translation(-50.0, -134.0).concatenating(transform(target))
            clip = g.bowl.applying(t)
            val amount = frame.liquids.sumOf { it.sidecar }
            val capacity = max(1.0, storyboard.frame(storyboard.duration).liquids.sumOf { it.sidecar })
            surface = Pt(50.0, g.liquidBottom - (g.liquidBottom - g.liquidTop) * 0.76 * amount / capacity).applying(t)
        } else if (key == "receiver" || key == "decant.receiver") {
            val target = pose(key)
            val painter = if (key == "receiver") vesselPainter
                else MixingVesselPainter(transfer?.destination ?: vessel, theme)
            clip = painter.interior.applying(transform(target))
            val portion = if (key == "receiver") rolling else (transfer?.poured ?: 0.0)
            val fraction = min(0.82, mixing * portion / max(210.0, total / 0.64))
            surface = Pt(entry.x, target.y + liquidLevel(painter.polygon, target.rotation, fraction) * target.scale)
        } else {
            clip = null
            surface = entry
        }
        return clip to surface
    }

    private fun settlingRipples(context: Gfx) {
        // A short deterministic ring-down crosses beat boundaries, so stopping a pour does
        // not freeze the receiver's surface. Seeking reconstructs exactly the same ripples.
        for (index in storyboard.beats.indices.reversed()) {
            val beat = storyboard.beats[index]
            val end: Double
            val key: String
            when (val action = beat.action) {
                is Action.Pour -> {
                    end = if (action.measured) MixingStoryboard.measuredEmpty.endInclusive else MixingStoryboard.directPour.endInclusive
                    val target = storyboard.target(beat)
                    key = if (target == Destination.mixing) "shaker" else (if (target == Destination.sidecar) "sidecar" else "glass")
                }
                is Action.Float -> {
                    end = MixingStoryboard.directPour.endInclusive; key = "glass"
                }
                Action.Strain, Action.Dump -> {
                    end = MixingStoryboard.strainPour.endInclusive; key = "glass"
                }
                else -> continue
            }
            val age = time - storyboard.start(index) - beat.duration * end
            if (age <= 0 || age >= 0.65) continue
            if (motion.streams.any { it.target == key }) continue
            val origin = pose(key)
            val entry = Pt(origin.x, origin.y - 180)
            val (clip, surface) = liquidReceiver(key, entry)
            if (clip == null) continue
            val water = context.copy()
            water.clip(clip)
            val fade = exp(-age * 5) * (1 - MixingStoryboard.ease(age / 0.65))
            for (i in 0 until 2) {
                val r = 7 + age * 25 + i * 5.0
                val ripple = ellipsePath(Rct(surface.x - r, surface.y - r * 0.16, r * 2, r * 0.32))
                water.stroke(ripple, theme.shine.opacity(fade * 0.48), 0.75)
                water.stroke(ripple, theme.inkSoft.opacity(fade * 0.14), 0.35)
            }
            return
        }
    }

    private fun shakenLiquid(context: Gfx, polygon: List<Pt>, angle: Double, fraction: Double, color: RGB, shake: MixingShake) {
        val surface = MixingSloshSurface(polygon, angle, fraction, shake.liquidTravel, shake.liquidSpeed, shake.surfaceActivity)
        val liquid = context.copy()
        liquid.clip(shakerBody)
        // Blend only the surface treatment at entry/exit. Both geometries have the same volume.
        if (shake.surfaceActivity < 1) {
            val calm = liquid.copy()
            calm.opacity *= 1 - shake.surfaceActivity
            freeLiquid(calm, shakerBody, polygon, angle, fraction, color)
        }
        liquid.opacity *= shake.surfaceActivity
        val fill = path { lines(surface.fill); close() }
        val crest = path { lines(surface.points) }
        val strength = 0.42 + 0.58 * storyboard.drink.look.opacity
        val pigment = if (theme.isNight) color.mix(RGB(1.0, 1.0, 1.0), 0.1) else color
        val paint = theme.illustrationPaper.mix(pigment, strength)
        liquid.fill(fill, paint.color)
        liquid.grain(fill, shakenGrainBounds, 0.25, theme.isNight)
        liquid.clip(fill)
        liquid.stroke(crest, paint.mix(RGB("#FFFDF8"), 0.3).color, 3.0, StrokeCap.Round, StrokeJoin.Round)
        liquid.stroke(crest, theme.inkSoft.opacity(0.14), 0.4)
    }

    private fun freeLiquid(context: Gfx, clip: Path, polygon: List<Pt>, angle: Double, fraction: Double, color: RGB) {
        val fluid = context.copy()
        fluid.clip(clip)
        val effectiveAngle = angle
        fluid.rotate(-effectiveAngle)
        val surface = MixingLiquidSurface(polygon, effectiveAngle, fraction)
        val ry = max(0.6, min(4.8, (surface.right - surface.left) * 0.075)) *
            (0.3 + 0.7 * abs(cos(angle * PI / 180)))
        val level = surface.level
        val ellipse = Ellipse(Pt((surface.left + surface.right) / 2, level), (surface.right - surface.left) / 2, ry)
        // A half-plane fills every point below the gravity level, even at a steep pour.
        // The ellipse covers its top edge, just as in DrinkRenderer; a trapezoid could leave
        // an unfilled wedge at the far corner of a tilted vessel.
        val fill = rectPath(Rct(-170.0, level, 340.0, 360 - level))
        // Use the catalog opacity and the same paper/colour ratio as the finished drink.
        val strength = 0.42 + 0.58 * storyboard.drink.look.opacity
        val pigment = if (theme.isNight) color.mix(RGB(1.0, 1.0, 1.0), 0.1) else color
        val paint = theme.illustrationPaper.mix(pigment, strength)
        fluid.fill(fill, paint.color)
        fluid.grain(fill, freeGrainBounds, 0.25, theme.isNight)
        val meniscus = Path()
        meniscus.move(Pt(surface.left, level))
        meniscus.quad(Pt(surface.right, level), Pt(ellipse.center.x, level - ry * 2))
        meniscus.quad(Pt(surface.left, level), Pt(ellipse.center.x, level + ry * 2))
        fluid.fill(meniscus, paint.mix(RGB("#FFFDF8"), if (theme.isNight) 0.12 else 0.22).color)
        fluid.ink(meniscus, meniscusPen, theme.inkSoft.opacity(0.32), 810)
        if (motion.stir > 0 && storyboard.target(storyboard.beats[frame.beat]) == Destination.mixing) {
            val circulation = MixingStirring(frame.progress)
            val wake = path {
                arc(Pt.zero, max(1.0, ellipse.rx * 0.76), circulation.angle, circulation.angle + PI * 1.1, clockwise = false)
            }
                .applying(Affine.scale(1.0, max(0.05, ry / max(ellipse.rx, 1.0))))
                .applying(Affine.translation(ellipse.center.x, ellipse.center.y))
            fluid.stroke(wake, theme.shine.opacity(circulation.activity * 0.7), 0.9)
        }
    }

    /** The free surface stays horizontal while the container rotates; retained area follows the volume ledger. */
    private fun liquidLevel(polygon: List<Pt>, angle: Double, fraction: Double): Double =
        MixingLiquidSurface(polygon, angle, fraction).level

    companion object {
        private val iceWhite = RGB("#EEF2EC")
        private val meniscusPen = Pen(width = 0.6f, wobble = 0.15f)
        private val blenderLid = roundedPath(Rct(-39.0, -8.0, 78.0, 9.0), 3.0)
        private val oilDrop = ellipsePath(Rct(-0.7, -1.0, 1.4, 2.0))
        private val rinseBowl = path {
            move(Pt(-28, 0))
            quad(Pt(28, 0), Pt(0, 36))
        }
        private val rinseBowlRim = ellipsePath(Rct(-28.0, -4.0, 56.0, 8.0))
        private val shakenGrainBounds = Rct(-40.0, -160.0, 80.0, 215.0)
        private val freeGrainBounds = Rct(-160.0, -160.0, 320.0, 350.0)
        private val workingToolKeys = listOf<Pair<Action, String>>(Action.Stir to "spoon", Action.Muddle to "muddler")
        private val dissolving = setOf(
            "sugar", "brown_sugar", "vanilla_sugar", "salt", "instant_coffee", "butter", "egg",
            "egg_white",
            "marmalade", "orange_marmalade",
        )

        /** The serving bowl's outline as one polygon, sampled once per glass (iOS samples it every tilted frame). */
        private val bowlPolygons = HashMap<MixGlass, List<Pt>>()
        private fun bowlPolygon(glass: MixGlass): List<Pt> = synchronized(bowlPolygons) {
            bowlPolygons.getOrPut(glass) { glass.bowl.polylines(3.0).firstOrNull()?.first ?: emptyList() }
        }

        /**
         * A stable insertion sort with the Swift `sorted(by:)` predicate. The predicate's epsilon tie-break is not a
         * strict total order, which TimSort may reject; the handful of particles makes the quadratic cost negligible.
         */
        private fun <T> sortedStable(items: List<T>, less: (T, T) -> Boolean): List<T> {
            val result = ArrayList<T>(items.size)
            for (item in items) {
                var index = result.size
                while (index > 0 && less(item, result[index - 1])) index--
                result.add(index, item)
            }
            return result
        }
    }
}
