package com.ziweiliu.xiaojiudan.core

import java.io.File
import kotlin.math.*
import kotlin.test.*

/** Pouring a drink is painting it. These hold the paint to the recipe and the glass to its cut, as iOS `PaintTests` does. */
class PaintTest {
    private val catalog = Fixture.catalog
    private val prints = generateSequence(File(System.getProperty("user.dir"))) { it.parentFile }
        .map { File(it, "Kit/Sources/Ink/Resources/Coast") }.first { it.isDirectory }
    private val cuts = PaintCut.load(File(prints, "pour.json").readText())

    private val rests = PaintRest.load(File(prints, "rest.json").readText())

    private fun drink(id: String) = assertNotNull(PaintDrink.of(catalog.recipe(id)!!, catalog, cuts.getValue(id), rests.getValue(id)))
    private fun motion(id: String) = PaintMotion(cells = 12) { true }.also { it.show(drink(id), PaintMotion.Entrance.Pencil) }
    private fun PaintMotion.run(seconds: Double) = run { repeat((seconds * 60).toInt()) { if (!step(1 / 60.0)) return@run } }

    @Test fun everyDrinkHasACutToFill() {
        for (recipe in catalog.recipes) {
            val drink = drink(recipe.id)
            val levels = (0..80).map { drink.level(it / 80.0) }
            assertTrue(levels.zipWithNext().all { (a, b) -> a >= b }, "${recipe.id} fills upwards")
            assertTrue(drink.cut.profile.any { it[1] > 1 } && drink.cut.top < drink.cut.foot, recipe.id)
            // A tumbler has a base as thick as its kind of glass and no more: the drink stands in it and never hangs above.
            val floor = drink.cut.profile.last(); val base = drink.cut.foot - floor[0] - floor[3] * floor[1]
            val kind = when (recipe.glass) { Glassware.highball, Glassware.collins -> 3.0..12.0; Glassware.rocks -> 2.0..18.0; Glassware.shot -> 8.0..18.0; else -> null }
            if (kind != null) assertTrue(base in kind, "${recipe.id} stands $base above the table")
            assertEquals(recipe.items.count { !it.optional }, drink.paints.size)
            assertEquals(1.0, drink.marks.last(), 1e-9)
            assertTrue(File(prints, "pour/${recipe.id}.webp").isFile, recipe.id)
        }
    }

    @Test fun paintGoesInByTheRecipe() {
        val drink = drink("negroni")
        assertEquals(listOf(0, 1, 2), listOf(0.0, .5, 1.0).map(drink::index))
        assertEquals(.5, drink.share(1, .5), .01)
        assertEquals(0.0, drink.share(2, .5))
        assertEquals(drink.paints.size, PaintDrink.positions(catalog.recipe("negroni")!!.items, drink).size)
    }

    @Test fun holdingPoursAndLettingGoWaits() {
        val stage = motion("negroni")
        stage.hold(); stage.run(4.0)
        assertNotNull(stage.pouring)
        stage.release(); stage.run(1.0)
        val half = stage.poured
        assertTrue(half > .2 && half < .8)
        assertNull(stage.pouring)
        stage.run(6.0)
        assertEquals(half, stage.poured)
        assertFalse(stage.step(1 / 60.0), "A glass left alone stops the clock")
        stage.hold(); stage.run(9.0)
        assertEquals(1.0, stage.poured)
        assertTrue(stage.isPractised)
        stage.release(); stage.run(8.0)
        assertFalse(stage.step(1 / 60.0))
        // Held again, a finished drink starts over.
        stage.hold(); stage.run(2.0)
        assertTrue(stage.poured > 0 && stage.poured < .4)
        stage.finish()
        assertEquals(1.0, stage.poured)
    }

    @Test fun turningBringsInAFinishedDrinkAndWaitsForItsPrint() {
        var ready = false
        val stage = PaintMotion(cells = 12) { it == "negroni" || ready }
        stage.show(drink("negroni"), PaintMotion.Entrance.Pencil)
        stage.turn(drink("bramble"), 1.0)
        assertTrue(stage.isTurning)
        stage.run(.8)
        assertEquals("negroni", stage.drink?.id)
        ready = true
        stage.run(8.0)
        assertEquals("bramble", stage.drink?.id)
        assertEquals(1.0, stage.poured)
        assertTrue(abs(stage.pose.x) < .001)
        assertFalse(stage.step(1 / 60.0))
    }

    @Test fun lateFramesNeverThrowTheGlassAway() {
        val stage = motion("negroni")
        stage.turn(drink("bramble"), 1.0)
        repeat(60) { stage.step(.1) }
        assertEquals("bramble", stage.drink?.id)
        assertEquals(0.0, stage.pose.x, .001)
        assertEquals(1.0, stage.poured)
    }

