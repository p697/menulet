package com.ziweiliu.xiaojiudan.ui.paint

import android.app.ActivityManager
import android.content.ComponentCallbacks2
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.GLES30.*
import android.opengl.GLUtils
import android.util.Log
import android.util.LruCache
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.*

/**
 * Lays, runs and dries the paint of a printed menu and hands it back as ink on clear film, or on its own ground (iOS `PigmentPress`). Preview and
 * export use the same sheet. One thread paints one sheet at a time: the page being looked at first, then covers, then the
 * neighbours. A sheet nobody waits for any more is put down half done. Dry ones are kept in memory and in the cache folder.
 */
internal object PigmentPress {
    /**
     * A dry sheet, and the ink each name is set in where the paint decides it. `plain` ones were made without the graphics
     * device: good enough to look at, not to keep.
     */
    class Sheet(val image: ImageBitmap, val inks: List<Pigment> = emptyList(), val spare: Float = 0f, val plain: Boolean = false)

    /** Who asks. The first goes before the others. */
    enum class Turn { page, cover, ahead }

    private data class Key(val order: PrintOrder, val width: Int, val edge: PrintEdge)
    private const val MB = 1024 * 1024
    /** How wide a cover is painted. */
    const val COVER = 480
    private val rack = object : LruCache<Key, Sheet>(48 * MB) {
        override fun sizeOf(key: Key, value: Sheet) = value.image.width * value.image.height * 4
    }

    private class Job(val context: Context, val key: Key, var turn: Turn, val number: Int) {
        val done = CompletableDeferred<Sheet?>()
        var readers = 0
        var painting = false
    }
    private val line = ArrayList<Job>()
    private val sketching = Dispatchers.Default.limitedParallelism(2)
    /** A window takes far longer to cut than a flat painting to lay, and so do the others whose glasses stand there meanwhile. Nothing else stands in line behind one. */
    private val cutting = Dispatchers.Default.limitedParallelism(1)
    private var count = 0
    private val worker = Executors.newSingleThreadExecutor { Thread(it, "pigment press").apply { priority = Thread.MIN_PRIORITY + 2 } }
    private val shelving = Executors.newSingleThreadExecutor { Thread(it, "pigment shelf").apply { priority = Thread.MIN_PRIORITY } }
    private var bench: PigmentBench? = null

    /** Tests ask for the eight-bit path of older graphics. */
    @Volatile internal var coarse = false
    /** Tests take the graphics away. */
    @Volatile internal var broken = false
    /** Tests keep the press from finishing, to see what a reader sees until it has. */
    @Volatile internal var held = false

    // Room

    private var measured = false
    @Volatile private var widest = MenuPigments.WIDTH

    /** What this phone can spare: a full sheet is eight megabytes, and a small phone gets smaller ones. */
    private fun measure(context: Context) = synchronized(line) {
        if (measured) return@synchronized
        measured = true
        val manager = context.getSystemService(ActivityManager::class.java)
        val memory = ActivityManager.MemoryInfo().also { manager.getMemoryInfo(it) }.totalMem
        if (manager.isLowRamDevice || memory in 1 until 1_900L * MB) { widest = 720; PigmentPlates.fewer() }
        rack.resize((memory / 64).coerceIn(16L * MB, 48L * MB).toInt())
        context.applicationContext.registerComponentCallbacks(object : ComponentCallbacks2 {
            override fun onConfigurationChanged(configuration: Configuration) = Unit
            @Deprecated("Deprecated in Java") override fun onLowMemory() = trim(0)
            @Suppress("DEPRECATION") override fun onTrimMemory(level: Int) = when {
                level >= ComponentCallbacks2.TRIM_MEMORY_BACKGROUND || level == ComponentCallbacks2.TRIM_MEMORY_RUNNING_CRITICAL -> trim(0)
                level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW -> trim(rack.maxSize() / 3)
                else -> Unit
            }
        })
    }
    /** Whether this phone paints smaller sheets than others. */
    internal fun small(context: Context): Boolean { measure(context); return widest < MenuPigments.WIDTH }
    private fun trim(size: Int) { rack.trimToSize(size); if (size == 0) PigmentPlates.trim() }

    /** How wide to paint. A long image joins many paintings; together they stay within one page's memory. */
    fun width(context: Context, paintings: Int): Int { measure(context); return min(widest, (widest * sqrt(3.0 / max(1, paintings))).toInt()) }

    fun ready(order: PrintOrder, width: Int, edge: PrintEdge): Sheet? = rack.get(Key(order, width, edge.of(order.style)))
    /** The same painting at whatever size it was last finished in, the largest first. */
    fun near(order: PrintOrder, edge: PrintEdge): Sheet? { val own = edge.of(order.style); return rack.snapshot().entries.filter { it.key.order == order && it.key.edge == own }.maxByOrNull { it.key.width }?.value }
    /** Off the shelf, in the largest size it was ever finished in. */
    private fun shelved(context: Context, order: PrintOrder, edge: PrintEdge, above: Int = 0): Sheet? = if (coarse || broken) null else
        listOf(MenuPigments.WIDTH, 720, COVER).filter { it > above }.firstNotNullOfOrNull { width -> PigmentShelf.find(context, order, width, edge)?.also { rack.put(Key(order, width, edge), it) } }
    /** For tests: only what is on disk is left. */
    internal fun forget() { shelving.submit { }.get(); rack.evictAll() }
    /** For tests: nothing is dry any more, in memory or on disk. */
    internal fun clear(context: Context) { rack.evictAll(); shelving.submit { PigmentShelf.clear(context) }.get() }

    /**
     * The same picture in a hurry, for the moment until the real one is dry: a window at a third of its size, a flat painting of the
     * others, half as wide as the sheet of `width` it stands in for. It does not wait in line, and it is never kept. One that was
     * finished before, in any size, is better than either.
     */
    suspend fun draft(context: Context, order: PrintOrder, edge: PrintEdge, width: Int = MenuPigments.WIDTH): Sheet? = withContext(sketching) {
        val plan = MenuPigments.plan(order, edge.of(order.style)); val going = coroutineContext; val began = System.nanoTime()
        try {
            near(order, edge) ?: shelved(context, order, edge.of(order.style)) ?: when (val work = plan.job) {
                // Everything on it is drawn while it waits; a small one would only be a softer one.
                is PrintJob.Mobile -> null
                is PrintJob.Standing -> withContext(cutting) { hurried(context, order, plan, work, going) }
                is PrintJob.Shapes -> Sheet(ShapeEasel.paint(work, min(540, width / 2)).asImageBitmap(), plain = true)
                else -> PlainPaint.paint(order, plan, min(540, width / 2))
            }.also { Log.d("PigmentPress", "draft ${order.style.name} ${order.drinks.size} ${(System.nanoTime() - began) / 1_000_000} ms") }
        } catch (left: CancellationException) { throw left } catch (failure: Throwable) {
            going.ensureActive()
            Log.w("PigmentPress", "no draft", failure); null
        }
    }

