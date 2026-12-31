package com.ziweiliu.xiaojiudan.core

import kotlin.math.*
import kotlin.test.*

/** 睡莲, 点彩 and 铜版: pages that take their form from a drawn scene. */
class ScenePagesTest {
    private val catalog get() = Fixture.catalog
    private val planner = MenuLayoutPlanner(cut = { Fixture.cuts[it.id] })
    private val nine = listOf("negroni", "espresso_martini", "mojito", "daiquiri", "old_fashioned", "gin_tonic", "aviation", "moscow_mule", "spritz")
    private fun page(style: MenuPosterStyle, count: Int, subtitle: String = "The Bar Classics", words: L10n? = null, title: Boolean = true) =
        nine.take(count).fold(DrinkMenu.create("酒吧经典").copy(subtitle = subtitle).withPosterStyle(style)) { menu, id -> menu.adding(requireNotNull(catalog.recipe(id)) { id }, catalog) }
            .let { if (title) it else it.copy(design = it.designOptions.copy(showsTitle = false)) }.let { if (words == null) planner.plan(it, catalog) else planner.plan(it, catalog, words) }.single()

    /** A scene of one colour with a darker line across, and a glass that is a red block with clear film round it. */
    private val scene = PaintPicture(IntArray(1080 * 1440) { if (it / 1080 % 90 < 3) 0xFF404040.toInt() else 0xFFC8C0D8.toInt() }, 1080, 1440)
    private val block = PaintPicture(IntArray(100 * 100) { if (it % 100 in 30 until 70 && it / 100 in 12 until 90) 0xFFC02818.toInt() else 0 }, 100, 100)
    private fun printed(order: PrintOrder, hurry: Boolean = false, keep: () -> Unit = {}): IntArray {
        val plan = MenuPigments.plan(order); val cup = { i: Int -> PaintedCup(block, plan.plates[i]) }
        return when (val job = plan.job) {
            is PrintJob.Lily -> LilyPond(job, 216, hurry, keep).paint(scene, cup)
            is PrintJob.Dots -> DotsLawn(job, 216, hurry, keep).paint(scene, cup)
            is PrintJob.Engraving -> CopperPlate(job, 216, hurry, keep).paint(scene, cup)
            else -> error("$job")
        }
    }
    private val styles = listOf(MenuPosterStyle.lily, MenuPosterStyle.dots, MenuPosterStyle.engraving)

    /** The whole sheet is covered, the glass stands where the names expect it, and the same menu always gives the same sheet. */
    @Test fun everySceneIsPrintedToItsEdges() {
        for (style in styles) for (hurry in listOf(false, true)) {
            val order = page(style, 2).paintings.single().order; val sheet = printed(order, hurry); val plan = MenuPigments.plan(order); val cup = (plan.job as PrintJob.Standing).cups[0]; val at = "$style $hurry"
            assertEquals((216 * order.height).roundToInt() * 216, sheet.size, at); assertTrue(sheet.all { it ushr 24 == 255 }, at)
            var red = 0; var all = 0
            for (y in ((cup.y + cup.height * .4) * 216).toInt() until ((cup.y + cup.height * .8) * 216).toInt()) for (x in ((cup.x + cup.width * .3) * 216).toInt() until ((cup.x + cup.width * .7) * 216).toInt()) { val c = sheet[y * 216 + x]; all++; if ((c shr 16 and 255) > (c and 255) + 20) red++ }
            assertTrue(red > all * .7, "$at $red of $all"); assertContentEquals(sheet, printed(order, hurry), at)
        }
    }

    /** Nobody waits for it any more: it stops where it is. */
    @Test fun aSceneNobodyWaitsForStops() {
        for (style in styles) assertFailsWith<InterruptedException>("$style") { var steps = 0; printed(page(style, 3).paintings.single().order) { if (++steps > 3) throw InterruptedException() } }
    }

    /** 铜版 holds up to nine, numbers them in the order of the menu, and writes on its ribbon in every case. */
    @Test fun thePlateNumbersItsFigures() {
        for (count in 1..9) for (words in listOf(null, L10n("ar", emptyMap()))) {
            val page = page(MenuPosterStyle.engraving, count, words = words)
            assertEquals((0 until count).map(EngravingPage::figure), page.entries.map { cell -> cell.texts.single { it.role == "figure" }.request.text }, "$count")
            assertTrue(page.texts.any { it.role == "ribbon" }, "$count")
        }
        fun ribbon(page: MenuPageLayout) = page.texts.filter { it.role == "ribbon" }.joinToString("") { it.request.text }
        assertEquals("TheBarClassics", ribbon(page(MenuPosterStyle.engraving, 5))); assertEquals("Fig.I–V.", ribbon(page(MenuPosterStyle.engraving, 5, subtitle = "")))
        val long = page(MenuPosterStyle.engraving, 5, subtitle = "From bright and sour to dark and slow, with one for the road")
        assertEquals("Fig.I–V.", ribbon(long)); assertTrue(long.header.any { it.role == "subtitle" }); assertEquals("Fig.I–V.", ribbon(page(MenuPosterStyle.engraving, 5, title = false)))
    }

    /** The mark under a picture keeps clear of it, and never leaves the sheet. */
    @Test fun theMarkStandsBelowThePicture() {
        for (style in styles) for (count in listOf(1, 5)) {
            val page = page(style, count); val foot = page.paintings.single().let { it.top + it.height }; val mark = page.footer.filter { it.role == "brand" }
            assertTrue(mark.isNotEmpty() && mark.all { it.request.fontSize > 0 && it.bounds.y > foot - 6 && it.bounds.bottom < page.height + 6 }, "$style $count")
        }
    }

    /** 浓缩咖啡马天尼 is parted in the middle and stays as large as the name beside it. */
    @Test fun aLongNameIsPartedBeforeItIsMadeSmall() {
        val page = page(MenuPosterStyle.engraving, 2); val (short, long) = page.entries.map { cell -> cell.texts.single { it.role == "name" } }
        assertEquals("浓缩咖啡马天尼", long.request.text); assertTrue(long.request.fontSize >= short.request.fontSize * .9, "${long.request.fontSize} beside ${short.request.fontSize}")
        assertTrue(long.bounds.height > short.bounds.height * 1.5)
    }

    /** 点彩: the first glasses stand in the sun, the last in the shade, and the bands of the view keep their order. */
    @Test fun theLawnLiesBetweenWaterAndShade() {
        for (count in 1..6) for (title in listOf(false, true)) {
            val order = page(MenuPosterStyle.dots, count, title = title).paintings.single().order; val job = MenuPigments.plan(order).job as PrintJob.Dots
            assertTrue(job.hills < job.shore && job.shore < job.dusk && job.dusk < order.height * 1080, "$count"); assertEquals(title, job.titled); assertTrue(job.names.last().pale)
            if (count > 2) assertFalse(job.names.first().pale)
        }
    }
}