    @Test fun aStillGlassIsLevel() {
        val stage = motion("negroni")
        stage.lean(0.0, 1.0)
        repeat(10) { stage.lean(-.22, .97) }
        assertTrue(stage.leaning > .03)
        repeat(120) { stage.lean(-.22, .97) }
        assertEquals(0.0, stage.leaning)
    }

    @Test fun thePictureComesInAsTheGlassFills() {
        for (recipe in catalog.recipes) {
            val drink = drink(recipe.id)
            assertEquals(0.0, drink.finish(.1), recipe.id); assertEquals(1.0, drink.finish(1.0), recipe.id)
        }
    }

    @Test fun reducedMotionShowsTheFinishedDrinkAtOnce() {
        val stage = PaintMotion(cells = 12) { true }.also { it.still = true }
        stage.show(drink("negroni"), PaintMotion.Entrance.Pencil)
        assertEquals(1.0, stage.poured)
        stage.turn(drink("bramble"), 1.0)
        assertFalse(stage.isTurning)
        assertEquals("bramble", stage.drink?.id)
    }

    @Test fun theCardKeepsEveryDrinkAndFitsItsPage() {
        val drops = catalog.drinks.map { ColourDrop(it.id, it.look.colors, false) }
        val grid = ColourGrid.fit(drops.size + 1, 14f, 104f, 360f, 560f)
        val card = ColourDrop.arranged(drops, grid.columns)
        assertEquals(drops.toSet(), card.toSet()); assertEquals(drops.size, card.size)
        assertTrue(grid.rows * grid.cell <= 560.01f && grid.columns * grid.cell <= 360.01f)
        for (i in 0..drops.size) assertEquals(i, grid.index(grid.centerX(i), grid.centerY(i), drops.size + 1))
        assertNull(grid.index(-200f, 200f, drops.size))
        // Under the finger nothing moves; beside it the sheet has swollen.
        assertEquals(50f to 50f, ColourGrid.flat(50f, 50f, 50f, 50f, 1f, 20f))
        assertTrue(ColourGrid.flat(90f, 50f, 50f, 50f, 1f, 20f).first < 90f)
    }

    @Test fun aFilteredCardOpensOnlyLitDropsWithinReach() {
        val grid = ColourGrid(6, 5, 20f, 14f, 88f)
        val grey = List(26) { ColourDrop(it.toString(), listOf("#123456"), false) }
        fun pick(i: Int, drops: List<ColourDrop>) = grid.nearest(grid.centerX(i), grid.centerY(i), drops, true, 6f)
        assertTrue(grey.indices.all { pick(it, grey) == null })
        val lit = grey.mapIndexed { i, drop -> drop.copy(had = i == 9 || i == 11) }
        assertEquals(9, pick(9, lit))
        assertEquals(9, pick(8, lit))
        assertNull(pick(7, lit))
        assertNull(pick(12, lit))
        assertEquals(11, grid.nearest(grid.centerX(10) + 6, grid.centerY(10), lit, true, 6f))
        assertNull(grid.nearest(grid.centerX(10), grid.centerY(10) - 90, lit, true, 6f))
    }

    @Test fun theFullPrintFitsBesideEachFingerAndAwayFromTheControls() {
        for ((width, height) in listOf(350f to 670f, 291f to 290f, 600f to 146f)) {
            val grid = ColourGrid.fit(394, 14f, 75f, width, height)
            for (i in 0 until 394) {
                val fingerY = grid.centerY(i)
                val at = grid.focus(grid.centerX(i), fingerY, 1f)
                assertTrue(at.x - at.side / 2 >= 13.99f && at.x + at.side / 2 <= 14.01f + width)
                assertTrue(at.y - at.side / 2 >= 74.99f && at.y + at.side / 2 <= 75.01f + height)
                assertTrue(abs(fingerY - at.y) > at.side / 2)
            }
        }
    }

    @Test fun aNightPrintLosesItsPaperAndKeepsItsPaint() {
        val side = 210; val white = 0xFFFFFFFF.toInt()
        fun at(i: Int) = i % side to i / side
        val art = IntArray(side * side) { val (x, y) = at(it); if (x in 70..140 && y in 60..170) 0xFFC03018.toInt() else white }
        val cut = IntArray(side * side) { val (x, y) = at(it); if (x in 70..140 && y in 60..170) 0xFFFFFF00.toInt() else 0xFF000000.toInt() }
        val night = NightPrint.make("plain", side, side, art, cut, null, false)
        assertEquals(0, night[5 * side + 5] ushr 24)
        val middle = night[110 * side + 105]
        assertEquals(255, middle ushr 24)
        assertTrue((middle shr 16 and 255) > (middle and 255) * 4)
        for (p in night) { val a = p ushr 24; assertTrue((p shr 16 and 255) <= a && (p shr 8 and 255) <= a && (p and 255) <= a) }
    }
}
