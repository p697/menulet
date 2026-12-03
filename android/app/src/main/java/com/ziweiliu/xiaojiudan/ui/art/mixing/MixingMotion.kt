package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.core.Glassware
import com.ziweiliu.xiaojiudan.core.VesselShape
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingMotion.Pose
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * The choreography is geometry, independent of the renderer. Every prop keeps its identity throughout the film.
 * Origins are physical contact points: bottle lip, jigger centre, glass foot, spoon bowl and shaker centre.
 */
internal object MixingMotion {
    data class Pose(val x: Double, val y: Double, val rotation: Double = 0.0, val scale: Double = 1.0, val opacity: Double = 1.0) {
        constructor(x: Number, y: Number, rotation: Number = 0.0, scale: Number = 1.0, opacity: Number = 1.0) :
            this(x.toDouble(), y.toDouble(), rotation.toDouble(), scale.toDouble(), opacity.toDouble())

        fun point(local: Pt = Pt.zero): Pt {
            val angle = rotation * PI / 180
            return Pt(x + scale * (local.x * cos(angle) - local.y * sin(angle)), y + scale * (local.x * sin(angle) + local.y * cos(angle)))
        }
    }

    data class Stream(
        val source: String, val target: String, val from: Pt, val to: Pt, val ingredient: Int?, val strength: Double,
        /** Seconds since the valve/lip starts flowing, and its full open interval. */
        val elapsed: Double = 0.5, val duration: Double = 1.0,
        /** Liquid constrained to a spoon shaft rather than a free-falling jet. */
        val guided: Boolean = false,
    )

    data class Particle(
        val id: Int, val pose: Pose, val size: Double, val landed: Boolean,
        val target: String = "glass", val ingredient: Int? = null, val introducedAt: Int? = null,
    )

    data class Snapshot(
        val poses: MutableMap<String, Pose>, val streams: List<Stream>, val ice: List<Particle>,
        val focus: Double, val shake: Double, val stir: Double, val press: Double,
        val solids: List<Particle> = emptyList(), val drops: List<Particle> = emptyList(),
    )

    val jiggerOutlet = Pt(11.2, -24.8)
    /** The middle of the jigger's open top, where a bottle's stream goes in. */
    val jiggerMouth = Pt(0.0, -24.8)
    val scoopMouth = Pt(-38.0, 0.0)
    val scoopHandle = Pt(74.0, 0.0)
    const val scoopClearsBucket = 0.32
    const val scoopReturnsToBucket = 0.88

    fun iceRelease(index: Int, count: Int): Double =
        0.56 + index * (if (count > 5) 0.06 / (count - 1) else 0.035)

    val shakerOutlet = Pt(-35.0, -85.0)
    /** How far a bottle turns from upright to pour; its neck is well below level. */
    const val pourAngle = 116.0

    fun bottleOutlet(vessel: VesselShape): Pt = BottleParts.outlet(vessel)

    /** Lowest visible point of the open ellipse after rotation, not its centre. */
    fun bottlePourOutlet(vessel: VesselShape, pose: Pose): Pt {
        val mouth = BottleParts.openLip(vessel) ?: return pose.point()
        val outlet = BottleParts.outlet(vessel)
        val rx = mouth.width / 2
        val ry = mouth.height / 2
        val angle = pose.rotation * PI / 180
        val a = rx * sin(angle)
        val b = ry * cos(angle)
        val length = max(0.0001, hypot(a, b))
        return pose.point(Pt(mouth.midX - outlet.x + rx * a / length, mouth.midY - outlet.y + ry * b / length))
    }

    /** A cast shadow belongs to the counter, independently of the moving glass. */
    fun groundShadow(glass: Pose): Pose {
        val height = abs(MixingStage.standing - glass.y)
        val fade = 1 - MixingMotionCurve.progress(height, 0.0, 70.0)
        val turn = 1 - MixingMotionCurve.progress(abs(glass.rotation), 0.0, 55.0)
        return Pose(glass.x, MixingStage.standing, scale = glass.scale * (1 + height / 240), opacity = glass.opacity * fade * turn)
    }

    fun sample(storyboard: MixingStoryboard, time: Double): Snapshot =
        Choreography(storyboard, if (time.isFinite()) min(max(time, 0.0), storyboard.duration) else 0.0).sample()
}

internal class Choreography(val storyboard: MixingStoryboard, val time: Double) {
    val state: MixingStoryboard.Frame = storyboard.frame(time)
    val geometry: MixGlass = MixGlass.make(storyboard.drink.glass).preparation
    private val vessel: Vessel get() = storyboard.vessel(time)

    fun ease(value: Double): Double = MixingStoryboard.ease(value)
    fun span(value: Double, from: Double, to: Double): Double = ease(MixingStoryboard.unit(value, from, to))

    fun blend(a: Pose, b: Pose, t: Double, arc: Double = 0.0): Pose = Pose(
        a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t - sin(t * PI) * arc,
        rotation = a.rotation + (b.rotation - a.rotation) * t, scale = a.scale + (b.scale - a.scale) * t,
        opacity = a.opacity + (b.opacity - a.opacity) * t,
    )

    private fun occurrence(action: Action): Int? {
        val matches = storyboard.beats.indices.filter { storyboard.beats[it].action == action }
        return matches.lastOrNull { storyboard.start(it) <= time } ?: matches.firstOrNull()
    }

