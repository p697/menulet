package com.ziweiliu.xiaojiudan.core

import kotlin.math.*
import kotlin.test.*

/** 色幕 and 夜场. */
class StandingPagesTest {
    private val catalog get() = Fixture.catalog
    private val planner = MenuLayoutPlanner(cut = { Fixture.cuts[it.id] })
    private fun page(style: MenuPosterStyle, ids: List<String>, words: L10n? = null, title: Boolean = true) = ids.fold(DrinkMenu.create("海边的午后").copy(subtitle = "An afternoon by the sea").withPosterStyle(style)) { menu, id ->
        menu.adding(requireNotNull(catalog.recipe(id)) { id }, catalog)
    }.let { if (title) it else it.copy(design = it.designOptions.copy(showsTitle = false)) }.let { if (words == null) planner.plan(it, catalog) else planner.plan(it, catalog, words) }.single()
    private val menus = listOf(listOf("negroni"), listOf("pina_colada", "espresso_martini"), listOf("spritz", "daiquiri", "moscow_mule"), listOf("negroni", "espresso_martini", "ramos_gin_fizz", "old_fashioned"),
        listOf("margarita", "blue_lagoon", "mojito", "manhattan", "gin_tonic"), listOf("aviation", "pina_colada", "gin_tonic", "whiskey_sour", "tequila_sunrise", "irish_coffee"))
    private val nine = listOf("negroni", "espresso_martini", "mojito", "daiquiri", "old_fashioned", "gin_tonic", "aviation", "moscow_mule", "spritz")
    private fun MenuRect.apart(o: MenuRect) = right <= o.x || o.right <= x || bottom <= o.y || o.bottom <= y

    /** Every painted glass was measured: `scripts/android/cup_outlines.py` was run after the last print came in. */
    @Test fun everyPrintHasItsOutline() {
        for ((id, cut) in Fixture.cuts) {
            val shape = assertNotNull(cut.shape, id); assertEquals(CupOutline.ROWS * 2, shape.rows.length, id)
            assertTrue(shape.axis in .1..(.9) && shape.stance in .1..1.0, id)
        }
    }

    // 色幕

    /** Paper from edge to edge, every glass with the middle of its foot on its own, every name on its own and clear of the glasses. */
    @Test fun everyLengthCarriesItsGlassAndName() {
        for (words in listOf(null, L10n("ar", emptyMap()))) for (ids in menus) {
            val order = page(MenuPosterStyle.curtain, ids, words).paintings.single().order; val plan = MenuPigments.plan(order); val job = plan.job as PrintJob.Curtain
            assertEquals(.0, job.hangings.first().left); assertEquals(1080.0, job.hangings.last().right)
            assertEquals(if (words == null) ids.indices.toList() else ids.indices.reversed().toList(), job.hangings.map { it.drink })
            job.hangings.zipWithNext { a, b -> assertEquals(a.right, b.left) }
            assertEquals(ids.size, job.hangings.map { it.up }.distinct().size, "$ids")
            for ((k, hanging) in job.hangings.withIndex()) {
                assertTrue(hanging.axis > hanging.left && hanging.axis < hanging.right, "$ids $k"); assertTrue(hanging.cup.bottom < job.floor && hanging.cup.x >= 0 && hanging.cup.right <= 1080, "$ids $k")
                val mark = plan.marks[k]; val x = mark.x * 1080; val half = mark.width * 540; assertEquals(hanging.drink, mark.drink)
                assertTrue(x - half >= hanging.left - 2 && x + half <= hanging.right + 2, "$ids $k name ${x - half}..${x + half} on ${hanging.left}..${hanging.right}")
                val box = MenuRect(x - half, (mark.y - mark.height / 2) * 1080, half * 2, mark.type * 1080)
                for (other in job.hangings) assertNull(CupOutline.of(order.drinks[other.drink]).reach(other.cup, box.y, box.bottom)?.takeIf { it.start < box.right && it.endInclusive > box.x }, "$ids $k")
            }
        }
    }

    @Test fun uprightNames() {
        assertEquals(listOf("尼", "格", "罗", "尼"), CurtainPage.letters("尼格罗尼"))
        assertEquals(listOf("法", "式", "75"), CurtainPage.letters("法式 75"))
        assertNull(CurtainPage.letters("Negroni")); assertNull(CurtainPage.letters("75")); assertNull(CurtainPage.letters("ليمون"))
        assertEquals(listOf(listOf("金", "汤"), listOf("力")), CurtainPage.split(listOf("金", "汤", "·", "力")))
        // A line along the writing lies down with it, and none of the letters gets lost.
        val menu = page(MenuPosterStyle.curtain, menus[1]).entries.first(); assertEquals("椰林飘香", menu.texts.joinToString("") { it.request.text.replace("\n", "") })
        val base = DrinkMenu.create("夜").withPosterStyle(MenuPosterStyle.curtain).adding(requireNotNull(catalog.recipe("negroni")), catalog); val copy = base.copy(design = MenuDesign(text = mapOf(base.drinks[0].id to MenuDesign.Copy(name = "ラムコーク"))))
        val texts = planner.plan(copy, catalog).single().entries.single().texts
        assertEquals(listOf(.0, 90.0), texts.map { it.rotation }); assertEquals("ー", texts[1].request.text); assertEquals("ラ\nム\nコ\n\u3000\nク", texts[0].request.text)
    }

