package com.ziweiliu.xiaojiudan.core

import kotlin.math.*
import kotlin.test.*

/** 悬, 一笔, 孟菲斯, and the pages printed from a scene: 睡莲, 点彩 and 铜版. */
class LoudPagesTest {
    private val catalog get() = Fixture.catalog
    private val planner = MenuLayoutPlanner(cut = { Fixture.cuts[it.id] })
    private val menus = listOf(listOf("negroni"), listOf("pina_colada", "espresso_martini"), listOf("spritz", "daiquiri", "moscow_mule"), listOf("negroni", "espresso_martini", "ramos_gin_fizz", "old_fashioned"),
        listOf("margarita", "blue_lagoon", "mojito", "manhattan", "gin_tonic"), listOf("aviation", "pina_colada", "gin_tonic", "whiskey_sour", "tequila_sunrise", "irish_coffee"))
    private val english = L10n("en", mapOf("en" to catalog.drinks.associate { it.name to it.nameEn }))
    private val arabic = L10n("ar", emptyMap())
    private fun page(style: MenuPosterStyle, ids: List<String>, words: L10n? = null) = ids.fold(DrinkMenu.create("海边的午后").copy(subtitle = "An afternoon by the sea").withPosterStyle(style)) { menu, id ->
        menu.adding(requireNotNull(catalog.recipe(id)) { id }, catalog)
    }.let { if (words == null) planner.plan(it, catalog) else planner.plan(it, catalog, words) }.single()
    private fun MenuRect.meets(o: MenuRect, by: Double = 2.0) = x + by < o.right && o.x + by < right && y + by < o.bottom && o.y + by < bottom
    private fun large(box: MenuRect) = MenuRect(box.x * 1080, box.y * 1080, box.width * 1080, box.height * 1080)
    private fun color(argb: Int) = Pigment((argb shr 16 and 255) / 255.0, (argb shr 8 and 255) / 255.0, (argb and 255) / 255.0)

    /** No name lies on a glass or on another name, and no glass on another, however many there are and whichever way the page is read. */
    @Test fun namesAndGlassesKeepClearOfEachOther() {
        for (style in listOf(MenuPosterStyle.mobile, MenuPosterStyle.impasto, MenuPosterStyle.memphis, MenuPosterStyle.lily, MenuPosterStyle.dots, MenuPosterStyle.engraving)) for (words in listOf(null, english, arabic)) for (ids in menus) {
            val order = page(style, ids, words).paintings.single().order; val plan = MenuPigments.plan(order); val job = plan.job as PrintJob.Standing; val at = "$style ${words?.language} ${ids.size}"
            val cups = job.cups.map(::large); val outlines = order.drinks.map(CupOutline::of); val names = plan.marks.map { it.drink to large(MenuRect(it.x - it.width / 2, it.y - it.height / 2, it.width, it.height)) }
            assertEquals(ids.indices.toList(), names.map { it.first }.sorted(), at)
            for ((drink, name) in names) {
                assertTrue(name.x > 0 && name.right < 1080 && name.y > order.head * 1080 - 1 && name.bottom < order.height * 1080, "$at $drink $name")
                for (i in ids.indices) assertNull(outlines[i].reach(cups[i], name.y + 2, name.bottom - 2)?.takeIf { it.start < name.right - 2 && it.endInclusive > name.x + 2 }, "$at name $drink on glass $i")
                for ((other, box) in names) if (other < drink) assertFalse(name.meets(box), "$at names $drink $other")
            }
            for (i in ids.indices) for (j in 0 until i) assertFalse(outlines[i].touches(outlines[j], cups[i], cups[j], 0.0), "$at glasses $i $j")
        }
    }