    fun phase(action: Action): Double {
        val index = occurrence(action) ?: return -1.0
        return (time - storyboard.start(index)) / storyboard.beats[index].duration
    }

    fun target(action: Action): Destination =
        occurrence(action)?.let { storyboard.target(storyboard.beats[it]) } ?: Destination.serving

    private fun rim(target: Destination): Pt = when (target) {
        Destination.mixing -> shakerRest.point(Pt(0.0, mixingMouthY))
        Destination.serving -> restingGlass.point(Pt(geometry.rim.center.x - 50, geometry.rim.center.y - 134))
        Destination.sidecar -> sidecarRest.point(Pt(0.0, MixGlass.make(Glassware.shot).rim.center.y - 134))
    }

    private val mixingMouthY: Double get() = MixingVesselGeometry(vessel).mouthY
    val mixingOutlet: Pt get() = MixingVesselGeometry(vessel).outlet

    fun sealedPhase(action: Action): Double {
        val seal = occurrence(Action.Seal) ?: return -1.0
        val next = storyboard.beats.indices.firstOrNull { it > seal && storyboard.beats[it].action == action } ?: return -1.0
        return (time - storyboard.start(next)) / storyboard.beats[next].duration
    }

    private val glassScale: Double get() =
        if (storyboard.usesMixingVessel) 0.98 else min(1.6, 120 / (134 - geometry.rim.center.y))
    private val restingGlass: Pose get() =
        Pose(MixingStage.servingX(storyboard.usesMixingVessel), MixingStage.standing, scale = glassScale)
    private val workingRim: Pt get() = rim(storyboard.target(storyboard.beats[state.beat]))
    private val sidecarRest: Pose get() = MixingStage.sidecar
    private val jiggerRest: Pose get() =
        MixingStage.jigger(storyboard.usesMixingVessel, storyboard.vessel(0.0), storyboard.hasSidecar)
    private val shakerRest: Pose get() = MixingStage.workingVessel
    private val lidRest: Pose get() = MixingStage.tin
    private val strainerRest: Pose get() = MixingStage.strainer
    /** The spoon and the muddler hang from their hooks by their top ends. */
    private val spoonRest: Pose get() =
        Pose(MixingStage.hooks.spoon, MixingStage.hookY + MixingToolPainter.spoonLength * 0.82, scale = 0.82)
    private val muddlerRest: Pose get() =
        Pose(MixingStage.hooks.muddler, MixingStage.hookY + MixingToolPainter.muddlerLength * 0.72, scale = 0.72)
    private val scoopRest: Pose get() = MixingStage.scoopRest
    /** The jigger is lifted straight up from where it stands and filled there, clear of the shelf and the receiver. */
    private val measuring: Pose get() = Pose(jiggerRest.x, MixingStage.counter - 100, scale = jiggerRest.scale)
    /** Then it is carried over the receiver's mouth, its foot just clear of the rim, and turned about its lip. */
    private fun pouringLip(over: Pt, angle: Double): Pose =
        Pose(over.x - 8, over.y - MixingJigger.lipClearance(angle, jiggerRest.scale))

    // Depends only on `state`; computed once per sample instead of once per `bottleHome` call.
    private val rackOffset: Double by lazy(LazyThreadSafetyMode.NONE) {
        if (storyboard.ingredients.size <= 5) return@lazy 0.0
        val current = state
        val candidates = storyboard.beats.indices.filter {
            it <= current.beat && storyboard.beats[it].action.ingredient != null
        }
        val active = candidates.lastOrNull()?.let { storyboard.beats[it].action.ingredient!! } ?: 0
        val prior = candidates.dropLast(1).lastOrNull()?.let { storyboard.beats[it].action.ingredient!! } ?: 0
        fun offset(index: Int): Double = min(max(0, index - 2), storyboard.ingredients.size - 5).toDouble()
        if (candidates.lastOrNull() == current.beat)
            offset(prior) + (offset(active) - offset(prior)) * span(current.progress, 0.0, 0.20)
        else offset(active)
    }

    fun bottleHome(index: Int): Pose {
        val outlet = MixingMotion.bottleOutlet(storyboard.ingredients[index].vessel)
        val x = if (storyboard.ingredients.size > 5) 60 * (index + 1 - rackOffset)
        else 360.0 * (index + 1) / (storyboard.ingredients.size + 1)
        val alpha = span(x, 0.0, 30.0) * (1 - span(x, 330.0, 360.0))
        return Pose(x, MixingStage.shelf - (98 - outlet.y) * MixingStage.shelfScale, scale = MixingStage.shelfScale, opacity = alpha)
    }