    private fun hurried(context: Context, order: PrintOrder, plan: PrintPlan, work: PrintJob.Standing, going: kotlin.coroutines.CoroutineContext): Sheet? {
        val keep = { going.ensureActive() }; val cup = { i: Int -> PigmentPlates.standing(context, order, plan, i, hurry = true) }
        fun sheet(page: Bitmap, inks: List<Pigment> = emptyList()) = Sheet(page.asImageBitmap(), inks, plain = true)
        return when (work) {
            is PrintJob.Window -> sheet(PigmentWindow.paint(work, PigmentPlates.stand(context, order, plan, hurry = true), 360, hurry = true, keep = keep))
            is PrintJob.Memphis -> sheet(MemphisEasel.paint(work, 540, keep, cup))
            is PrintJob.Impasto -> sheet(ImpastoEasel.paint(work, 360, hurry = true, keep, cup))
            is PrintJob.Night -> sheet(NightEasel.paint(work, 360, hurry = true, keep) { PigmentPlates.lit(context, order, plan, it, hurry = true) })
            is PrintJob.Curtain -> sheet(CurtainEasel.paint(work, 360, hurry = true, keep, cup))
            is PrintJob.Field -> FieldEasel.paint(work, 360, hurry = true, keep, cup).let { (page, inks) -> sheet(page, inks) }
            is PrintJob.Lily -> sheet(SceneEasel.paint(context, work, 360, hurry = true, keep, cup))
            is PrintJob.Dots -> sheet(SceneEasel.paint(context, work, 360, hurry = true, keep, cup))
            is PrintJob.Engraving -> sheet(SceneEasel.paint(context, work, 540, hurry = true, keep, cup))
            is PrintJob.Mobile -> null
        }
    }

    /** Its colours alone, small and soft, quick enough to be made while a cover is put on the wall. A page that shows its glasses meanwhile brings its own ground, and a table without glasses would be a hole. */
    fun flat(order: PrintOrder, edge: PrintEdge): Sheet? = runCatching {
        val plan = MenuPigments.plan(order, edge.of(order.style))
        when (val work = plan.job) {
            is PrintJob.Standing, is PrintJob.Room -> null
            is PrintJob.Shapes -> Sheet(ShapeEasel.paint(work, 200).asImageBitmap(), plain = true)
            is PrintJob.Dusk -> PlainPaint.paint(order, plan, 72)
            else -> PlainPaint.paint(order, plan, 200)
        }
    }.getOrNull()

    // The line

    /** Null when not even a plain sheet could be made. A reader who leaves takes their order along, begun or not. */
    suspend fun print(context: Context, order: PrintOrder, width: Int, edge: PrintEdge, turn: Turn = Turn.page): Sheet? {
        measure(context)
        val key = Key(order, width, edge.of(order.style))
        rack.get(key)?.let { return it }
        val job = synchronized(line) {
            val same = line.firstOrNull { it.key == key }
            (same ?: Job(context.applicationContext, key, turn, count++).also { line += it; worker.execute(::next) }).also { it.readers++; if (turn < it.turn) it.turn = turn }
        }
        try { return job.done.await() } finally { synchronized(line) { if (--job.readers == 0) line -= job } }
    }

    private class PutDown : RuntimeException()

    private fun next() {
        val job = synchronized(line) { line.minWithOrNull(compareBy({ it.turn }, { it.number }))?.also { it.painting = true } } ?: return
        /** Nobody waits for it any more, or somebody is looking at an empty page while it is painted for later. */
        fun unwanted() = synchronized(line) { job !in line || job.turn == Turn.ahead && line.any { it.turn < Turn.ahead } }
        val stopped = AtomicBoolean()
        val sheet = try { rack.get(job.key) ?: find(job) ?: paint(job) { if (unwanted()) { stopped.set(true); throw PutDown() } } } catch (failure: Throwable) {
            // Threads may hand the exception back wrapped, so its type says little.
            if (stopped.get()) {
                synchronized(line) { job.painting = false; if (job in line) worker.execute(::next) }
                return
            }
            Log.w("PigmentPress", "no sheet", failure)
            null
        }
        if (sheet != null && !sheet.plain) rack.put(job.key, sheet)
        synchronized(line) { line -= job }
        job.done.complete(sheet)
    }

    private fun find(job: Job): Sheet? {
        fun smaller(sheet: Sheet): Sheet {
            val from = sheet.image.asAndroidBitmap()
            return Sheet(Bitmap.createScaledBitmap(from, job.key.width, (from.height.toLong() * job.key.width / from.width).toInt(), true).asImageBitmap(), sheet.inks)
        }
        // A cover is the same sheet, only smaller.
        rack.snapshot().entries.firstOrNull { (key, sheet) -> key.order == job.key.order && key.edge == job.key.edge && key.width > job.key.width && sheet.spare == 0f }?.let { (_, sheet) -> return smaller(sheet) }
        if (coarse || broken) return null
        return PigmentShelf.find(job.context, job.key.order, job.key.width, job.key.edge) ?: shelved(job.context, job.key.order, job.key.edge, job.key.width)?.takeIf { it.spare == 0f }?.let(::smaller)
    }

    private fun paint(job: Job, keep: () -> Unit): Sheet {
        val (order, width, edge) = job.key; val began = System.nanoTime()
        while (held) { keep(); Thread.sleep(20) }
        val plan = MenuPigments.plan(order, edge)
        fun drawn(width: Int) = when (val work = plan.job) {
            is PrintJob.Window -> Sheet(PigmentWindow.paint(work, PigmentPlates.stand(job.context, order, plan), width, keep = keep).asImageBitmap())
            is PrintJob.Shapes -> Sheet(ShapeEasel.paint(work, width).asImageBitmap())
            is PrintJob.Night -> Sheet(NightEasel.paint(work, width, keep = keep) { PigmentPlates.lit(job.context, order, plan, it) }.asImageBitmap())
            is PrintJob.Impasto -> Sheet(ImpastoEasel.paint(work, width, keep = keep) { PigmentPlates.standing(job.context, order, plan, it) }.asImageBitmap())
            is PrintJob.Memphis -> Sheet(MemphisEasel.paint(work, width, keep) { PigmentPlates.standing(job.context, order, plan, it) }.asImageBitmap())
            is PrintJob.Mobile -> Sheet(MobileEasel.paint(work, width, keep) { PigmentPlates.standing(job.context, order, plan, it) }.asImageBitmap())
            is PrintJob.Curtain -> Sheet(CurtainEasel.paint(work, width, keep = keep) { PigmentPlates.standing(job.context, order, plan, it) }.asImageBitmap())
            is PrintJob.Field -> FieldEasel.paint(work, width, keep = keep) { PigmentPlates.standing(job.context, order, plan, it) }.let { (page, inks) -> Sheet(page.asImageBitmap(), inks) }
            is PrintJob.Lily -> Sheet(SceneEasel.paint(job.context, work, width, keep = keep) { PigmentPlates.standing(job.context, order, plan, it) }.asImageBitmap())
            is PrintJob.Dots -> Sheet(SceneEasel.paint(job.context, work, width, keep = keep) { PigmentPlates.standing(job.context, order, plan, it) }.asImageBitmap())
            is PrintJob.Engraving -> Sheet(SceneEasel.paint(job.context, work, width, keep = keep) { PigmentPlates.standing(job.context, order, plan, it) }.asImageBitmap())
            // The system may have taken a used bench's context away while the app was out of sight. A new one gets another try.
            else -> { val used = bench != null; lay(job.context, order, width, edge, keep) ?: (if (used) lay(job.context, order, width, edge, keep) else null) ?: PlainPaint.paint(order, plan, min(width, 720)) }
        }
        val sheet = try { drawn(width) } catch (full: OutOfMemoryError) {
            // Everything else goes first, then half the size: a softer page is still a page.
            Log.w("PigmentPress", "out of memory at $width")
            trim(0); System.gc()
            drawn(width / 2)
        }
        sheet.image.prepareToDraw()
        Log.d("PigmentPress", "${order.style} ${order.drinks.size} at $width${if (sheet.plain) " plain" else ""} ${(System.nanoTime() - began) / 1_000_000} ms")
        if (!sheet.plain && !coarse) shelving.execute { PigmentShelf.keep(job.context, order, width, edge, sheet) }
        return sheet
    }

