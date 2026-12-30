package com.ziweiliu.xiaojiudan.ui.paint

import android.content.Context
import android.graphics.Bitmap
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.display.DisplayManager
import android.os.Build
import android.view.Display
import android.view.HapticFeedbackConstants
import android.view.Surface
import android.view.View
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.ImageBitmap
import com.ziweiliu.xiaojiudan.core.PaintDrink
import com.ziweiliu.xiaojiudan.core.PaintLight
import com.ziweiliu.xiaojiudan.core.PaintMotion
import com.ziweiliu.xiaojiudan.core.PaintMotion.Entrance
import com.ziweiliu.xiaojiudan.core.PaintSenses
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import java.time.LocalTime

/**
 * The glass on the page (iOS `PaintStage`): [PaintMotion] moves it, this keeps its pictures, its clock and what a hand hears
 * and feels. One stage outlives the pages that show it, so a half-poured drink is still half poured on its recipe page and
 * after the phone turns. Main thread only.
 */
internal class PaintStage(private val context: Context) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val sheets = LinkedHashMap<String, PaintSheet.Picture>()
    private val loading = HashMap<String, Job>()
    private var view: View? = null
    private val sound = PourSound(context, scope)
    private val motion = PaintMotion(object : PaintSenses {
        override fun start(height: Double) = sound.start(height)
        override fun fill(height: Double) = sound.fill(height)
        override fun stop() = sound.stop()
        override fun change() = feel(HapticFeedbackConstants.CLOCK_TICK)
        override fun ice(strength: Double, size: Double) = sound.ice(strength, size)
        override fun drop() = sound.drop()
        override fun finish() { sound.chime(); feel(HapticFeedbackConstants.LONG_PRESS) }
        override fun arrive() = feel(HapticFeedbackConstants.KEYBOARD_TAP)
    }) { sheets.containsKey(it) }

    /** Changes with every frame drawn; read it where the drawing is. */
    var frame by mutableIntStateOf(0); private set
    var drink by mutableStateOf<PaintDrink?>(null); private set
    var poured by mutableStateOf(0.0); private set
    var pouring by mutableStateOf<Int?>(null); private set
    /** The ice is going in, or the last of the fruit. */
    var isIcing by mutableStateOf(false); private set
    var isGarnishing by mutableStateOf(false); private set
    /** The last glass is being drunk to make room. */
    var isEmptying by mutableStateOf(false); private set
    /** None of the ice is in the glass yet. */
    var hasIceWaiting by mutableStateOf(false); private set
    /** Something is on its way into the glass, and the page says what. */
    val isBusy get() = pouring != null || isIcing || isGarnishing || isEmptying
    var isTurning by mutableStateOf(false); private set
    var isPractised by mutableStateOf(false); private set
    var sheet by mutableStateOf<Bitmap?>(null); private set
    /** What the glass is finished with, cut out of its print. */
    var fruit by mutableStateOf<List<ImageBitmap>>(emptyList()); private set
    val pose get() = motion.pose
    val glass get() = motion.glass
    val heading get() = motion.heading

    /** The clock runs only while something moves; a canvas waits here until it does. */
    val wake = Channel<Unit>(Channel.CONFLATED)
    private var last = 0L
    private var viewers = 0

    fun show(next: PaintDrink, entrance: Entrance) { motion.show(next, entrance); want(next.id); awake() }

    /** Loads the drinks a swipe away. */
    fun warm(ids: List<String>) = ids.forEach(::want)
    fun pourItself() { motion.pourItself(); awake() }

    fun turn(next: PaintDrink, direction: Double, speed: Double = 0.0) { want(next.id); motion.turn(next, direction, speed); awake() }
    /** A finger down, at `x` of the window where that is known. */
    fun hold(x: Float? = null) { motion.hold(x?.toDouble()); awake() }
    /** The bottle goes along with the finger. */
    fun aim(x: Float) = motion.aim(x.toDouble())
    /** Where the print stands in the window, for a finger. */
    fun stands(x: Float, y: Float, side: Float) = motion.stands(x.toDouble(), y.toDouble(), side.toDouble())
    /** A finger that starts slowly in the drink stirs it. False where it is a swipe. */
    fun beginStir(at: Offset, speed: Float) = motion.beginStir(at.x.toDouble(), at.y.toDouble(), speed.toDouble())
    fun stir(at: Offset, speed: Offset) { motion.stir(at.x.toDouble(), at.y.toDouble(), speed.x.toDouble(), speed.y.toDouble()); awake() }
    fun endStir() = motion.endStir()
    fun release() { motion.release(); awake() }
    fun finish() { motion.finish(); awake() }
    fun drag(offset: Double) { motion.drag(offset); awake() }
    fun endDrag() { motion.endDrag(); awake() }
    fun nudge() { motion.nudge(); awake() }

    fun light(night: Boolean) {
        val next = if (night) PaintLight.lamp else PaintLight.daylight(LocalTime.now().hour)
        if (motion.light(next, atOnce = frame == 0 || viewers == 0)) awake()
    }

    fun appear(view: View, still: Boolean) {
        this.view = view
        motion.still = still || !paints
        viewers++
        if (viewers == 1) { listen(); sound.prepare() }
        awake()
    }

    fun settle(still: Boolean) { motion.still = still || !paints; if (viewers > 0) listen(); awake() }

    fun disappear() {
        viewers = maxOf(0, viewers - 1)
        if (viewers > 0) return
        motion.pause()
        last = 0
        publish()
        view = null
        sensors?.unregisterListener(leaning)
    }

    /** Moves on to the frame at `now`. Two canvases that show one stage during a page turn share its clock. */
    fun tick(now: Long): Boolean {
        if (now == last) return true
        val elapsed = if (last == 0L) 1 / 60.0 else ((now - last) / 1e9).coerceIn(0.0, .1)
        last = now
        val moving = motion.step(elapsed)
        publish()
        if (!moving) last = 0
        return moving
    }

    private fun awake() { publish(); wake.trySend(Unit) }

    private fun publish() {
        frame++
        drink = motion.drink
        poured = motion.poured
        pouring = motion.pouring
        motion.glass?.let { glass ->
            isIcing = glass.isIcing; isGarnishing = glass.isGarnishing; isEmptying = glass.isDrinking
            hasIceWaiting = glass.ice.isNotEmpty() && glass.ice.none { it.isIn }
        }
        isTurning = motion.isTurning
        isPractised = motion.isPractised
        val picture = motion.drink?.let { sheets[it.id] }
        sheet = picture?.sheet
        fruit = picture?.fruit.orEmpty()
    }

    private fun want(id: String) {
        if (!paints) return
        // Asked for again, it is the last to go.
        sheets.remove(id)?.let { sheets[id] = it; return }
        if (loading[id]?.isActive == true) return
        val path = CoastArt.path(id) ?: return
        loading[id] = scope.launch {
            val picture = PaintSheet.load(context, path, id)
            loading.remove(id)
            sheets[id] = picture ?: return@launch
            val kept = setOfNotNull(motion.drink?.id, motion.heading?.id, id)
            // A bitmap may still be on its way to the screen, so it is let go rather than recycled.
            while (sheets.size > 4) sheets.remove(sheets.keys.firstOrNull { it !in kept } ?: break)
            awake()
        }
    }

    private fun feel(constant: Int) { view?.performHapticFeedback(constant) }

    // The liquid stays level while the phone leans.
    private val sensors = context.getSystemService(SensorManager::class.java)
    private val leaning = object : SensorEventListener {
        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
        override fun onSensorChanged(event: SensorEvent) {
            val x = -event.values[0] / SensorManager.GRAVITY_EARTH.toDouble(); val y = -event.values[1] / SensorManager.GRAVITY_EARTH.toDouble()
            val turned = when (context.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY)?.rotation) {
                Surface.ROTATION_90 -> -y to x
                Surface.ROTATION_180 -> -x to -y
                Surface.ROTATION_270 -> y to -x
                else -> x to y
            }
            if (motion.lean(turned.first, turned.second)) awake()
        }
    }

    private fun listen() {
        sensors?.unregisterListener(leaning)
        if (motion.still) return
        sensors?.getDefaultSensor(Sensor.TYPE_GRAVITY)?.let { sensors.registerListener(leaning, it, 33_000) }
    }

    companion object {
        /** The painting needs AGSL. Earlier systems show the finished plate, and nothing there invites a hand to pour. */
        val paints = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        @Volatile private var only: PaintStage? = null
        /** The drink of the first page, and of its recipe. */
        fun shared(context: Context): PaintStage = only ?: PaintStage(context.applicationContext).also { only = it }
    }
}