    fun scoop(p: Double, destination: Destination? = null): Pose {
        val workingRim = destination?.let { rim(it) } ?: this.workingRim
        val dipped = MixingStage.scoopDipped
        val cleared = MixingStage.scoopCleared
        val raised = Pose(workingRim.x + 25, workingRim.y - 55, rotation = -8.0, scale = MixingStage.scoopScale)
        val tipped = Pose(raised.x, raised.y, rotation = -38.0, scale = raised.scale)
        if (p < 0.20) {
            return blend(scoopRest, dipped, span(p, 0.0, 0.16), arc = -5.0)
        }
        if (p < 0.74) {
            // One clock for the whole flight: the bucket-clearance point shapes the curve,
            // but is not a destination at which the scoop must brake to a standstill.
            val travel = MixingMotionCurve.progress(p, 0.20, 0.46)
            val point = bezier(dipped.point(), cleared.point(), Pt(raised.x - 55, raised.y + 4), raised.point(), travel)
            val turn = MixingMotionCurve.progress(p, 0.43, 0.54)
            return Pose(
                point.x, point.y,
                rotation = dipped.rotation + (raised.rotation - dipped.rotation) * travel + (tipped.rotation - raised.rotation) * turn,
                scale = raised.scale,
            )
        }
        // Recover the wrist while travelling home, with no upright or clearance waypoint stop.
        val travel = MixingMotionCurve.progress(p, 0.74, 1.0)
        val point = bezier(tipped.point(), Pt(tipped.x - 35, tipped.y - 15), cleared.point(), scoopRest.point(), travel)
        return Pose(point.x, point.y, rotation = tipped.rotation + (scoopRest.rotation - tipped.rotation) * travel, scale = scoopRest.scale)
    }

