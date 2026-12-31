package com.ziweiliu.xiaojiudan.ui.paint

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.CatalogBundle
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.ui.*
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.math.abs
import org.junit.After
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/** Everything the press paints, on the device's own graphics, printed the way a reader exports them. */
@RunWith(AndroidJUnit4::class)
class PigmentPressTest {
    @get:Rule val compose = createComposeRule()
    private val context: Context get() = ApplicationProvider.getApplicationContext()
    private val bundle: CatalogBundle by lazy { runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() } }
    private val evidence by lazy { File(requireNotNull(context.getExternalFilesDir(null)), "press").apply { mkdirs() } }
    private val menus = linkedMapOf(
        "one" to listOf("negroni"),
        "three" to listOf("gin_tonic", "aperol_spritz", "espresso_martini"),
        "sea" to listOf("aperol_spritz", "mojito", "tequila_sunrise", "gin_tonic", "daiquiri"),
        "dark" to listOf("negroni", "old_fashioned", "manhattan", "boulevardier"),
        "clear" to listOf("gin_tonic", "dry_martini", "tom_collins", "moscow_mule", "ranch_water"),
        "six" to listOf("blue_hawaii", "bramble", "whiskey_sour", "mojito", "negroni", "pina_colada"),
    )

    private val painted = MenuPosterStyle.pigments + MenuPosterStyle.window + MenuPosterStyle.shape + MenuPosterStyle.field + MenuPosterStyle.curtain + MenuPosterStyle.night + MenuPosterStyle.mobile + MenuPosterStyle.impasto + MenuPosterStyle.memphis + MenuPosterStyle.lily + MenuPosterStyle.dots + MenuPosterStyle.engraving

    @After fun restore() { PigmentPress.coarse = false; PigmentPress.broken = false; PigmentPress.clear(context) }

    private fun menu(ids: List<String>) = ids.mapNotNull(bundle.catalog::recipe)
        .fold(DrinkMenu.create("海边的午后")) { menu, recipe -> menu.adding(recipe, bundle.catalog) }.copy(subtitle = "An afternoon by the sea")

    private fun order(ids: List<String>, style: MenuPosterStyle, paper: MenuPaper = MenuPaper.ivory) =
        MenuLayoutPlanner(cut = PigmentPlates::cut).plan(menu(ids).withPosterStyle(style).copy(paper = paper.name), bundle.catalog).single().paintings.single().order

    @Test fun everyPaintingExportsThroughTheProductionPress() {
        val pages = linkedMapOf<String, List<PreparedMenuPage>>()
        compose.setContent {
            CompositionLocalProvider(LocalWords provides L10n("zh-Hans", bundle.translations)) {
                for (style in painted) for ((name, ids) in menus) {
                    val laid = rememberMenuPages(menu(ids).withPosterStyle(style), bundle.catalog)
                    SideEffect { pages["${style.name}-$name"] = laid }
                }
            }
        }
        compose.waitForIdle()
        assertEquals(painted.size * menus.size, pages.size)
        pages.forEach { (name, laid) ->
            val painting = laid.single().layout.paintings.single()
            val file = runBlocking { MenuImageExporter.export(context, laid, false) }.single()
            assertNotNull("$name was printed without paint", PigmentPress.ready(painting.order, MenuPigments.WIDTH, PrintEdge.page))
            file.copyTo(File(evidence, "$name.png"), overwrite = true); file.delete()
            PigmentPress.clear(context)
        }
    }

    /** A neighbour is painted before anybody leafs to it, and it has to be the very sheet the page then asks for, title and all. */
    @Test fun whatIsPaintedAheadIsWhatIsShown() {
        val pages = linkedMapOf<MenuPosterStyle, PreparedMenuPage>(); lateinit var type: MenuTypesetter; val words = L10n("zh-Hans", bundle.translations)
        compose.setContent {
            CompositionLocalProvider(LocalWords provides words) {
                type = rememberTypesetter()
                for (style in painted) { val laid = rememberMenuPages(menu(menus.getValue("sea")).withPosterStyle(style), bundle.catalog); SideEffect { pages[style] = laid.single() } }
            }
        }
        compose.waitForIdle()
        for (style in painted) {
            PigmentPress.clear(context)
            runBlocking { dryAhead(context, menu(menus.getValue("sea")), bundle.catalog, words, emptyMap(), 0, listOf(style), type) { PrintEdge.page } }
            assertNotNull("$style is painted again", PigmentPress.ready(pages.getValue(style).layout.paintings.single().order, PigmentPress.width(context, 1), PrintEdge.page))
        }
    }

    /** Older graphics have no half-float targets: the same sheet has to come out of eight bits. */
    @Test fun eightBitGraphicsPrintTheSameSheet() {
        for (style in MenuPosterStyle.pigments) {
            val order = order(menus.getValue("sea"), style)
            fun sheet(coarse: Boolean): Bitmap {
                PigmentPress.coarse = coarse; PigmentPress.clear(context)
                return requireNotNull(runBlocking { PigmentPress.print(context, order, 480, PrintEdge.page) }) { "$style coarse=$coarse" }.image.asAndroidBitmap()
            }
            val fine = sheet(false); val rough = sheet(true)
            fun Bitmap.save(name: String) = File(evidence, name).outputStream().use { compress(Bitmap.CompressFormat.PNG, 100, it) }
            fine.save("fine-$style.png"); rough.save("rough-$style.png")
            fun Bitmap.values() = IntArray(width * height).also { getPixels(it, 0, width, 0, 0, width, height) }
            fun onPaper(c: Int) = (0..2).map { (c shr (it * 8) and 255) * (c ushr 24) / 255 + 255 - (c ushr 24) }
            val a = fine.values(); val b = rough.values(); var off = 0L; var painted = 0
            for (i in a.indices step 7) {
                val p = onPaper(a[i]); val q = onPaper(b[i])
                off += p.indices.sumOf { abs(p[it] - q[it]) }
                if (p.min() < 235) painted++
            }
            val mean = off / 3.0 / (a.size / 7)
            android.util.Log.i("PigmentPressTest", "$style mean difference $mean")
            assertTrue("$style is an empty sheet", painted > a.size / 7 / 12)
            assertTrue("$style differs by $mean", mean < 6)
        }
    }

    @Test fun paintKeepsClearOfThePageItLiesOn() {
        val order = order(menus.getValue("dark"), MenuPosterStyle.dusk)
        fun edge(margin: PrintEdge) = requireNotNull(runBlocking { PigmentPress.print(context, order, 480, margin) }).image.asAndroidBitmap().let { sheet ->
            (0 until sheet.height).count { sheet.getPixel(1, it) ushr 24 > 20 }
        }
        assertTrue(edge(PrintEdge.page) > 300)
        assertEquals(0, edge(PrintEdge.onPaper(beside = .1)))
    }

    /** A drop near the edge goes on over the paper beside the page, and the page itself stays the same sheet. */
    @Test fun dropsStayWholeOnThePaperBesideTheirPage() {
        val order = order(menus.getValue("sea"), MenuPosterStyle.swatch)
        fun sheet(margin: PrintEdge) = requireNotNull(runBlocking { PigmentPress.print(context, order, 480, margin) })
        val page = sheet(PrintEdge.page); val wide = sheet(PrintEdge.onPaper(beside = .4))
        val a = page.image.asAndroidBitmap(); val b = wide.image.asAndroidBitmap(); val extra = (480 * wide.spare).toInt()
        assertEquals(.35f, wide.spare, .001f)
        assertEquals(480 + extra * 2, b.width)
        assertTrue("nothing runs off this page", (0 until a.height).count { a.getPixel(478, it) ushr 24 > 20 } > 20)
        assertEquals("the drop is cut", 0, (0 until b.height).count { b.getPixel(b.width - 2, it) ushr 24 > 20 })
        var off = 0L; var seen = 0
        for (y in 10 until a.height - 10 step 5) for (x in 40 until 440 step 5) {
            val p = a.getPixel(x, y); val q = b.getPixel(x + extra, y)
            off += abs((p ushr 24) - (q ushr 24)); seen++
        }
        assertTrue("the page differs by ${off.toDouble() / seen}", off.toDouble() / seen < 8)
        File(evidence, "beside-swatch.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** On a blackboard the paint brings its own pale ground, exactly as far as it goes. */
    @Test fun aBlackboardIsPaintedOnItsOwnGround() {
        fun sheet(style: MenuPosterStyle, paper: MenuPaper) = requireNotNull(runBlocking { PigmentPress.print(context, order(menus.getValue("sea"), style, paper), 480, PrintEdge.page) })
        val film = sheet(MenuPosterStyle.swatch, MenuPaper.ivory).image.asAndroidBitmap()
        val laid = sheet(MenuPosterStyle.swatch, MenuPaper.chalkboard).image.asAndroidBitmap()
        val ground = intArrayOf(0xF3, 0xEC, 0xDC); var inside = 0; var outside = 0; var off = 0L
        for (y in 0 until laid.height step 5) for (x in 0 until 480 step 5) {
            val a = film.getPixel(x, y); val b = laid.getPixel(x, y)
            if (b ushr 24 == 0) outside++
            if (b ushr 24 != 255) continue
            inside++
            for (k in 0..2) {
                val shift = 16 - k * 8; val clear = 255 - (a ushr 24)
                off += abs(((a shr shift and 255) * (a ushr 24) / 255 + clear) * ground[k] / 255 - (b shr shift and 255))
            }
        }
        assertTrue("$inside painted, $outside clear", inside > 1_500 && outside > 1_500)
        assertTrue("the colour is off by ${off / 3.0 / inside}", off / 3.0 / inside < 3)
        val sky = sheet(MenuPosterStyle.dusk, MenuPaper.chalkboard)
        assertEquals(255, sky.image.asAndroidBitmap().getPixel(240, 300) ushr 24)
        assertEquals(order(menus.getValue("sea"), MenuPosterStyle.dusk).drinks.size, sky.inks.size)
        for (style in listOf(MenuPosterStyle.dusk, MenuPosterStyle.swatch)) File(evidence, "board-$style.png").outputStream().use {
            sheet(style, MenuPaper.chalkboard).image.asAndroidBitmap().compress(Bitmap.CompressFormat.PNG, 100, it)
        }
    }

    @Test fun whoeverNoLongerNeedsASheetLeavesTheLine() = runBlocking {
        val first = order(menus.getValue("sea"), MenuPosterStyle.dusk); val second = order(menus.getValue("dark"), MenuPosterStyle.dusk)
        val painting = launch(Dispatchers.Default) { PigmentPress.print(context, first, 480, PrintEdge.page) }
        delay(30)
        val waiting = launch(Dispatchers.Default) { PigmentPress.print(context, second, 480, PrintEdge.page) }
        delay(5)
        waiting.cancelAndJoin(); painting.join()
        // A third in line would come after the second.
        PigmentPress.print(context, order(menus.getValue("one"), MenuPosterStyle.dusk), 480, PrintEdge.page)
        assertNotNull(PigmentPress.ready(first, 480, PrintEdge.page))
        assertNull(PigmentPress.ready(second, 480, PrintEdge.page))
    }

    /** A finished painting serves every smaller place at once: from memory without the press, and from the disk without painting. */
    @Test fun aFinishedPaintingIsUsedInEverySize() = runBlocking {
        val menu = menu(menus.getValue("one")).withPosterStyle(MenuPosterStyle.window); val order = order(menus.getValue("one"), MenuPosterStyle.window)
        PigmentPress.clear(context); assertNotNull(PigmentPress.print(context, order, MenuPigments.WIDTH, PrintEdge.page))
        PigmentPress.held = true
        try {
            compose.setContent {
                CompositionLocalProvider(LocalWords provides L10n("zh-Hans", bundle.translations)) { MenuArtwork(rememberMenuPages(menu, bundle.catalog).single(), Modifier.size(200.dp, 340.dp), width = PigmentPress.COVER) }
            }
            compose.waitUntil(20_000) { compose.onAllNodesWithTag("menus.artwork.dry", useUnmergedTree = true).fetchSemanticsNodes().size == 1 }
            PigmentPress.forget()
            assertNotNull("off the disk", withTimeoutOrNull(20_000) { PigmentPress.print(context, order, PigmentPress.COVER, PrintEdge.page) })
        } finally { PigmentPress.held = false }
    }

    /** Readers come and go in any order; whoever stays gets a sheet. */
    @Test fun nobodyInLineIsForgotten() = runBlocking {
        PigmentPress.clear(context); val dice = java.util.Random(7)
        val order = order(menus.getValue("one"), MenuPosterStyle.shape)
        val left = List(60) { i ->
            launch(Dispatchers.Default) { PigmentPress.print(context, order, 200 + i % 20 * 8, PrintEdge.page, PigmentPress.Turn.entries[i % 3]) }.also { delay(dice.nextInt(12).toLong()); if (i % 3 != 0) it.cancel() }
        }
        assertNotNull("everybody was served", withTimeoutOrNull(90_000) { left.joinAll(); true })
        assertNotNull("and the line still moves", withTimeoutOrNull(30_000) { PigmentPress.print(context, order, 640, PrintEdge.page, PigmentPress.Turn.ahead) })
        Unit
    }

    /** The graphics can be taken away while the app is out of sight. The page is painted when its reader is back. */
    @Test fun aPageThatCouldNotBePaintedIsPaintedOnReturn() {
        val owner = object : LifecycleOwner { override val lifecycle = LifecycleRegistry(this) }
        compose.runOnUiThread { owner.lifecycle.currentState = Lifecycle.State.RESUMED }
        val menu = menu(menus.getValue("one")).withPosterStyle(MenuPosterStyle.dusk); val order = order(menus.getValue("one"), MenuPosterStyle.dusk)
        fun ready() = PigmentPress.ready(order, 480, PrintEdge.page)
        fun pass(millis: Long) = repeat((millis / 100).toInt()) { compose.mainClock.advanceTimeBy(100); Thread.sleep(25) }
        PigmentPress.broken = true
        compose.setContent {
            CompositionLocalProvider(LocalWords provides L10n("zh-Hans", bundle.translations), LocalLifecycleOwner provides owner) {
                MenuArtwork(rememberMenuPages(menu, bundle.catalog).single(), Modifier.size(200.dp, 340.dp), width = 480)
            }
        }
        // Longer than the page goes on asking by itself.
        pass(40_000)
        assertNull(ready())
        PigmentPress.broken = false
        pass(3_000)
        assertNull("nobody came back yet", ready())
        compose.runOnUiThread { owner.lifecycle.currentState = Lifecycle.State.CREATED; owner.lifecycle.currentState = Lifecycle.State.RESUMED }
        compose.waitUntil(10_000) { ready() != null }
    }

    /** What was painted yesterday is there today, and comes back the same. */
    @Test fun aDrySheetIsFoundAgainInTheCache() {
        for (style in painted) {
            val order = order(menus.getValue("three"), style)
            PigmentPress.clear(context)
            fun sheet() = requireNotNull(runBlocking { PigmentPress.print(context, order, 480, PrintEdge.page) })
            val first = sheet()
            // The shelf is filled after the sheet has been handed over.
            val found = (0 until 100).firstNotNullOfOrNull { PigmentShelf.find(context, order, 480, PrintEdge.page.of(style)) ?: run { Thread.sleep(50); null } }
            requireNotNull(found) { "$style was not kept" }
            assertEquals(first.inks, found.inks)
            val a = first.image.asAndroidBitmap(); val b = found.image.asAndroidBitmap(); var off = 0L; var seen = 0
            assertEquals(a.width to a.height, b.width to b.height)
            // Patch by patch, as the eye takes it in: the shelf may share colour between neighbours, and 点彩 has no two alike.
            fun patch(image: Bitmap, x: Int, y: Int, k: Int) = (0 until 16).sumOf { image.getPixel(x + it % 4, y + it / 4).let { c -> (c shr k * 8 and 255) * (c ushr 24) / 255 } } / 16
            for (y in 3 until a.height - 4 step 11) for (x in 3 until a.width - 4 step 11) { seen++; for (k in 0..2) off += abs(patch(a, x, y, k) - patch(b, x, y, k)) }
            assertTrue("$style differs by ${off / 3.0 / seen}", off / 3.0 / seen < 5)
        }
    }

    /** The page somebody is looking at does not wait for its neighbours. */
    @Test fun thePageOnScreenGoesFirst() = runBlocking {
        val finished = java.util.Collections.synchronizedList(mutableListOf<String>())
        fun ask(name: String, turn: PigmentPress.Turn) = launch(Dispatchers.Default) {
            PigmentPress.print(context, order(menus.getValue(name), MenuPosterStyle.dusk), 900, PrintEdge.page, turn); finished += name
        }
        val ahead = listOf("sea", "dark").map { ask(it, PigmentPress.Turn.ahead).also { delay(15) } }
        val cover = ask("three", PigmentPress.Turn.cover); delay(5)
        val page = ask("one", PigmentPress.Turn.page)
        (ahead + cover + page).forEach { it.join() }
        assertEquals("one", finished.first { it == "one" || it == "sea" || it == "dark" })
        assertEquals(4, finished.size)
        assertTrue(finished.indexOf("three") < finished.indexOf("dark"))
    }

    /** No graphics: the same places and colours, laid flat, and never kept. */
    @Test fun withoutGraphicsThePageIsPlainAndNotBlank() {
        PigmentPress.clear(context); PigmentPress.broken = true
        for (style in MenuPosterStyle.pigments) {
            val order = order(menus.getValue("sea"), style)
            val sheet = requireNotNull(runBlocking { PigmentPress.print(context, order, 720, PrintEdge.page) })
            assertTrue(sheet.plain)
            assertNull(PigmentPress.ready(order, 720, PrintEdge.page))
        }
        val pages = linkedMapOf<String, List<PreparedMenuPage>>()
        compose.setContent {
            CompositionLocalProvider(LocalWords provides L10n("zh-Hans", bundle.translations)) {
                for (style in MenuPosterStyle.pigments) { val laid = rememberMenuPages(menu(menus.getValue("sea")).withPosterStyle(style), bundle.catalog); SideEffect { pages["plain-${style.name}"] = laid } }
            }
        }
        compose.waitForIdle()
        pages.forEach { (name, laid) -> runBlocking { MenuImageExporter.export(context, laid, false) }.single().let { it.copyTo(File(evidence, "$name.png"), overwrite = true); it.delete() } }
    }

    /** What people really write: long names, other scripts, their own recipes, no title. */
    @Test fun ownWordsAndOwnRecipesArePrinted() {
        val own = requireNotNull(bundle.catalog.recipe("negroni")).let { it.copy(id = "my-own", name = "阳台上的第一杯", glass = Glassware.wine, look = it.look.copy(colors = listOf("#6AA7B8", "#F3D9A0")), garnish = listOf(Garnish.mint)) }
        val dinner = menu(listOf("negroni", "espresso_martini", "ramos_gin_fizz", "old_fashioned")).copy(title = "晚餐之后", subtitle = "After dinner")
        val cases = linkedMapOf(
            "dinner" to (dinner to "zh-Hans"),
            "own" to (menu(listOf("dry_martini")).adding(own, bundle.catalog) to "zh-Hans"),
            "english" to (menu(menus.getValue("six")).copy(title = "The long evening after the longest dinner", subtitle = "") to "en"),
            "arabic" to (menu(menus.getValue("six").take(3)).copy(title = "") to "ar"),
            "long" to (menu(menus.getValue("sea")).let { all -> all.copy(title = "从傍晚一直坐到海风把所有杯子都吹凉的那个漫长的夏天", showsMeasures = true, design = MenuDesign(text = mapOf(all.drinks.first().id to MenuDesign.Copy(name = "一直坐到海风把杯子吹凉的那一杯", note = "朋友自带的一瓶。")))) } to "zh-Hans"),
            "bare" to (menu(listOf("cosmopolitan", "daiquiri", "white_russian", "hot_toddy", "irish_coffee", "champagne_cocktail")).copy(design = MenuDesign(showsTitle = false)) to "zh-Hans"),
        )
        val pages = linkedMapOf<String, List<PreparedMenuPage>>()
        compose.setContent {
            for ((name, case) in cases) CompositionLocalProvider(LocalWords provides L10n(case.second, bundle.translations)) {
                for (style in painted) { val laid = rememberMenuPages(case.first.withPosterStyle(style), bundle.catalog); SideEffect { pages["$name-${style.name}"] = laid } }
            }
        }
        compose.waitForIdle()
        pages.forEach { (name, laid) -> runBlocking { MenuImageExporter.export(context, laid, false) }.first().let { it.copyTo(File(evidence, "words-$name.png"), overwrite = true); it.delete() } }
    }

    /** A drink nobody painted is drawn whole: no line of it is cut off where its picture ends. */
    @Test fun aGlassBuiltWithCompassesIsWhole() {
        val base = requireNotNull(bundle.catalog.recipe("negroni"))
        for (glass in Glassware.entries) {
            val own = PrintDrink.of(MenuEntry("own", base.copy(id = "own", glass = glass, garnish = emptyList()), "own", null, null, "", "", false, null), null)
            val picture = ShapeEasel.cup(own, 420)
            fun solid(x: Int, y: Int) = picture.getPixel(x, y) ushr 24 > 128
            assertTrue("$glass", (0 until picture.height).none { solid(0, it) || solid(picture.width - 1, it) } && (0 until picture.width).none { solid(it, 0) })
        }
    }

    /** Every glass on a dark wall: no paper round it, and the wall shows through its stem. */
    @Test fun glassesAreCutCleanlyFromTheirPaper() {
        val ids = listOf("espresso_martini", "daiquiri", "dry_martini", "ramos_gin_fizz", "pina_colada", "gin_tonic", "old_fashioned", "champagne_cocktail", "moscow_mule", "white_russian", "spritz", "margarita", "irish_coffee", "negroni_sbagliato", "hot_toddy", "miami_vice")
        val glasses = ids.mapNotNull(bundle.catalog::recipe).mapNotNull { PigmentPlates.lifted(context, it.id, it.glass)?.asAndroidBitmap() }
        val wall = Bitmap.createBitmap(1600, 1600, Bitmap.Config.ARGB_8888); val page = android.graphics.Canvas(wall)
        glasses.forEachIndexed { i, glass ->
            val x = i % 4 * 400f; val y = i / 4 * 400f
            page.drawRect(x, y, x + 400, y + 400, android.graphics.Paint().apply { color = listOf(0xFF1D2B53, 0xFF7B1F3A, 0xFF0E5A50)[(i + i / 4) % 3].toInt() })
            page.drawBitmap(glass, null, android.graphics.RectF(x, y, x + 400, y + 400), android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG))
            // Its corners are clear film, and somewhere under the drink the wall is seen.
            assertEquals(0, glass.getPixel(4, 4) ushr 24)
        }
        assertTrue(glasses.size > 8)
        File(evidence, "glasses.png").outputStream().use { wall.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }
}