    private fun lay(context: Context, order: PrintOrder, width: Int, edge: PrintEdge, keep: () -> Unit): Sheet? = try {
        check(!broken) { "no graphics" }
        if (bench?.coarse != coarse) { bench?.release(); bench = null }
        val table = bench ?: PigmentBench(coarse).also { bench = it }
        table.lay(context, order, width, edge, keep)
    } catch (stopped: PutDown) { throw stopped } catch (full: OutOfMemoryError) { throw full } catch (failure: Throwable) {
        Log.w("PigmentPress", "sheet not finished", failure)
        runCatching { bench?.release() }
        bench = null
        null
    }
}

/** The graphics context and everything on it. Only the press's own thread touches it. */
private class PigmentBench(val coarse: Boolean) {
    private class Tex(val id: Int, val width: Int, val height: Int)
    private class Program(val id: Int) {
        private val places = HashMap<String, Int>()
        fun at(name: String) = places.getOrPut(name) { glGetUniformLocation(id, name) }
    }
    private class Proof(val bytes: ByteBuffer, val width: Int, val height: Int) : PrintProof {
        override fun light(area: MenuRect, paper: Pigment): Triple<Double, Double, Double> {
            val step = max(1, width / 90); val found = ArrayList<Double>()
            for (y in max(0, (area.y * width).toInt()) until min(height, (area.bottom * width).toInt()) step step)
                for (x in max(0, (area.x * width).toInt()) until min(width, (area.right * width).toInt()) step step) {
                    val at = (y * width + x) * 4; val clear = 1 - (bytes[at + 3].toInt() and 255) / 255.0
                    fun part(k: Int, sheet: Double) = (bytes[at + k].toInt() and 255) / 255.0 + sheet * clear
                    found += Pigment(part(0, paper.r), part(1, paper.g), part(2, paper.b)).relativeLuminance
                }
            if (found.isEmpty()) return Triple(1.0, 1.0, 1.0)
            found.sort()
            return Triple(found[found.size * 8 / 100], found[found.size / 2], found[found.size * 92 / 100])
        }
        /** A lost context reads back nothing at all, without an error. */
        private val blank get() = (3 until bytes.capacity() step 4 * 97).all { bytes[it].toInt() == 0 }
        fun image(): ImageBitmap = check(!blank) { "nothing was painted" }.let { createBitmap(width, height).also { bytes.rewind(); it.copyPixelsFromBuffer(bytes); it.prepareToDraw() }.asImageBitmap() }
    }

    private val display: EGLDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
    private var glass: EGLContext = EGL14.EGL_NO_CONTEXT
    private var surface: EGLSurface = EGL14.EGL_NO_SURFACE
    private val programs = HashMap<String, Program>()
    private val frame: Int
    /** Textures of the sheet on the bench, given back when it is done. */
    private val laid = ArrayList<Int>()
    private val noise: Tex
    private val low: Boolean