    fun sample(): MixingMotion.Snapshot {
        val state = state
        val beats = storyboard.beats
        val poses = LinkedHashMap<String, Pose>()
        val streams = mutableListOf<MixingMotion.Stream>()
        val shown = state.presented
        fun pours(action: Action) = action == Action.Strain || action == Action.Dump
        val strainIndex = beats.indices.filter { pours(beats[it].action) }.lastOrNull { storyboard.start(it) <= time }
            ?: beats.indexOfFirst { pours(it.action) }.takeIf { it >= 0 }
        val strain = strainIndex?.let { (time - storyboard.start(it)) / beats[it].duration } ?: -1.0
        // The glass keeps its place and size on the counter until it is presented.
        val positionedGlass = restingGlass
        val size = restingGlass.scale
        var glass = blend(positionedGlass, Pose(if (storyboard.hasSidecar) 137.0 else 180.0, 379.0, scale = 1.50), shown)
        val rimPhase = phase(Action.Rim)
        val rimLift = span(rimPhase, 0.0, 0.25) * (1 - span(rimPhase, 0.76, 1.0))
        val rimOffset = Pose(0.0, 0.0, rotation = 180.0, scale = size).point(
            Pt(geometry.rim.center.x - 50, geometry.rim.center.y - 134))
        // Turned over, the rim goes down into the dish set where the glass stood.
        val rimDish = MixingStage.rimDish(restingGlass)
        val rimmedGlass = Pose(rimDish.x - rimOffset.x, rimDish.y - 4 - rimOffset.y, rotation = 180.0, scale = size)
        glass = blend(glass, rimmedGlass, rimLift, arc = 28.0)
        val meltwater = Action.Prep(Technique.discardMeltwater)
        val rinseIndex = beats.indexOfFirst { it.action is Action.Rinse || it.action == meltwater }.takeIf { it >= 0 }
        val rinsePhase = rinseIndex?.let { (time - storyboard.start(it)) / beats[it].duration } ?: -1.0
        val discardingWater = rinseIndex?.let { beats[it].action == meltwater } ?: false
        val rinseLift = span(rinsePhase, 0.0, 0.17) * (1 - span(rinsePhase, 0.88, 1.0))
        glass = glass.copy(y = glass.y - rinseLift * 38)
        glass = glass.copy(rotation = glass.rotation +
            sin(span(rinsePhase, 0.35, 0.63) * PI * 4) * 10 * span(rinsePhase, 0.33, 0.4) *
            (1 - span(rinsePhase, 0.60, 0.65)))
        val rinsingLip = Pt(geometry.rim.center.x - 50 - geometry.rim.rx, geometry.rim.center.y - 134)
        val rinseOffset = Pose(0.0, 0.0, rotation = -100.0, scale = size).point(rinsingLip)
        val rinseBowl = MixingStage.rinseBowl(restingGlass)
        glass = blend(
            glass, Pose(rinseBowl.x - rinseOffset.x, rinseBowl.y - 28 - rinseOffset.y, rotation = -100.0, scale = size),
            span(rinsePhase, 0.64, 0.74) * (1 - span(rinsePhase, 0.85, 0.96)), arc = 16.0,
        )
        if (discardingWater && rinsePhase > 0 && rinsePhase < 1) {
            val lift = MixingMotionCurve.progress(rinsePhase, 0.0, 0.20) *
                (1 - MixingMotionCurve.progress(rinsePhase, 0.88, 1.0))
            val turn = MixingMotionCurve.progress(rinsePhase, 0.16, 0.49) *
                (1 - MixingMotionCurve.progress(rinsePhase, 0.73, 0.95))
            val upright = Pose(restingGlass.x, restingGlass.y - 40 * lift, scale = size)
            val angle = -110 * turn
            val initialLip = upright.point(rinsingLip)
            val lip = Pt(initialLip.x + (rinseBowl.x - initialLip.x) * turn, initialLip.y + (rinseBowl.y - 28 - initialLip.y) * turn)
            val offset = Pose(0.0, 0.0, rotation = angle, scale = size).point(rinsingLip)
            glass = Pose(lip.x - offset.x, lip.y - offset.y, rotation = angle, scale = size)
        }
        val swirlPhase = phase(Action.Prep(Technique.swirlGlass))
        val swirled = sin(span(swirlPhase, 0.12, 0.84) * PI * 4) * span(swirlPhase, 0.0, 0.12) * (1 - span(swirlPhase, 0.84, 1.0))
        glass = glass.copy(rotation = glass.rotation + swirled * 9, x = glass.x + swirled * 5)
        val returning = phase(Action.ReturnToMixing)
        val returnLift = span(returning, 0.12, 0.35) * (1 - span(returning, 0.84, 1.0))
        val cupLip = Pt(geometry.rim.center.x - 50 + geometry.rim.rx, geometry.rim.center.y - 134)
        val cupOffset = Pose(0.0, 0.0, rotation = 104.0, scale = size).point(cupLip)
        val mixRim = rim(Destination.mixing)
        glass = blend(
            glass, Pose(mixRim.x - cupOffset.x, mixRim.y - 20 - cupOffset.y, rotation = 104.0, scale = size), returnLift,
            arc = 22.0,
        )
        poses["glass"] = glass
        poses["glass.shadow"] = MixingMotion.groundShadow(glass)
        poses["sidecar"] = blend(sidecarRest, Pose(244.0, 379.0, scale = if (storyboard.drink.glass == Glassware.shot) 1.50 else 1.15), shown)
        poses["rinseBowl"] = Pose(
            rinseBowl.x, rinseBowl.y,
            opacity = span(rinsePhase, if (discardingWater) 0.04 else 0.55, if (discardingWater) 0.16 else 0.65) *
                (1 - span(rinsePhase, 0.9, 1.0)),
        )
        addStream(
            streams, "glass", "rinseBowl", glass.point(rinsingLip), Pt(rinseBowl.x, rinseBowl.y - 5),
            rinseIndex?.let { beats[it].action.ingredient }, rinsePhase,
            if (discardingWater) MixingMeltwater.drain else MixingStoryboard.rinseDrain,
        )
        val glassRim = glass.point(Pt(geometry.rim.center.x - 50, geometry.rim.center.y - 134))

        val pourTarget = positionedGlass.point(Pt(geometry.rim.center.x - 50, geometry.rim.center.y - 134))
        var shaker = shakerRest
        var tilt = 0.0
        if (strainIndex != null && strain >= 0 && strain <= 1) {
            val beginning = Choreography(storyboard, storyboard.start(strainIndex))
            val initial = beginning.state
            val millilitres = initial.liquids.sumOf { it.mixing }
            val total = max(1.0, storyboard.frame(storyboard.duration).liquids.sumOf { it.serving })
            val shape = MixingVesselGeometry(vessel)
            val initialIce = beginning.iceParticles(shakerRest, restingGlass, 0.0, 0.0, 0.0).particles
            var base = millilitres / max(210.0, total / 0.64)
            if (vessel == Vessel.shaker && storyboard.ingredients.any { it.vessel == VesselShape.egg && it.isSolid } &&
                beats.take(strainIndex).any { it.action == Action.Shake }) base += 0.10
            if (vessel == Vessel.bowl && beats.take(strainIndex).any { it.action == Action.Whisk }) base += 0.28
            val fill = MixingIceDisplacement.fraction(base, initial.mixingIce * 0.11 * min(millilitres / 12, 1.0),
                shape.polygon, shakerRest, initialIce)
            val spill = MixingLiquidSurface.spillAngle(shape.polygon, shape.outlet, fill)
            shaker = MixingVesselPour.pose(strain, spill, shakerRest, mixingOutlet, pourTarget)
            tilt = min(1.0, abs(shaker.rotation) / MixingVesselPour.drainAngle)
        }
        val shakePhase = sealedPhase(Action.Shake)
        val shake = MixingShake(shakePhase)
        val shaking = shake.stroke
        // A deliberate lift, six axial strokes, a settling beat, then a controlled return.
        val hero = Pose(165 + 31 * shaking + 2 * shake.wristArc, 250 - 14 * shaking + 4.5 * shake.wristArc, rotation = 66 + 3 * shaking)
        shaker = blend(shaker, hero, shake.lift)
        val rollPhase = phase(Action.Roll)
        val rollFocus = span(rollPhase, 0.0, 0.1) * (1 - span(rollPhase, 0.91, 1.0))
        val focus = max(span(phase(Action.Seal), 0.20, 0.85) * (1 - span(shakePhase, 0.86, 1.0)), rollFocus)
        // Rolled between two vessels of the same size, the second set down where the glass waits.
        val receiverRest = Pose(restingGlass.x, shakerRest.y)
        val firstOffset = Pose(0.0, 0.0, rotation = -104.0).point(mixingOutlet)
        val firstPour = Pose(receiverRest.x - firstOffset.x, 199 - firstOffset.y, rotation = -104.0)
        shaker = blend(shaker, firstPour, span(rollPhase, 0.03, 0.14) * (1 - span(rollPhase, 0.41, 0.50)), arc = 24.0)
        val receiverLip = Pt(-mixingOutlet.x, mixingMouthY)
        val secondOffset = Pose(0.0, 0.0, rotation = 104.0).point(receiverLip)
        val secondPour = Pose(shakerRest.x - secondOffset.x, 199 - secondOffset.y, rotation = 104.0)
        var receiver = blend(receiverRest, secondPour, span(rollPhase, 0.52, 0.64) * (1 - span(rollPhase, 0.91, 1.0)), arc = 24.0)
        receiver = receiver.copy(opacity = rollFocus)
        poses["receiver"] = receiver
        addStream(
            streams, "shaker", "receiver", shaker.point(mixingOutlet),
            receiverRest.point(Pt(0.0, mixingMouthY + 5)), null, rollPhase, 0.16..0.39,
        )
        addStream(
            streams, "receiver", "shaker", receiver.point(receiverLip),
            shakerRest.point(Pt(0.0, mixingMouthY + 5)), null, rollPhase, 0.66..0.89,
        )
        MixingVesselTransfer(storyboard, time)?.let { transfer ->
            shaker = transfer.source
            poses["decant.receiver"] = transfer.receiver
            poses["fineStrainer"] = transfer.filter
            streams += transfer.streams
        }
        poses["shaker"] = shaker
        poses["appliance"] = shakerRest
        val blenderPhase = phase(Action.Blend)
        val blenderMouth = shaker.point(Pt(0.0, mixingMouthY))
        poses["blender.lid"] = blend(
            Pose(326.0, MixingStage.counter - 1),
            Pose(blenderMouth.x, blenderMouth.y, rotation = shaker.rotation, scale = shaker.scale),
            span(blenderPhase, 0.0, 0.19) * (1 - span(blenderPhase, 0.82, 1.0)), arc = 44.0,
        )

        // The same lid travels to the neck, follows the shaker rigidly, then lands on its original spot.
        val closedLid = Pose(
            shaker.point(Pt(0.0, -85.0)).x, shaker.point(Pt(0.0, -85.0)).y,
            rotation = shaker.rotation, scale = shaker.scale,
        )
        val sealed = span(phase(Action.Seal), 0.08, 0.86)
        val opened = span(sealedPhase(Action.Unseal), MixingStoryboard.unsealLift.start, MixingStoryboard.unsealLift.endInclusive)
        val closing = blend(lidRest, closedLid, sealed, arc = 58.0)
        poses["lid"] = blend(closing, lidRest, opened, arc = 53.0)
        val strainerPoint = shaker.point(Pt(0.0, mixingMouthY - 1))
        val strainerAtMouth = Pose(strainerPoint.x, strainerPoint.y, rotation = shaker.rotation, scale = shaker.scale)
        val currentSeal = occurrence(Action.Seal)
        val groupEnd = currentSeal?.let { seal ->
            beats.indices.firstOrNull { it > seal && beats[it].action == Action.Seal }
        } ?: beats.size
        val groupTransfer = currentSeal?.let { seal ->
            beats.indices.firstOrNull { it > seal && it < groupEnd && beats[it].action == Action.Strain }
        }
        val filterPhase = groupTransfer?.let { (time - storyboard.start(it)) / beats[it].duration } ?: -1.0
        val filterReturn = MixingMotionCurve.progress(if (storyboard.shaken) filterPhase else strain,
            MixingVesselPour.strainerReturnStart, 1.0)
        val filterTravel = (if (storyboard.shaken)
            (if (groupTransfer == null) 0.0 else span(sealedPhase(Action.Unseal), 0.57, 0.91))
        else span(phase(Action.FitStrainer), 0.45, 0.90)) * (1 - filterReturn)
        poses["strainer"] = blend(strainerRest, strainerAtMouth, filterTravel, arc = 36.0)
        poses["jigger"] = jiggerRest

        for (index in storyboard.ingredients.indices) {
            poses["bottle.$index"] = bottleHome(index)
            poses["rack.$index"] = bottleHome(index)
        }
        for ((beatIndex, beat) in beats.withIndex()) {
            val ingredient: Int
            val measured: Boolean
            when (val action = beat.action) {
                is Action.Pour -> { ingredient = action.index; measured = action.measured }
                is Action.Float -> { ingredient = action.index; measured = false }
                is Action.Rinse -> { ingredient = action.index; measured = false }
                is Action.Dose -> { ingredient = action.index; measured = false }
                else -> continue
            }
            val p = (time - storyboard.start(beatIndex)) / beat.duration
            if (!(p >= 0 && p <= 1)) continue
            val destination = storyboard.target(beat)
            val workingRim = if (destination == Destination.serving) glassRim else rim(destination)
            val targetKey = if (destination == Destination.mixing) "shaker" else (if (destination == Destination.sidecar) "sidecar" else "glass")
            val jiggerMeasure = measuring
            val home = bottleHome(ingredient)
            val doseCount: Int? = (beat.action as? Action.Dose)?.count
            val isRinse = beat.action is Action.Rinse
            // The bottle comes down on its own side of what it pours into and turns about its spout so that it is
            // pouring as the flow window opens. It is cut with a quick turn of the wrist as the window closes, and goes
            // back up while it is still righting itself.
            val receiverPoint = if (measured) jiggerMeasure.point(MixingMotion.jiggerMouth) else workingRim
            val side = if (home.x >= receiverPoint.x) 1.0 else -1.0
            val flow: ClosedFloatingPointRange<Double> =
                if (measured) MixingStoryboard.measuredFill
                else (if (isRinse) MixingStoryboard.rinseFill else (if (doseCount != null) 0.22..0.76 else MixingStoryboard.directPour))
            val spout = if (doseCount != null) Pt(workingRim.x, workingRim.y - 46)
            else Pt(receiverPoint.x + side * (if (measured) 13 else 9), receiverPoint.y - (if (measured) 27 else 30))
            val turn = if (doseCount != null) 174.0 else MixingMotion.pourAngle
            val carry = span(p, 0.0, flow.start * 0.8)
            val tilted = timing(MixingStoryboard.unit(p, flow.start * 0.35, flow.start), 0.42, 0.0, 0.3, 1.0)
            val cut = timing(MixingStoryboard.unit(p, flow.endInclusive, min(1.0, flow.endInclusive + 0.14)), 0.12, 0.5, 0.2, 1.0)
            // Retraction and perspective settle together, with a shorter, smooth return.
            val back = MixingMotionCurve.progress(p, flow.endInclusive, min(1.0, flow.endInclusive + 0.20))
            val above = Pt(home.x, home.y - 24)
            val approach = Pt(spout.x + side * 40, spout.y - 34)
            var at = if (p < flow.endInclusive) bezier(home.point(), above, approach, spout, carry)
            else bezier(spout, approach, above, home.point(), back)
            val pouring = if (doseCount == null) 4 * span(p, flow.start, flow.endInclusive) else 0.0
            val angle = (turn * tilted + pouring) * (1 - cut)
            if (doseCount != null) {
                val pulse = (p - 0.24) * doseCount / 0.48
                at = Pt(at.x, at.y + sin(pulse * PI * 2) * 2.5 * span(p, 0.2, 0.26) * (1 - span(p, 0.72, 0.78)))
            }
            val near = if (p < flow.endInclusive) carry else 1 - back
            val bottle = Pose(
                at.x, at.y, rotation = -side * angle,
                scale = home.scale + (MixingStage.heldScale - home.scale) * (if (p < flow.endInclusive)
                    MixingMotionCurve.progress(p, 0.0, flow.start * 0.8)
                else 1 - back),
                opacity = home.opacity + (1 - home.opacity) * near,
            )
            poses["bottle.$ingredient"] = bottle
            if (measured) {
                val before = if (MixingToolContinuity.connects(MixingToolContinuity.Tool.jigger, storyboard, beatIndex - 1, beatIndex))
                    jiggerMeasure else jiggerRest
                val after = if (MixingToolContinuity.connects(MixingToolContinuity.Tool.jigger, storyboard, beatIndex, beatIndex + 1))
                    jiggerMeasure else jiggerRest
                val waiting = blend(before, jiggerMeasure, MixingMotionCurve.progress(p, 0.0, 0.18))
                // Travel upright, start spilling, then roll the wrist fully over to drain.
                val shot = (beat.action as? Action.Pour)?.let { storyboard.ingredients[ingredient].millilitres * it.portion } ?: 0.0
                val amount = min(0.94, shot / MixingJigger.capacity(storyboard) * 0.94)
                val jiggerAngle = MixingJigger.pourAngle(amount, p)
                val workingLip = pouringLip(workingRim, jiggerAngle)
                val waitingLip = waiting.point(MixingMotion.jiggerOutlet)
                // Translation and the wrist overlap instead of pausing at their shared waypoint.
                val travel = MixingMotionCurve.progress(p, MixingJigger.approach.start, MixingJigger.approach.endInclusive)
                val lip = blend(Pose(waitingLip.x, waitingLip.y), workingLip, travel)
                val offset = Pose(0.0, 0.0, rotation = jiggerAngle, scale = waiting.scale).point(MixingMotion.jiggerOutlet)
                var jigger = Pose(lip.x - offset.x, lip.y - offset.y, rotation = jiggerAngle, scale = waiting.scale)
                if (p >= MixingJigger.recoveryStart) {
                    val u = MixingMotionCurve.progress(p, MixingJigger.recoveryStart, MixingJigger.recoveryEnd)
                    val drainLip = pouringLip(workingRim, MixingJigger.drainAngle)
                    val drainOffset = Pose(0.0, 0.0, rotation = MixingJigger.drainAngle, scale = waiting.scale).point(MixingMotion.jiggerOutlet)
                    val start = Pt(drainLip.x - drainOffset.x, drainLip.y - drainOffset.y)
                    // One rounded wrist-centre path clears the receiving wall before descending.
                    // Position and orientation share one clock, with no independently gated axes.
                    val corner = Pt(after.x - 12, start.y - 8)
                    val centre = bezier(start, corner, corner, after.point(), u)
                    jigger = Pose(centre.x, centre.y, rotation = jiggerAngle, scale = waiting.scale + (after.scale - waiting.scale) * u)
                }
                poses["jigger"] = jigger
                addStream(
                    streams, "bottle.$ingredient", "jigger",
                    MixingMotion.bottlePourOutlet(storyboard.ingredients[ingredient].vessel, bottle),
                    jigger.point(MixingMotion.jiggerMouth), ingredient, p, MixingStoryboard.measuredFill,
                )
                addStream(
                    streams, "jigger", targetKey, jigger.point(MixingMotion.jiggerOutlet),
                    Pt(workingRim.x, workingRim.y + 6), ingredient, p, MixingStoryboard.measuredEmpty,
                )
            } else if (doseCount == null) {
                addStream(
                    streams, "bottle.$ingredient", targetKey,
                    MixingMotion.bottlePourOutlet(storyboard.ingredients[ingredient].vessel, bottle),
                    Pt(workingRim.x, workingRim.y + 5), ingredient, p,
                    if (isRinse) MixingStoryboard.rinseFill else MixingStoryboard.directPour,
                )
            }
        }
        if (storyboard.usesMixingVessel) {
            addStream(
                streams, "shaker", "glass", shaker.point(mixingOutlet), Pt(glassRim.x, glassRim.y + 5), null, strain,
                MixingStoryboard.strainPour,
            )
        }

        addStream(
            streams, "glass", "shaker", glass.point(cupLip), Pt(mixRim.x, mixRim.y + 5), null, returning,
            MixingStoryboard.strainPour,
        )

        val stirPhase = phase(Action.Stir)
        val muddlePhase = phase(Action.Muddle)
        val turning = MixingStirring(stirPhase).activity
        poses["spoon"] = workingTool(MixingToolContinuity.Tool.spoon, spoonRest, glass, shaker)
        val pressing = span(muddlePhase, 0.18, 0.27) * (1 - span(muddlePhase, 0.74, 0.84))
        val press = (1 - cos(span(muddlePhase, 0.22, 0.79) * PI * 6)) * 0.5 * pressing
        poses["muddler"] = workingTool(MixingToolContinuity.Tool.muddler, muddlerRest, glass, shaker)

        val drops = mutableListOf<MixingMotion.Particle>()
        for ((index, beat) in beats.withIndex()) {
            val dose = beat.action as? Action.Dose ?: continue
            val ingredient = dose.index
            val count = dose.count
            val p = (time - storyboard.start(index)) / beat.duration
            val destination = storyboard.target(beat)
            val lip = if (destination == Destination.serving) glassRim else rim(destination)
            val source = Pt(lip.x, lip.y - 46)
            val servingTotal = max(1.0, storyboard.frame(storyboard.duration).liquids.sumOf { it.serving })
            val surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * storyboard.drink.look.fill *
                min(1.0, state.liquids.sumOf { it.serving } / servingTotal)
            val stirred = beats.indices.any {
                it > index && storyboard.start(it) <= time &&
                    beats[it].action.let { a -> a == Action.Stir || a == Action.Shake || a == Action.Blend || a == Action.Whisk }
            }
            for (drop in 0 until count) {
                val release = 0.24 + drop * 0.48 / count
                val fall = MixingStoryboard.unit(p, release, release + 0.13)
                val end = if (destination == Destination.mixing) shaker.point(Pt((drop % 3 - 1) * 3.0, 15.0))
                else glass.point(Pt((drop % 3 - 1) * 4.0, surface - 134))
                val onFoam = destination == Destination.serving && storyboard.drink.look.foam && !stirred
                val visible = if (p < release) 0.0 else (if (onFoam) 1.0 else 1 - span(p, release + 0.13, release + 0.20))
                val location = Pose(
                    source.x + (end.x - source.x) * fall * fall, source.y + (end.y - source.y) * fall * fall,
                    scale = if (fall >= 1) glass.scale else 1.0, opacity = visible * (1 - focus),
                )
                drops += MixingMotion.Particle(
                    index * 20 + drop, location, if (fall >= 1) 1.6 else 1.2, fall >= 1,
                    target = if (destination == Destination.mixing) "shaker" else "glass", ingredient = ingredient,
                )
            }
        }

        val alongSpoon = beats[state.beat].technique == Technique.alongSpoon
        val floating = beats[state.beat].action is Action.Float
        if (floating || alongSpoon) {
            val stream = streams.lastOrNull()
            if (stream != null && stream.target == "glass") {
                streams.removeAt(streams.lastIndex)
                val spoon = poses["spoon"]!!
                val bowl = spoon.point()
                val shaftY = (glassRim.y - 9 - spoon.y) / (cos(spoon.rotation * PI / 180) * spoon.scale)
                val tip = if (alongSpoon) spoon.point(Pt(0.0, shaftY)) else bowl
                val contactDelay = if (alongSpoon) 0.06 else 0.0
                streams += MixingMotion.Stream(
                    stream.source, "spoon", stream.from, tip, stream.ingredient, stream.strength,
                    elapsed = stream.elapsed, duration = stream.duration,
                )
                streams += MixingMotion.Stream(
                    "spoon", "glass", tip, if (alongSpoon) bowl else Pt(tip.x - 3, tip.y + 5),
                    stream.ingredient, stream.strength * 0.7,
                    elapsed = max(0.0, stream.elapsed - contactDelay),
                    duration = max(0.01, stream.duration - contactDelay), guided = alongSpoon,
                )
            }
        }
        if (beats[state.beat].technique == Technique.doubleStrain) {
            val filter = Pose(
                glassRim.x, glassRim.y - 18, scale = 0.82,
                opacity = span(state.progress, 0.0, 0.22) * (1 - span(state.progress, 0.85, 1.0)),
            )
            poses["fineStrainer"] = filter
            val index = streams.indexOfFirst { it.source == "shaker" && it.target == "glass" }
            if (index >= 0) {
                val stream = streams.removeAt(index)
                streams += MixingMotion.Stream(
                    stream.source, "fineStrainer", stream.from, filter.point(),
                    null, stream.strength, elapsed = stream.elapsed, duration = stream.duration,
                )
                streams += MixingMotion.Stream(
                    "fineStrainer", "glass", filter.point(Pt(0.0, 15.0)), Pt(glassRim.x, glassRim.y + 5),
                    null, stream.strength * 0.75, elapsed = stream.elapsed, duration = stream.duration,
                )
            }
        }
        poses["whisk"] = workingTool(MixingToolContinuity.Tool.whisk, Pose(310.0, 354.0, rotation = 6.0, scale = 0.75), glass, shaker)

        val iceFrame = iceParticles(shaker, glass, tilt, focus, shown)
        val ice = iceFrame.particles
        poses["scoop"] = iceFrame.scoop
        poses["ice.bucket"] = MixingStage.bucket

        val solids = solidParticles(shaker, glass, focus)

        val servingVolume = max(1.0, storyboard.frame(storyboard.duration).liquids.sumOf { it.serving })
        val surface = geometry.liquidBottom - (geometry.liquidBottom - geometry.liquidTop) * storyboard.drink.look.fill *
            min(1.0, state.liquids.sumOf { it.serving } / servingVolume)
        val garnishes = storyboard.drink.garnish
        for ((i, garnish) in garnishes.withIndex()) {
            val home = MixingGarnishDish.home(garnish, i, garnishes, geometry)
            val contact = MixingGarnishGeometry.placement(garnish, i, garnishes, geometry, surface)
            val perch = glass.point(Pt(contact.x - 50, contact.y - 134))
            val p = MixingGarnishGeometry.progress(phase(Action.Garnish), i, garnishes.size)
            val final = Pose(perch.x, perch.y, scale = glass.scale)
            if (MixingGarnishGeometry.isTwist(garnish)) {
                val expressed = glass.point(Pt(0.0, geometry.rim.center.y - 159))
                val compression = sin(span(p, 0.4, 0.66) * PI) * 12
                val held = Pose(expressed.x, expressed.y, rotation = compression, scale = glass.scale)
                val moved = blend(home, held, span(p, 0.0, 0.4), arc = 42.0)
                poses["garnish.$i"] = blend(moved, final, span(p, 0.68, 0.98), arc = 8.0)
                for (drop in 0 until 6) {
                    val q = MixingStoryboard.unit(p, 0.45 + drop * 0.012, 0.73 + drop * 0.012)
                    poses["oil.$i.$drop"] = Pose(
                        expressed.x + (drop - 3) * 3 * q, expressed.y + 3 + 26 * q * q, scale = glass.scale,
                        opacity = sin(q * PI) * (1 - focus),
                    )
                }
            } else {
                poses["garnish.$i"] = blend(home, final, ease(p), arc = 65.0)
            }
        }

        val strawPhase = phase(Action.Prep(Technique.straw))
        if (strawPhase >= 0) {
            val base = glass.point(Pt(geometry.rim.rx * 0.4, geometry.liquidBottom - 143))
            poses["straw"] = blend(
                Pose(330.0, 160.0, rotation = 25.0, opacity = 0.0), Pose(base.x, base.y, rotation = 9.0, scale = glass.scale),
                span(strawPhase, 0.0, 0.7), arc = 22.0,
            )
        }

        // While the shaker is worked the rest of the bar stays in place, quieter; nothing leaves the counter.
        for (key in poses.keys.toList()) {
            val heroProp = key == "shaker" || key == "lid" || key == "receiver"
            val fade = if (heroProp) 1.0 else 1 - focus * MixingStage.backgroundFade
            val pose = poses.getValue(key)
            poses[key] = pose.copy(opacity = pose.opacity * fade *
                (if (key in listOf("glass", "sidecar", "straw") || key.startsWith("garnish.")) 1.0 else 1 - shown * 0.8))
        }
        if (vessel !in listOf(Vessel.shaker, Vessel.mixingGlass, Vessel.pitcher)) {
            poses["strainer"]?.let { poses["strainer"] = it.copy(opacity = 0.0) }
        }
        return MixingMotion.Snapshot(poses, streams, ice, focus, shaking, turning, press, solids, drops)
    }