    /** Names that are not upright are turned, and begin at the top whichever way they are written. */
    @Test fun turnedNamesBeginAtTheTop() {
        val latin = page(MenuPosterStyle.curtain, listOf("negroni"), L10n("en", mapOf("en" to mapOf("尼格罗尼" to "Negroni")))).entries.single().texts.single()
        assertEquals(90.0, latin.rotation); assertEquals(MenuAlignment.leading, latin.request.alignment)
        val arabic = page(MenuPosterStyle.curtain, listOf("negroni"), L10n("ar", mapOf("ar" to mapOf("尼格罗尼" to "نيغروني")))).entries.single().texts.single()
        assertEquals(-90.0, arabic.rotation); assertEquals(MenuAlignment.leading, arabic.request.alignment)
        val foreign = page(MenuPosterStyle.curtain, listOf("negroni"), L10n("ar", mapOf("ar" to mapOf("尼格罗尼" to "Negroni")))).entries.single().texts.single()
        assertEquals(90.0, foreign.rotation); assertEquals(MenuAlignment.trailing, foreign.request.alignment)
    }

    @Test fun theDyeIsPaintedToTheEdges() {
        val job = MenuPigments.plan(page(MenuPosterStyle.curtain, menus[3]).paintings.single().order).job as PrintJob.Curtain; val n = CurtainPaint.FINE; val w = 270
        val sheet = CurtainPaint.hang(job, w, job.drinks.map { IntArray(n * n) }); val h = sheet.size / w
        assertTrue(sheet.all { it ushr 24 == 255 })
        fun at(x: Double, y: Double) = sheet[(y * w / 1080).toInt() * w + (x * w / 1080).toInt()].let { Pigment((it shr 16 and 255) / 255.0, (it shr 8 and 255) / 255.0, (it and 255) / 255.0) }
        for (hanging in job.hangings) {
            // Dipped a second time it is darker, and under it there is only paper.
            assertTrue(at(hanging.left + 24, hanging.cup.bottom + 24).lab.x < at(hanging.left + 24, 60.0).lab.x - .04)
            assertTrue(abs(at((hanging.left + hanging.right) / 2, (h - 6) * 1080.0 / w).lab.x - job.ground.lab.x) < .03)
        }
    }

    // 夜场

    /** Tall ones at the back, the names row for row as their glasses stand. */
    @Test fun theCaptionFollowsTheRows() {
        for (words in listOf(null, L10n("ar", emptyMap()))) for (ids in menus + listOf(nine)) {
            val page = page(MenuPosterStyle.night, ids, words); val plan = MenuPigments.plan(page.paintings.single().order); val job = plan.job as PrintJob.Night
            assertEquals(ids.size, job.seats.map { it.drink }.distinct().size)
            assertTrue(job.seats.zipWithNext().all { (a, b) -> job.cups[a.drink].bottom <= job.cups[b.drink].bottom + 1e-9 })
            val rows = plan.marks.groupBy { it.y - it.height / 2 }.toSortedMap().values
            if (ids.size > 3) rows.zipWithNext { back, front ->
                assertTrue(back.minOf { MenuPigments.stature(job.drinks[it.drink].glass) } >= front.maxOf { MenuPigments.stature(job.drinks[it.drink].glass) }, "$ids")
                assertTrue(back.maxOf { job.cups[it.drink].bottom } < front.minOf { job.cups[it.drink].bottom }, "$ids")
            }
            for (row in rows) assertEquals(row.sortedBy { it.x }.map { it.drink }, row.sortedBy { job.cups[it.drink].let { cup -> cup.x + cup.width / 2 } }.map { it.drink }, "$ids")
            val names = plan.marks.map { MenuRect(it.x - it.width / 2, it.y - it.height / 2, it.width, it.height) }
            for (cup in job.cups) { assertTrue(cup.x >= 0 && cup.right <= 1 && cup.bottom <= job.height, "$ids $cup"); assertTrue(names.all { it.bottom < cup.y }, "$ids") }
            for (i in names.indices) for (j in 0 until i) assertTrue(names[i].apart(names[j]), "$ids $i $j")
            assertTrue(page.header.maxOf { it.bounds.bottom } <= names.minOf { it.y } * 440 + 1)
            // The arc stays out of the names.
            assertTrue(job.crown / 1080 > names.maxOf { it.bottom })
        }
    }