    /** Very long names still get a page with every drink on it. */
    @Test fun veryLongNamesStillStand() {
        val recipes = menus[5].map { requireNotNull(catalog.recipe(it)) }; val long = "把所有还没来得及说的话都留给今天晚上最后一杯酒"; val words = "The Last Remarkably Long Goodbye of the Whole Summer"
        for (style in listOf(MenuPosterStyle.mobile, MenuPosterStyle.impasto, MenuPosterStyle.memphis, MenuPosterStyle.lily, MenuPosterStyle.dots, MenuPosterStyle.engraving)) for (name in listOf(long, words)) for (count in 1..6) for (mirrored in listOf(false, true)) {
            val drinks = recipes.take(count).map { PrintDrink.of(MenuEntry(it.id, it, name, null, null, "", "", false, null), Fixture.cuts[it.id]) }
            val foot = style in setOf(MenuPosterStyle.mobile, MenuPosterStyle.lily); val plan = MenuPigments.plan(PrintOrder(style, drinks, 587 / 440.0, mirrored = mirrored, head = (if (foot) 9 else 114) / 440.0, tail = (if (!foot) 0 else if (style == MenuPosterStyle.lily) 112 else 62) / 440.0))
            assertEquals(count, plan.marks.size, "$style $count"); assertEquals(count, (plan.job as PrintJob.Standing).cups.size)
            for (cup in plan.job.cups) assertTrue(cup.x > -.02 && cup.right < 1.02 && cup.height > .08, "$style $count $cup")
        }
    }

    // 悬

    /** Everything hangs from one wire; the leaves and rods stay out of the names. */
    @Test fun nothingOfTheMobileCrossesAName() {
        for (words in listOf(null, english, arabic)) for (ids in menus) {
            val plan = MenuPigments.plan(page(MenuPosterStyle.mobile, ids, words).paintings.single().order); val job = plan.job as PrintJob.Mobile
            assertTrue(job.marks.any { it is MobileMark.Blade } && job.marks.any { it is MobileMark.Line })
            for (mark in plan.marks) {
                // A short name does not fill its room.
                val wide = min(mark.width, BoldType.ems(job.drinks[mark.drink].name) * mark.type); val box = large(MenuRect(mark.x - wide / 2, mark.y - mark.height / 2, wide, mark.height))
                for (leaf in job.marks.filterIsInstance<MobileMark.Blade>()) assertTrue(leaf.outline.none { it.x > box.x + 6 && it.x < box.right - 6 && it.y > box.y + 6 && it.y < box.bottom - 6 }, "${words?.language} ${ids.size} ${mark.drink}")
            }
        }
    }

    // 一笔

    /** A stroke for every drink in its own hue, over the page's own paper, and it runs dry before it ends. */
    @Test fun everyDrinkGetsOneStroke() {
        val order = page(MenuPosterStyle.impasto, menus[1]).paintings.single().order; val job = MenuPigments.plan(order).job as PrintJob.Impasto; val w = 270
        val strokes = job.paint.filterIsInstance<ThickPaint.Stroke>(); assertEquals(2, strokes.size)
        val table = ThickPaint(w, job.height * 1080); job.paint.forEach(table::lay); val sheet = table.dry(job.ground)
        assertTrue(sheet.all { it ushr 24 == 255 })
        fun share(line: List<Spot>) = line.count { val x = (it.x / 4).toInt().coerceIn(0, w - 1); val y = (it.y / 4).toInt().coerceIn(0, table.height - 1); val c = color(sheet[y * w + x]).lab - job.ground.lab; sqrt(c.x * c.x + c.y * c.y + c.z * c.z) > .05 } / line.size.toDouble()
        for (stroke in strokes) {
            val line = stroke.line.filter { it.x in 0.0..1080.0 && it.y in 0.0..job.height * 1080 }
            assertTrue(share(line.take(line.size / 2)) > .5, "${share(line.take(line.size / 2))}")
        }
        val bare = color(sheet[(table.height - 3) * w + 3]).lab - job.ground.lab; assertTrue(abs(bare.x) < .02)
        for (count in menus) assertEquals(count.size, (MenuPigments.plan(page(MenuPosterStyle.impasto, count).paintings.single().order).job as PrintJob.Impasto).paint.count { it is ThickPaint.Stroke })
    }