    private fun addStream(
        streams: MutableList<MixingMotion.Stream>, source: String, target: String, from: Pt, to: Pt,
        ingredient: Int?, p: Double, range: ClosedFloatingPointRange<Double>,
    ) {
        if (!(p > range.start && p < range.endInclusive)) return
        val u = (p - range.start) / (range.endInclusive - range.start)
        val strength = 4 * u * (1 - u)
        val duration = storyboard.beats[state.beat].duration
        streams += MixingMotion.Stream(
            source, target, from, to, ingredient, strength,
            elapsed = (p - range.start) * duration, duration = (range.endInclusive - range.start) * duration,
        )
    }

    companion object {
        /** A CSS-style timing curve: a cubic Bézier from (0, 0) to (1, 1) pulled towards (x1, y1) and (x2, y2). */
        fun timing(t: Double, x1: Double, y1: Double, x2: Double, y2: Double): Double {
            fun bezier(s: Double, a: Double, b: Double): Double =
                3 * (1 - s) * (1 - s) * s * a + 3 * (1 - s) * s * s * b + s * s * s
            if (!(t > 0)) return 0.0
            if (!(t < 1)) return 1.0
            var low = 0.0
            var high = 1.0
            repeat(24) {
                val mid = (low + high) / 2
                if (bezier(mid, x1, x2) < t) low = mid else high = mid
            }
            return bezier((low + high) / 2, y1, y2)
        }

        fun bezier(a: Pt, b: Pt, c: Pt, d: Pt, t: Double): Pt {
            val s = 1 - t
            val w0 = s * s * s
            val w1 = 3 * s * s * t
            val w2 = 3 * s * t * t
            val w3 = t * t * t
            return Pt(w0 * a.x + w1 * b.x + w2 * c.x + w3 * d.x, w0 * a.y + w1 * b.y + w2 * c.y + w3 * d.y)
        }
    }
}