    init {
        try {
            check(EGL14.eglInitialize(display, IntArray(1), 0, IntArray(1), 0)) { "no display" }
            val configs = arrayOfNulls<EGLConfig>(1); val count = IntArray(1)
            // EGL_OPENGL_ES3_BIT_KHR
            check(EGL14.eglChooseConfig(display, intArrayOf(EGL14.EGL_RENDERABLE_TYPE, 0x40, EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT,
                EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8, EGL14.EGL_NONE), 0, configs, 0, 1, count, 0) && count[0] > 0) { "no config" }
            // The page on screen goes first: EGL_IMG_context_priority, low.
            val polite = EGL14.eglQueryString(display, EGL14.EGL_EXTENSIONS).orEmpty().contains("EGL_IMG_context_priority")
            val wanted = intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3) + (if (polite) intArrayOf(0x3100, 0x3103) else intArrayOf()) + EGL14.EGL_NONE
            glass = EGL14.eglCreateContext(display, configs[0], EGL14.EGL_NO_CONTEXT, wanted, 0)
            check(glass != EGL14.EGL_NO_CONTEXT) { "no context" }
            surface = EGL14.eglCreatePbufferSurface(display, configs[0], intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE), 0)
            check(EGL14.eglMakeCurrent(display, surface, surface, glass)) { "not current" }
            val extensions = glGetString(GL_EXTENSIONS).orEmpty()
            low = coarse || "EXT_color_buffer_half_float" !in extensions && "EXT_color_buffer_float" !in extensions
            frame = IntArray(1).also { glGenFramebuffers(1, it, 0) }[0]
            glBindVertexArray(IntArray(1).also { glGenVertexArrays(1, it, 0) }[0])
            glDisable(GL_DITHER)
            glPixelStorei(GL_PACK_ALIGNMENT, 1)
            glPixelStorei(GL_UNPACK_ALIGNMENT, 1)
            noise = mixNoise()
        } catch (failure: Throwable) { release(); throw failure }
    }

    fun release() {
        if (glass == EGL14.EGL_NO_CONTEXT) return
        EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
        if (surface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, surface)
        EGL14.eglDestroyContext(display, glass)
        glass = EGL14.EGL_NO_CONTEXT
    }

    // The bench itself

    private fun program(name: String, fragment: String, strip: Boolean = false) = programs.getOrPut(name) {
        fun shader(kind: Int, source: String): Int {
            val id = glCreateShader(kind)
            glShaderSource(id, source); glCompileShader(id)
            val done = IntArray(1); glGetShaderiv(id, GL_COMPILE_STATUS, done, 0)
            check(done[0] != 0) { "$name: ${glGetShaderInfoLog(id)}" }
            return id
        }
        val id = glCreateProgram()
        val parts = listOf(shader(GL_VERTEX_SHADER, if (strip) PigmentShaders.STRIP else PigmentShaders.PAGE), shader(GL_FRAGMENT_SHADER, PigmentShaders.fragment(fragment, low)))
        parts.forEach { glAttachShader(id, it) }
        glLinkProgram(id)
        val done = IntArray(1); glGetProgramiv(id, GL_LINK_STATUS, done, 0)
        check(done[0] != 0) { "$name: ${glGetProgramInfoLog(id)}" }
        parts.forEach(::glDeleteShader)
        Program(id)
    }

    private fun texture(width: Int, height: Int, paint: Boolean = true, repeat: Boolean = false, keep: Boolean = false): Tex {
        val id = IntArray(1).also { glGenTextures(1, it, 0) }[0]
        if (!keep) laid += id
        glActiveTexture(GL_TEXTURE0)
        glBindTexture(GL_TEXTURE_2D, id)
        glTexStorage2D(GL_TEXTURE_2D, 1, if (paint && !low) GL_RGBA16F else GL_RGBA8, max(1, width), max(1, height))
        filter(GL_LINEAR, if (repeat) GL_REPEAT else GL_CLAMP_TO_EDGE)
        return Tex(id, max(1, width), max(1, height))
    }
    private fun filter(kind: Int, wrap: Int) {
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, kind); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, kind)
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, wrap); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, wrap)
    }
    private fun upload(image: Bitmap): Tex {
        val target = texture(image.width, image.height, paint = false)
        GLUtils.texSubImage2D(GL_TEXTURE_2D, 0, 0, 0, image)
        return target
    }

    private fun onto(target: Tex, white: Boolean = false) {
        glBindFramebuffer(GL_FRAMEBUFFER, frame)
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, target.id, 0)
        val status = glCheckFramebufferStatus(GL_FRAMEBUFFER)
        check(status == GL_FRAMEBUFFER_COMPLETE) { "target ${target.width}×${target.height}: $status, ${glGetError()}" }
        glViewport(0, 0, target.width, target.height)
        if (white) { glClearColor(1f, 1f, 1f, 1f); glClear(GL_COLOR_BUFFER_BIT) }
    }

    private inner class Pass(val program: Program) {
        private var unit = 0
        fun tex(name: String, value: Tex) {
            glActiveTexture(GL_TEXTURE0 + unit); glBindTexture(GL_TEXTURE_2D, value.id); glUniform1i(program.at(name), unit++)
        }
        fun set(name: String, vararg values: Float) = floats(name, values, values.size)
        /** `size` numbers to each element of an array. */
        fun floats(name: String, values: FloatArray, size: Int) {
            val at = program.at(name); val count = values.size / size
            when (size) { 1 -> glUniform1fv(at, count, values, 0); 2 -> glUniform2fv(at, count, values, 0); 3 -> glUniform3fv(at, count, values, 0); else -> glUniform4fv(at, count, values, 0) }
        }
        fun whole(name: String, value: Int) = glUniform1i(program.at(name), value)
    }
    private fun pass(program: Program, set: Pass.() -> Unit) { glUseProgram(program.id); Pass(program).set() }
    private fun draw(target: Tex, name: String, fragment: String, set: Pass.() -> Unit) {
        onto(target)
        pass(program(name, fragment), set)
        glDrawArrays(GL_TRIANGLES, 0, 3)
    }
    private fun blur(source: Tex, through: Tex, target: Tex, sigma: Float, step: Float = 1f) {
        draw(through, "blur", PigmentShaders.BLUR) { tex("S", source); set("tap", step / source.width, 0f, sigma) }
        draw(target, "blur", PigmentShaders.BLUR) { tex("S", through); set("tap", 0f, step / source.height, sigma) }
    }
    /** What multiplies the light already there. */
    private fun multiplied(body: () -> Unit) {
        glEnable(GL_BLEND); glBlendFunc(GL_DST_COLOR, GL_ZERO)
        try { body() } finally { glDisable(GL_BLEND) }
    }
    private fun strip(name: String, fragment: String, box: FloatArray, tall: Float, set: Pass.() -> Unit) {
        pass(program(name, fragment, strip = true)) { floats("box", box, 4); set("tall", tall); set() }
        glDrawArrays(GL_TRIANGLE_STRIP, 0, 4)
    }

    private fun read(target: Tex): Proof {
        onto(target)
        val bytes = ByteBuffer.allocateDirect(target.width * target.height * 4).order(ByteOrder.nativeOrder())
        glReadPixels(0, 0, target.width, target.height, GL_RGBA, GL_UNSIGNED_BYTE, bytes)
        val error = glGetError()
        check(error == GL_NO_ERROR) { "graphics error $error" }
        return Proof(bytes, target.width, target.height)
    }

    private fun <T> sheet(body: () -> T): T = try { body() } finally {
        if (laid.isNotEmpty()) glDeleteTextures(laid.size, laid.toIntArray(), 0)
        laid.clear()
    }

    /** The gradients and the shuffle behind the noise: 256 directions, then 1,024 indices. */
    private fun mixNoise(): Tex = sheet {
        val dice = PigmentDice(20_261_226)
        val shuffle = FloatArray(1024) { floor(dice.next() * 256).toFloat() }
        val turns = FloatArray(512); for (i in 0 until 256) { val a = dice.next() * 6.2832; turns[i * 2] = cos(a).toFloat(); turns[i * 2 + 1] = sin(a).toFloat() }
        val id = IntArray(1).also { glGenTextures(1, it, 0) }[0]; laid += id
        glActiveTexture(GL_TEXTURE0)
        glBindTexture(GL_TEXTURE_2D, id)
        glTexImage2D(GL_TEXTURE_2D, 0, GL_R32F, 1536, 1, 0, GL_RED, GL_FLOAT, FloatBuffer.wrap(turns + shuffle).direct())
        filter(GL_NEAREST, GL_CLAMP_TO_EDGE)
        texture(512, 512, repeat = true, keep = true).also { target ->
            draw(target, "noise", PigmentShaders.NOISE) { tex("lattice", Tex(id, 1536, 1)) }
        }
    }
    private fun FloatBuffer.direct() = ByteBuffer.allocateDirect(capacity() * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().also { it.put(this); it.rewind() }

    // Printing

    /** Asked between the coats of a sheet, and throws when it is no longer wanted. */
    private var keep: () -> Unit = {}

    fun lay(context: Context, order: PrintOrder, width: Int, edge: PrintEdge, keep: () -> Unit): PigmentPress.Sheet {
        this.keep = keep; since = System.nanoTime(); Log.d("PigmentLap", "on ${glGetString(GL_RENDERER)} coarse $coarse ${order.style} ${order.drinks.size} $width") // LAP
        check(EGL14.eglMakeCurrent(display, surface, surface, glass)) { "context lost: ${EGL14.eglGetError()}" }
        val job = MenuPigments.plan(order, edge).job; val ground = order.ground
        return when (job) {
            is PrintJob.Dusk -> {
                val (values, inks) = job.settle { evening(it, job.flow, 260, ground) }
                PigmentPress.Sheet(evening(values, job.flow, width, ground).image(), inks)
            }
            is PrintJob.Swatch -> PigmentPress.Sheet(drops(job.values, width, job.spare, ground).image(), spare = job.spare)
            is PrintJob.Light -> PigmentPress.Sheet(shadows(context, job, width).image())
            is PrintJob.Room -> PigmentPress.Sheet(room(context, job, width).image())
            is PrintJob.Standing, is PrintJob.Shapes -> error("not a wet painting")
        }
    }

    private fun FloatArray.part(from: Int, count: Int) = copyOfRange(from, from + count)

    /** Lay the paint, let it run, then dry it onto a sheet. */
    private fun washed(page: FloatArray, width: Int, runs: Int, flow: FloatArray, spread: Float, wide: Float = 1f,
                       lay: (Tex) -> Unit, dry: (Tex, Tex, Tex) -> Unit): Proof = sheet {
        val base = min(720, (width * .62).toInt()); val w = (base * wide).toInt(); val h = (base * page[0]).toInt()
        var now = texture(w, h); var next = texture(w, h); val spare = texture(w, h)
        lay(now); lap("lay $w $h")
        repeat(runs) {
            draw(next, "run", PigmentShaders.RUN) {
                tex("N", noise); tex("S", now); set("page", page[0], page[1], page[2], page[3]); set("px", 1f / w, 1f / h); floats("flow", flow, 3); set("wide", wide)
            }
            now = next.also { next = now }
            // Give a slow device's screen its turn.
            if (it % 6 == 5) { glFlush(); keep() }
        }
        lap("runs $runs"); blur(now, spare, next, 2.65f, spread); lap("blur")
        val target = texture((width * wide).toInt(), (width * page[5]).toInt(), paint = false)
        dry(target, now, next); lap("dry")
        read(target).also { lap("read") }
    }

    private fun Pass.page(a: FloatArray) { set("page", a[0], a[1], a[2], a[3]); set("trim", a[4], a[5], a[6], a[7]) }

    private fun Pass.ground(color: Pigment?) = if (color == null) set("ground", 1f, 1f, 1f, 0f) else set("ground", color.r.toFloat(), color.g.toFloat(), color.b.toFloat(), 1f)

    /** `a` is `Dusk` in the shader of iOS, number for number. */
    private fun evening(a: FloatArray, flow: Float, width: Int, ground: Pigment?): Proof {
        val calm = a.part(8, 64); val dose = FloatArray(32) { if (it % 2 == 0) a[155 + it / 2] else a[72 + it / 2] }
        val band = FloatArray(68) { val i = it / 4; when (it % 4) { 0 -> a[88 + i]; 1 -> a[105 + i]; 2 -> a[122 + i]; else -> if (i < 16) a[139 + i] else 0f } }
        return washed(a, width, 26, floatArrayOf(flow, .62f, .26f), 1.5f, lay = { target ->
            draw(target, "dusk", PigmentShaders.DUSK) {
                tex("N", noise); page(a); floats("calm", calm, 4); floats("dose", dose, 2); floats("band", band, 4)
                floats("hi", a.part(171, 48), 3); floats("lo", a.part(219, 48), 3); floats("sun", a.part(291, 3), 3)
            }
        }) { target, wet, soft ->
            draw(target, "dusk print", PigmentShaders.DUSK_PRINT) {
                tex("N", noise); tex("S", wet); tex("B", soft); page(a); ground(ground); floats("calm", calm, 4); floats("bloom", a.part(267, 24), 4)
            }
        }
    }

    private fun drops(a: FloatArray, width: Int, spare: Float, ground: Pigment?): Proof {
        fun tone(from: Int, shape: Int) = FloatArray(160) { val i = it / 4; if (it % 4 < 3) a[from + i * 3 + it % 4] else a[249 + i * 2 + shape] }
        return washed(a, width, 24, floatArrayOf(.0013f, .5f, .42f), 1.7f, 1 + 2 * spare, { target ->
            draw(target, "swatch", PigmentShaders.SWATCH) {
                tex("N", noise); page(a); set("spare", spare); whole("count", min(40, a[88].toInt())); floats("blob", a.part(89, 160), 4)
                floats("hi", tone(329, 0), 4); floats("lo", tone(449, 1), 4)
            }
        }) { target, wet, soft ->
            draw(target, "swatch print", PigmentShaders.SWATCH_PRINT) {
                tex("N", noise); tex("S", wet); tex("B", soft); page(a); ground(ground); set("spare", spare)
                floats("bloom", a.part(569, 24), 4); floats("stain", a.part(593, 16), 4); floats("tint", a.part(609, 12), 3)
            }
        }
    }

    // Long shadows

    private class Film(val dye: Tex, val reach: Tex, val lens: Tex, val rim: Float, val mouth: Float)

    private fun shadows(context: Context, job: PrintJob.Light, width: Int): Proof = sheet {
        val height = (width * job.height).toInt(); val light = texture(width, height)
        val films = job.drinks.map { keep(); film(context, it).also { lap("film") } }
        onto(light, white = true)
        multiplied {
            job.shades.zip(films).forEach { (a, film) ->
                strip("shade", PigmentShaders.SHADE, a.part(0, 4), job.height.toFloat()) {
                    tex("S", film.dye); tex("B", film.reach); tex("N", film.lens)
                    set("a", a[4], a[5], a[6], a[7]); set("b", a[8], a[9], a[10], a[11]); set("c", a[12], a[13], a[14], a[15]); set("d", a[16], a[17], a[18]); set("cup", a[20], a[21], film.rim, film.mouth)
                }
                glFlush(); keep(); lap("shade")
            }
        }
        val target = texture(width, height, paint = false)
        draw(target, "cloth", PigmentShaders.CLOTH) { tex("S", light); set("tall", job.height.toFloat()) }
        lap("cloth")
        read(target).also { lap("read") }
    }

    private var since = 0L // LAP
    private fun lap(name: String) { glFinish(); val now = System.nanoTime(); Log.d("PigmentLap", "$name ${(now - since) / 100_000 / 10.0}"); since = System.nanoTime() } // LAP

    /** What one glass does to the light: its colour, how far its edge reaches, and how wide the drink is at every height. */
    private fun film(context: Context, drink: PrintDrink): Film {
        val n = PigmentPlates.SIDE
        val plate = upload(PigmentPlates.picture(context, drink)); val cut = PigmentPlates.cutout(context, drink)
        lap("cut")
        val mask = upload(cut.matte); val lens = upload(cut.lens)
        val pages = List(8) { texture(n, n) }; val dye = texture(n, n); val reach = texture(n, n); val base = drink.colors.first()
        draw(pages[0], "dye", PigmentShaders.DYE) { tex("S", plate); tex("B", mask) }
        listOf(5f, 14f, 36f).forEachIndexed { i, sigma -> blur(pages[0], pages[1], pages[2 + i], sigma) }
        draw(pages[0], "body", PigmentShaders.BODY) { tex("B", mask) }
        blur(pages[0], pages[1], pages[5], 2.6f)
        draw(dye, "film", PigmentShaders.FILM) {
            tex("S", pages[2]); tex("B", pages[3]); tex("T", pages[4]); tex("D", pages[5]); set("base", base.r.toFloat(), base.g.toFloat(), base.b.toFloat())
        }
        listOf(1.5f, 6f, 13f).forEachIndexed { i, sigma -> blur(pages[0], pages[1], pages[5 + i], sigma) }
        draw(reach, "reach", PigmentShaders.REACH) { tex("S", pages[5]); tex("B", pages[6]); tex("T", pages[7]) }
        return Film(dye, reach, lens, cut.rim, cut.mouth)
    }

    // The room of a group portrait

    private fun room(context: Context, job: PrintJob.Room, width: Int): Proof = sheet {
        val a = job.values; val height = (width * a[0]).toInt(); val w = width / 2; val h = height / 2
        val cast = texture(w, h, paint = false); val through = texture(w, h); val soft = texture(w, h)
        val glasses = job.drinks.map { drink -> keep(); PigmentPlates.lifted(context, drink)?.let { upload(it.asAndroidBitmap()) } }
        onto(cast, white = true)
        val page = floatArrayOf(0f, 0f, 1f, a[0])
        multiplied {
            job.seats.forEachIndexed { i, seat ->
                val box = job.drinks[i].box; val x = seat.x.toFloat(); val foot = seat.foot.toFloat(); val side = seat.side.toFloat(); val dim = if (seat.back) .7f else 1f
                glasses[i]?.let { glass ->
                    for ((tinted, strength) in listOf(0f to .36f, 1f to .82f)) strip("cast", PigmentShaders.CAST, page, a[0]) {
                        tex("S", glass); set("at", x, foot, side, box.cx.toFloat()); set("how", tinted, strength * dim)
                        set("sun", job.lean.toFloat(), job.length.toFloat(), box.foot.toFloat(), (box.foot - box.top).toFloat())
                    }
                }
                val breadth = ((box.right - box.left) * seat.side).toFloat() * if (seat.stem) .40f else .56f
                strip("foot", PigmentShaders.FOOT, page, a[0]) { set("at", x, foot - breadth * (if (seat.stem) .10f else .13f), breadth * 1.13f, breadth * .30f) }
            }
        }
        blur(cast, through, soft, max(1f, w * .0034f))
        val target = texture(width, height, paint = false)
        draw(target, "room", PigmentShaders.ROOM) {
            tex("N", noise); tex("S", soft); floats("a", a.part(0, 12), 1)
            floats("pig", a.part(12, 3), 3); floats("paper", a.part(15, 3), 3); floats("lamp", a.part(18, 3), 3); set("inset", a[21])
        }
        read(target)
    }
}