    /** Chinese names carry their originals; where they are the originals there is nothing to repeat. */
    @Test fun theOriginalNamesAreAnEcho() {
        val chinese = page(MenuPosterStyle.night, menus[3]); assertEquals(4, chinese.texts.count { it.role == "echo" }); assertTrue(chinese.entries.all { cell -> cell.texts.all { it.bounds.y >= cell.bounds.y - 1 && it.bounds.bottom <= cell.bounds.bottom + 1 } })
        assertEquals(1, chinese.texts.filter { it.role == "echo" }.map { it.bounds.height }.distinct().size)
        val names = menus[3].associate { id -> requireNotNull(catalog.recipe(id)).let { it.name to it.nameEn } }
        assertEquals(0, page(MenuPosterStyle.night, menus[3], L10n("en", mapOf("en" to names))).texts.count { it.role == "echo" })
        assertTrue(page(MenuPosterStyle.night, menus[3], title = false).header.isEmpty())
    }

    /** Android's own Arabic letters bring much air with them. The original stays in its row all the same, clear of the next rule. */
    @Test fun aTallScriptKeepsToItsRow() {
        val tall = object : MenuTextMeasure {
            override fun height(request: MenuTextRequest) = request.fontSize * if (request.font == MenuFont.english) 1.3 else 2.1
            override fun preferredWidth(request: MenuTextRequest) = PrintDrink.ems(request.text) * request.fontSize * .8
        }
        val menu = menus[3].fold(DrinkMenu.create("بعد العشاء").withPosterStyle(MenuPosterStyle.night)) { all, id -> all.adding(requireNotNull(catalog.recipe(id)), catalog) }
        for (cell in MenuLayoutPlanner(tall, cut = { Fixture.cuts[it.id] }).plan(menu, catalog, L10n("ar", emptyMap())).single().entries) {
            val echo = cell.texts.single { it.role == "echo" }.bounds
            assertTrue(echo.bottom <= cell.bounds.bottom + 1, "$echo ${cell.bounds}"); assertTrue(echo.y > cell.bounds.y + cell.bounds.height * .4)
        }
    }

    /** White paper is gone, the lines on it are light, and the paint is still there. */
    @Test fun aPrintStandsInTheDark() {
        val n = 200; val cut = PaintCut(50.0, 90.0, 10.0, 25.0, 75.0, listOf(listOf(45.0, 22.0, 50.0, .2), listOf(82.0, 22.0, 50.0, .2)))
        val inside = { x: Int, y: Int -> x in 50..149 && y in 20..179 }; val wall = { x: Int, y: Int -> inside(x, y) && (x < 53 || x > 146) }
        val paint = IntArray(n * n) { val x = it % n; val y = it / n; if (wall(x, y)) 0xFF777777.toInt() else if (inside(x, y) && y in 92..164) 0xFFC8321E.toInt() else 0xFFFFFFFF.toInt() }
        val mask = IntArray(n * n) { if (inside(it % n, it / n)) 0xFFFF0000.toInt() else 0xFF000000.toInt() }
        val (lit, cover) = NightGlass.develop(paint, mask, n, n, 0, 0, n, cut, crushed = false, solid = false)
        fun alpha(sheet: IntArray, x: Int, y: Int) = sheet[y * n + x] ushr 24
        assertEquals(0, alpha(lit, 10, 100)); assertEquals(0, alpha(cover, 10, 100)); assertEquals(255, alpha(cover, 100, 40))
        assertTrue(alpha(lit, 100, 40) < 40, "empty glass ${alpha(lit, 100, 40)}"); assertTrue(alpha(lit, 51, 40) > 100, "wall"); assertTrue(alpha(lit, 100, 130) > 250, "drink")
        assertTrue(lit[130 * n + 100].let { (it shr 16 and 255) > (it and 255) + 120 })
        assertTrue(alpha(NightGlass.develop(paint, mask, n, n, 0, 0, n, cut, crushed = false, solid = true).first, 100, 40) > 250)
    }

    @Test fun theRoomIsDarkRoundOneLamp() {
        val job = MenuPigments.plan(page(MenuPosterStyle.night, menus[3]).paintings.single().order).job as PrintJob.Night; val w = 270
        val sheet = NightRoom.paint(job, w) { NightRoom.Glass(0, 0, 1, 1, IntArray(1), IntArray(1)) }
        fun light(x: Double, y: Double) = sheet[(y * w / 1080).toInt() * w + (x * w / 1080).toInt()].let { (it shr 16 and 255) + (it shr 8 and 255) + (it and 255) }
        assertTrue(light(540.0, job.lamp) > light(30.0, 30.0) + 60); assertTrue(sheet.all { it ushr 24 == 255 })
        assertTrue(abs((sheet.last() and 0xFFFFFF).let { (it shr 16) + (it shr 8 and 255) + (it and 255) } - (0x08 + 0x1A + 0x16)) < 8)
    }
}