    /** The slip is as wide as its name and never wider than its room, and two lines of Chinese come out alike. */
    @Test fun slipsAreCutToTheirNames() {
        val page = page(MenuPosterStyle.impasto, menus[3]); val marks = MenuPigments.plan(page.paintings.single().order).marks.associateBy { it.drink }
        page.entries.forEachIndexed { i, cell ->
            val name = cell.texts.single(); val mark = marks.getValue(i); val slip = ImpastoPage.slip(cell.bounds, mark.angle); assertTrue(slip.width <= mark.width * 440 + .01 && slip.height <= mark.height * 440 + .01)
            assertEquals(mark.angle, name.rotation); assertTrue(slip.width - name.request.width in 2.0..26.0, "${slip.width} ${name.request.width}")
        }
        val short = page.entries.minBy { it.entry.name.length }; val long = page.entries.maxBy { it.entry.name.length }; assertTrue(short.bounds.width < long.bounds.width)
    }

    // 孟菲斯

    /** No colour stands behind two glasses, and the squiggles lie on bare paper only. */
    @Test fun shapesAndSquiggles() {
        for (words in listOf(null, arabic)) for (ids in menus) {
            val order = page(MenuPosterStyle.memphis, ids, words).paintings.single().order; val plan = MenuPigments.plan(order); val job = plan.job as PrintJob.Memphis
            val worms = job.marks.filterIsInstance<MemphisMark.Worm>(); val outlines = order.drinks.map(CupOutline::of); assertTrue(worms.isNotEmpty(), "${ids.size}")
            val names = plan.marks.map { large(MenuRect(it.x - it.width / 2, it.y - it.height / 2, it.width, it.height)) }
            for (p in worms.flatMap { it.line }) {
                assertTrue(p.x in 14.0..1066.0 && p.y > order.head * 1080 && p.y < order.height * 1080 - 14)
                assertTrue(names.none { p.x > it.x && p.x < it.right && p.y > it.y && p.y < it.bottom }); outlines.forEachIndexed { i, cup -> assertTrue(cup.reach(large(job.cups[i]), p.y - 1, p.y + 1)?.let { p.x !in it } ?: true) }
            }
        }
    }

    /** Flat inks, a black line round them and a shadow to the lower right; what is clear stays half open. */
    @Test fun aGlassIsPrintedInAFewFlatInks() {
        val n = 200; val dice = PigmentDice(3); val film = IntArray(n * n) { val x = it % n; val y = it / n; val g = (dice.next() * 30).toInt()
            if (x !in 50..149 || y !in 30..169) 0 else if (y < 70) 0x50E8E8E8 else if (y < 120) (0xFF shl 24) or (200 + g shl 16) or (60 + g shl 8) or 30 + g else (0xFF shl 24) or (30 + g shl 16) or (90 + g shl 8) or 190 + g }
        MemphisGlass.print(film, n, n, 1.0); fun at(x: Int, y: Int) = film[y * n + x]
        assertEquals(0, at(20, 100) ushr 24); assertTrue(at(47, 100) ushr 24 > 200 && color(at(47, 100)).lab.x < .3, "line"); assertTrue(at(157, 100) ushr 24 > 200 && at(40, 100) ushr 24 < 30, "shadow")
        assertTrue(at(100, 50) ushr 24 in 100..160, "clear ${at(100, 50) ushr 24}"); assertTrue(color(at(100, 95)).let { it.r > it.b + .3 } && color(at(100, 145)).let { it.b > it.r + .3 })
        val inks = (80..115).flatMap { y -> (70..130).map { x -> at(x, y) } }.groupingBy { it }.eachCount(); assertTrue(inks.values.max() > 300, "${inks.size}")
    }
}