/** The original prints, cut for the press and for the page. */
internal object PigmentPlates {
    const val SIDE = 256
    private val lifted = object : LruCache<String, ImageBitmap>(26 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ImageBitmap) = value.width * value.height * 4
    }

    /** What the press needs to know about a drink's print; null once a recipe is no longer the one that was painted. */
    fun cut(recipe: Recipe): PaintCut? = if (PaintShelf.has(recipe)) PaintShelf.silhouette(recipe.id) else null

    private fun decode(context: Context, path: String, side: Int): Bitmap? = runCatching {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.assets.open(path).use { BitmapFactory.decodeStream(it, null, size) }
        val options = BitmapFactory.Options().apply { inSampleSize = max(1, size.outWidth / side).takeHighestOneBit(); inPremultiplied = true }
        val source = context.assets.open(path).use { BitmapFactory.decodeStream(it, null, options) } ?: return null
        createBitmap(side, side).also { page ->
            page.eraseColor(Color.WHITE)
            Canvas(page).drawBitmap(source, null, Rect(0, 0, side, side), Paint(Paint.FILTER_BITMAP_FLAG))
            source.recycle()
        }
    }.getOrNull()

    /** The print itself, or the drink's own colours for one nobody painted. */
    fun picture(context: Context, drink: PrintDrink): Bitmap {
        drink.plate?.let { CoastArt.path(it) }?.let { decode(context, it, SIDE) }?.let { return it }
        val low = drink.colors.first(); val high = drink.colors.last()
        return createBitmap(SIDE, SIDE).also { page ->
            val row = IntArray(SIDE)
            for (y in 0 until SIDE) {
                row.fill(0xFF000000.toInt() or high.mix(low, (y / SIDE.toDouble() * 2 - .6).coerceIn(0.0, 1.0)).rgb)
                page.setPixels(row, 0, SIDE, 0, y, SIDE, 1)
            }
        }
    }

    /** `rim` is the row the glass opens at and `mouth` half its width there, in shares of the picture. */
    class Cutout(val matte: Bitmap, val lens: Bitmap, val rim: Float, val mouth: Float)

    /** Object, drink and garnish as three masks, and the half width of the drink row by row. A glass nobody painted gets a plain tumbler's. */
    fun cutout(context: Context, drink: PrintDrink): Cutout {
        val n = SIDE; val cut = drink.cut; val box = drink.box
        val matte = drink.plate?.let { decode(context, "Coast/pour/$it.webp", n) } ?: createBitmap(n, n)
        val painted = drink.plate != null && cut != null
        val liquid = DoubleArray(n); val glass = DoubleArray(n); val row = IntArray(n)
        for (y in 0 until n) {
            matte.getPixels(row, 0, n, 0, y, n, 1)
            val at = (y + .5) / n; val inside = at > box.surface && at < box.floor
            val half = if (inside) cut?.let { it.halfWidth(at * 100) / 100 } ?: .17 else 0.0; val middle = cut?.let { it.middle(at * 100) / 100 } ?: box.cx
            liquid[y] = half
            var first = n; var last = -1
            for (x in 0 until n) {
                val column = (x + .5) / n
                val body = if (painted) row[x] shr 16 and 255 else if (at > box.top && at < box.foot && abs(column - box.cx) < .19) 255 else 0
                val garnish = if (painted) row[x] and 255 else 0
                row[x] = Color.rgb(body, if (abs(column - middle) < half) 255 else 0, garnish)
                if (body > 110) { first = min(first, x); last = x }
            }
            glass[y] = if (last > first) (last - first) / 2.0 / n else 0.0
            matte.setPixels(row, 0, n, 0, y, n, 1)
        }
        fun even(values: DoubleArray, reach: Int, times: Int): DoubleArray = (0 until times).fold(values) { now, _ ->
            DoubleArray(n) { y -> (-reach..reach).sumOf { now[(y + it).coerceIn(0, n - 1)] } / (2 * reach + 1) }
        }
        val widest = liquid.max()
        val on = even(DoubleArray(n) { if (liquid[it] > .02) 1.0 else 0.0 }, 4, 3)
        val half = even(DoubleArray(n) { max(liquid[it], min(glass[it], widest * 1.06)) }, 3, 2)
        val lens = createBitmap(1, n)
        for (y in 0 until n) lens.setPixel(0, y, Color.rgb((min(1.0, half[y] / .45) * 255).toInt(), (on[y] * 255).toInt(), 0))
        // The rim is where the glass is first as wide as the drink ever gets.
        val rim = glass.indexOfFirst { it > widest * .93 }.coerceAtLeast(0)
        return Cutout(matte, lens, rim / n.toFloat(), min(1.0, widest).toFloat())
    }

    /** The painted glass alone, lifted off its own sheet (iOS `MenuPlate.lift`). */
    fun kept(id: String): ImageBitmap? = lifted.get(id)
    fun lifted(context: Context, id: String, glass: Glassware): ImageBitmap? = lifted.get(id) ?: lift(context, id, glass !in solid, if (PigmentPress.small(context)) 632 else 840)?.also { lifted.put(id, it) }
    fun lifted(context: Context, drink: PrintDrink): ImageBitmap? = drink.plate?.let { lifted(context, it, drink.glass) }
    fun trim() { lifted.evictAll(); sketched.evictAll(); developed.evictAll() }
    private val sketched = LruCache<String, ImageBitmap>(32)
    fun fewer() = lifted.resize(12 * 1024 * 1024)
    /** Nothing shows through metal, clay or china. */
    private val solid = setOf(Glassware.copperMug, Glassware.julep, Glassware.tiki, Glassware.teacup)

    /** A print cut out by its matte alone, small and at once. */
    fun sketch(context: Context, drink: PrintDrink): ImageBitmap? {
        val id = drink.plate ?: return null; val n = 256
        (lifted.get(id) ?: sketched.get(id))?.let { return it }
        val picture = CoastArt.path(id)?.let { decode(context, it, n) } ?: return null; val matte = decode(context, "Coast/pour/$id.webp", n) ?: return null
        val ink = IntArray(n * n); val outline = IntArray(n * n)
        picture.getPixels(ink, 0, n, 0, 0, n, n); matte.getPixels(outline, 0, n, 0, 0, n, n); matte.recycle()
        for (at in ink.indices) ink[at] = (max(outline[at] shr 16 and 255, outline[at] and 255) shl 24) or (ink[at] and 0xFFFFFF)
        picture.setHasAlpha(true); picture.setPixels(ink, 0, n, 0, 0, n, n)
        return picture.asImageBitmap().also { sketched.put(id, it) }
    }

    /** One drink as large as it can stand on a page, and where the whole of its picture lies, in page widths. */
    fun standing(context: Context, order: PrintOrder, plan: PrintPlan, i: Int, hurry: Boolean = false): Pair<Bitmap, RectF> {
        val drink = order.drinks[i]; val print = if (hurry) sketch(context, drink) else lifted(context, drink); val at = if (print != null) plan.plates[i] else (plan.job as PrintJob.Standing).cups[i]
        return (print?.asAndroidBitmap() ?: ShapeEasel.cup(drink, if (hurry) 256 else 840, (plan.job as PrintJob.Standing).behind(i))) to RectF(at.x.toFloat(), at.y.toFloat(), at.right.toFloat(), at.bottom.toFloat())
    }

    /** A drink as it looks in the dark, and everything inside its outline. `area` is where they lie, in shares of its print or, on a page, in page widths. */
    class Lit(val ink: Bitmap, val cover: Bitmap, val area: RectF)
    /** The glasses of the last evening, so that a menu with one drink changed is not developed all over again. */
    private val developed = object : LruCache<String, Lit>(14 * 1024 * 1024) { override fun sizeOf(key: String, value: Lit) = value.ink.byteCount + value.cover.byteCount }

    private fun develop(context: Context, drink: PrintDrink, n: Int): Lit? {
        val id = drink.plate ?: return null; val key = "$id/$n"
        developed.get(key)?.let { return it }
        val cut = drink.cut ?: return null; val picture = CoastArt.path(id)?.let { decode(context, it, n) } ?: return null; val matte = decode(context, "Coast/pour/$id.webp", n) ?: return null
        val left = max(0, ((cut.left - 2) * n / 100).toInt()); val top = max(0, ((cut.top - 2) * n / 100).toInt()); val w = min(n, ((cut.right + 2) * n / 100).toInt()) - left; val h = min(n, ((cut.foot + 2) * n / 100).toInt()) - top
        if (w < 9 || h < 9) return null
        val ink = IntArray(w * h); val outline = IntArray(w * h)
        picture.getPixels(ink, 0, w, left, top, w, h); matte.getPixels(outline, 0, w, left, top, w, h); picture.recycle(); matte.recycle()
        val (lit, cover) = NightGlass.develop(ink, outline, w, h, left, top, n, cut, drink.ice == Ice.crushed, drink.glass in solid); val side = n.toFloat()
        fun sheet(pixels: IntArray) = createBitmap(w, h).also { it.setPixels(pixels, 0, w, 0, 0, w, h) }
        return Lit(sheet(lit), sheet(cover), RectF(left / side, top / side, (left + w) / side, (top + h) / side)).also { developed.put(key, it) }
    }

    /** One drink of 夜场 on its page. One nobody painted is built from circles and straight lines, and stands there as it is. */
    fun lit(context: Context, order: PrintOrder, plan: PrintPlan, i: Int, hurry: Boolean = false): Lit {
        val drink = order.drinks[i]; val at = plan.plates[i]; val lit = develop(context, drink, if (hurry) 256 else 632)
        if (lit != null) return Lit(lit.ink, lit.cover, RectF((at.x + lit.area.left * at.width).toFloat(), (at.y + lit.area.top * at.height).toFloat(), (at.x + lit.area.right * at.width).toFloat(), (at.y + lit.area.bottom * at.height).toFloat()))
        val (cup, area) = standing(context, order, plan, i, hurry)
        return Lit(cup, cup, area)
    }

    /** The same small, in the square of its print, for the moment before the page is painted. */
    fun lamplit(context: Context, drink: PrintDrink): ImageBitmap {
        val n = 256; val lit = develop(context, drink, n) ?: return ShapeEasel.cup(drink, n).asImageBitmap(); val side = n.toFloat()
        return createBitmap(n, n).also { Canvas(it).drawBitmap(lit.ink, lit.area.left * side, lit.area.top * side, null) }.asImageBitmap()
    }

    /** Every drink of a page with where the whole of its picture lies, in page widths. One nobody painted is built from circles and straight lines. */
    fun stand(context: Context, order: PrintOrder, plan: PrintPlan, hurry: Boolean = false): List<Pair<Bitmap, RectF>> {
        val bodies = (plan.job as? PrintJob.Standing)?.cups
        return order.drinks.mapIndexed { i, drink ->
            // A window is sketched small, so its glasses need not be cut any finer.
            val print = (if (hurry) sketch(context, drink) else drink.plate?.let { lift(context, it, drink.glass !in solid, 480) })?.asAndroidBitmap(); val at = if (print != null || bodies == null) plan.plates[i] else bodies[i]
            (print ?: ShapeEasel.cup(drink, 420)) to RectF(at.x.toFloat(), at.y.toFloat(), at.right.toFloat(), at.bottom.toFloat())
        }
    }

    private fun low(c: Int) = min(c shr 16 and 255, min(c shr 8 and 255, c and 255))
    private fun high(c: Int) = max(c shr 16 and 255, max(c shr 8 and 255, c and 255))

    private fun lift(context: Context, id: String, clear: Boolean, n: Int): ImageBitmap? {
        val cut = PaintShelf.silhouette(id)
        val picture = CoastArt.path(id)?.let { decode(context, it, n) } ?: return null
        val matte = decode(context, "Coast/pour/$id.webp", n) ?: return null
        // Only the part with the drink on it is worked on.
        val left = cut?.let { max(0, ((it.left - 3) * n / 100).toInt()) } ?: 0; val top = cut?.let { max(0, ((it.top - 3) * n / 100).toInt()) } ?: 0
        val w = (cut?.let { min(n, ((it.right + 3) * n / 100).toInt()) } ?: n) - left; val h = (cut?.let { min(n, ((it.foot + 3) * n / 100).toInt()) } ?: n) - top
        if (w < 9 || h < 9) return null
        val ink = IntArray(w * h); val outline = IntArray(w * h); val alpha = IntArray(w * h) { 255 }
        picture.getPixels(ink, 0, w, left, top, w, h); matte.getPixels(outline, 0, w, left, top, w, h); matte.recycle()
        trim(ink, outline, alpha, w, h, n)
        if (clear && cut != null) clear(ink, outline, alpha, w, h, left, top, n, cut)
        // Premultiplied, red first, as a bitmap keeps its bytes.
        val sheet = IntArray(n * n)
        for (y in 0 until h) for (x in 0 until w) { val at = y * w + x; val c = ink[at]; sheet[(y + top) * n + x + left] = (alpha[at] shl 24) or ((c and 255) shl 16) or (c and 0xFF00) or (c shr 16 and 255) }
        picture.setHasAlpha(true)
        picture.copyPixelsFromBuffer(java.nio.IntBuffer.wrap(sheet))
        return picture.asImageBitmap()
    }

    /**
     * The matte is a third of the picture's size, and a wash of colour lies round every glass. So the cut is made again, pixel by
     * pixel: from outside across that wash, up to the first thing that is not wash; and the wash is taken out of the edge itself.
     */
    private fun trim(ink: IntArray, outline: IntArray, alpha: IntArray, w: Int, h: Int, side: Int) {
        val all = w * h; val deep = max(3, side / 62); val wide = max(3, side / 170)
        fun cover(at: Int) = max(outline[at] shr 16 and 255, outline[at] and 255)
        fun garnish(at: Int) = (outline[at] shr 16 and 255) < 128 || (outline[at] and 255) > 128
        // 0 the drink, 1 paper, 2 the outermost pixels of the drink.
        val kind = ByteArray(all); val past = ByteArray(all); val ground = FloatArray(all * 3)
        /** How much of a pixel is not the wash beside it. Foam is lighter than its wash, everything else darker. */
        fun paint(at: Int, wash: Int): Float {
            val c = ink[at]; var less = -9f; var more = -999f; var least = 255f
            for (k in 0..2) { val v = (c shr (16 - k * 8) and 255).toFloat(); val g = ground[wash * 3 + k]; less = max(less, (g - v) / g); more = max(more, v - g); least = min(least, g) }
            return if ((outline[at] and 255) > 128 && more > 11) max(less, min(1f, (more - 4) / max(12f, 246 - least))) else less
        }
        for (at in 0 until all) if (cover(at) < 24) kind[at] = 1
        var front = IntArray(all); var next = IntArray(all); var count = 0; val lost = ArrayList<Int>()
        for (y in 2 until h - 2) for (at in y * w + 2 until y * w + w - 2) {
            if (kind[at] != 1.toByte() || kind[at - 1] != 0.toByte() && kind[at + 1] != 0.toByte() && kind[at - w] != 0.toByte() && kind[at + w] != 0.toByte()) continue
            var r = 0f; var g = 0f; var b = 0f; var seen = 0
            for (near in intArrayOf(at, at - 1, at + 1, at - 2, at + 2, at - w, at + w, at - 2 * w, at + 2 * w)) if (kind[near] == 1.toByte()) { val c = ink[near]; r += c shr 16 and 255; g += c shr 8 and 255; b += c and 255; seen++ }
            ground[at * 3] = max(1f, r / seen); ground[at * 3 + 1] = max(1f, g / seen); ground[at * 3 + 2] = max(1f, b / seen)
            front[count++] = at
        }
        while (count > 0) {
            var found = 0
            for (i in 0 until count) {
                val at = front[i]; val x = at % w
                for (k in 0 until 4) {
                    val near = when (k) { 0 -> if (x > 0) at - 1 else -1; 1 -> if (x < w - 1) at + 1 else -1; 2 -> at - w; else -> at + w }
                    if (near < 0 || near >= all || kind[near] != 0.toByte()) continue
                    if (paint(near, at) >= .11f) { for (c in 0..2) ground[near * 3 + c] = ground[at * 3 + c]; kind[near] = 2; continue }
                    past[near] = (past[at] + if (cover(near) > 160) 1 else 0).toByte()
                    // White on white with no line between: there the matte knows better.
                    val loose = garnish(near)
                    if (past[near] > if (loose) deep else wide) { if (!loose) lost += near; continue }
                    for (c in 0..2) ground[near * 3 + c] = max(1f, ground[at * 3 + c] * .8f + (ink[near] shr (16 - c * 8) and 255) * .2f)
                    kind[near] = 1
                    next[found++] = near
                }
            }
            front = next.also { next = front }; count = found
        }
        val reach = wide + 2
        for (at in lost) {
            val x = at % w; val y = at / w
            for (v in max(0, y - reach)..min(h - 1, y + reach)) for (near in v * w + max(0, x - reach)..v * w + min(w - 1, x + reach)) {
                if (kind[near] != 1.toByte() || cover(near) <= 210) continue
                fun clean(k: Int) = ((ink[near] shr (16 - k * 8) and 255) / ground[near * 3 + k].coerceAtLeast(1f) * 255).coerceIn(0f, 255f).toInt()
                kind[near] = 0; ink[near] = Color.rgb(clean(0), clean(1), clean(2))
            }
        }
        // Scissors do not follow every hair of the paper: what sticks out by a pixel or two is cut off.
        val line = PigmentGrain.soft(FloatArray(all) { if (kind[it] == 1.toByte()) 0f else 1f }, w, h, 2)
        for (at in 0 until all) {
            if (kind[at] == 0.toByte() && line[at] >= .98f) continue
            val edge = kind[at] == 2.toByte()
            val own = if (kind[at] == 1.toByte()) 0f else if (edge) (paint(at, at) * 1.3f).coerceIn(0f, 1f) else 1f; val a = min(own, max(0f, (line[at] - .30f) / .28f)).coerceIn(0f, 1f)
            fun part(k: Int): Int { val v = (ink[at] shr (16 - k * 8) and 255).toFloat(); val mine = if (edge) (v - ground[at * 3 + k] * (1 - own)) / max(.01f, own) else v; return (mine.coerceIn(0f, 255f) * a).toInt() }
            ink[at] = Color.rgb(part(0), part(1), part(2)); alpha[at] = (a * 255).toInt()
        }
    }

    /** Where cream stands over the rim, column by column: it goes on down into the glass, and nothing is seen through it. */
    private fun heaped(ink: IntArray, outline: IntArray, w: Int, h: Int, side: Int): FloatArray {
        val columns = BooleanArray(w)
        for (x in 0 until w) {
            var run = 0
            for (y in 0 until h) {
                val at = y * w + x; val c = ink[at]
                if ((outline[at] and 255) > 128) run = if (low(c) > 195 && high(c) - low(c) < 60) run + 1 else 0
                else if ((outline[at] shr 16 and 255) >= 128) { columns[x] = run >= side / 60; break }
            }
        }
        val near = side / 18
        return FloatArray(w) { x -> (-near..near).maxOf { if (columns.getOrElse(x + it) { false }) min(1f, 2 - 2f * abs(it) / near) else 0f } }
    }

    /** Glass with nothing in it lets the wall through: over the drink, and under it down to the foot. Its lines and its lights stay. */
    private fun clear(ink: IntArray, outline: IntArray, alpha: IntArray, w: Int, h: Int, left: Int, top: Int, side: Int, cut: PaintCut) {
        val surface = cut.profile.firstOrNull()?.takeIf { it.size > 3 } ?: return; val floor = cut.profile.last()
        val near = PigmentGrain.soft(FloatArray(w * h) { if (alpha[it] == 255) low(ink[it]).toFloat() else 210f }, w, h, max(2, side / 90)); val unit = 100.0 / side; val heaped = heaped(ink, outline, w, h, side)
        for (y in 0 until h) {
            val row = (y + top) * unit; val over = ((surface[0] - row - 1.2) / 3).coerceIn(0.0, 1.0); val under = ((row - floor[0]) / 3).coerceIn(0.0, 1.0)
            if (over + under <= 0) continue
            // The far half of the surface lies higher than the drink begins.
            val up = (row - surface[0]) / max(.4, surface[1] * surface[3])
            for (at in y * w until (y + 1) * w) {
                if (alpha[at] != 255 || (outline[at] shr 16 and 255) < 128 || (outline[at] and 255) > 128) continue
                val c = ink[at]; val dim = low(c); val across = ((at - y * w + left) * unit - surface[2]) / surface[1]
                val open = max(.5 * over * (1 - heaped[at - y * w]) * ((across * across + up * up - .8) / .25).coerceIn(0.0, 1.0), .66 * under)
                val light = if (under > 0) ((dim - near[at] - 4) / 26.0).coerceIn(0.0, 1.0) else 0.0
                // Peel and pith are painted, however pale.
                val gone = (dim * open * ((38 - high(c) + dim) / 16.0).coerceIn(0.0, 1.0) * (1 - .62 * light)).toInt()
                ink[at] = c - gone * 0x010101; alpha[at] = 255 - gone
            }
        }
    }
}
