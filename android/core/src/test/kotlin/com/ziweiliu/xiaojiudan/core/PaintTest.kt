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

    private class Counting : PaintSenses { var fills = 0; override fun filled() { fills++ } }

    @Test fun aGlassFilledByHandIsCountedOnceWithItsLastDrop() {
        val hand = Counting()
        val stage = PaintMotion(hand, cells = 12) { true }
        stage.show(drink("negroni"), PaintMotion.Entrance.Painted); stage.run(1.0)
        assertEquals(0, hand.fills, "It came full")
        stage.show(drink("mojito"), PaintMotion.Entrance.Waiting)
        assertEquals(0.0, stage.poured)
        stage.hold()
        var steps = 0
        while (hand.fills == 0 && steps++ < 1800) stage.step(1 / 60.0)
        assertEquals(1.0, stage.poured)
        assertTrue(stage.glass!!.gate < 1, "Nothing has to be watched to its end for the day to keep it")
        stage.release(); stage.run(8.0)
        assertEquals(1, hand.fills)
        // Drunk up and poured again it is another one.
        stage.hold(); stage.run(20.0); stage.release()
        assertEquals(2, hand.fills)
        stage.finish()
        assertEquals(3, hand.fills, "Chosen without holding")
    }

    @Test fun aGlassThatWaitsComesBackEmptyAlsoWhereNothingMoves() {
        for (still in listOf(false, true)) {
            val hand = Counting()
            val stage = PaintMotion(hand, cells = 12) { true }.also { it.still = still }
            stage.show(drink("negroni"), PaintMotion.Entrance.Waiting)
            assertEquals(0.0, stage.poured)
            stage.turn(drink("bramble"), 1.0); stage.run(6.0)
            assertEquals(1.0, stage.poured)
            stage.turn(drink("negroni"), -1.0, entrance = PaintMotion.Entrance.Waiting); stage.run(6.0)
            assertEquals("negroni", stage.drink?.id)
            assertEquals(0.0, stage.poured)
            assertEquals(0, hand.fills)
            stage.hold(); stage.run(20.0); stage.release()
            assertEquals(1, hand.fills)
        }
    }

    @Test fun aGlassInFlightIsCaughtAndTurnedRound() {
        fun leaving() = motion("negroni").also { it.turn(drink("bramble"), 1.0); while (it.pose.x > -.3) it.step(1 / 60.0) }
        val back = leaving()
        val x = back.pose.x
        assertTrue(back.grab() && !back.isTurning)
        back.run(.5)
        assertEquals(x, back.pose.x, 1e-9, "It waits in the hand")
        back.drag(.1)
        assertEquals(x + .1, back.pose.x, 1e-9)
        assertNull(back.endDrag(.1, 1.5))
        back.run(4.0)
        assertEquals("negroni", back.drink?.id); assertEquals(0.0, back.pose.x, .001); assertFalse(back.isTurning)

        val on = leaving()
        assertTrue(on.grab()); assertNull(on.endDrag())
        on.run(6.0)
        assertEquals("bramble", on.drink?.id, "Only touched, it goes on")

        val further = leaving()
        assertTrue(further.grab()); further.drag(-.3)
        assertEquals(1.0, further.endDrag(-.3, -2.0))
        further.turn(drink("mojito"), 1.0); further.run(6.0)
        assertEquals("mojito", further.drink?.id, "Thrown on, the next one is another")
    }

    @Test fun anArrivingGlassSettlesWhereItIsDrawn() {
        fun coming(at: Double) = motion("negroni").also { it.turn(drink("bramble"), 1.0); while (it.isTurning || it.pose.x > at) it.step(1 / 60.0) }
        // However far the finger goes, and at whatever speed: it is where the glass is that counts.
        for ((at, by, speed) in listOf(Triple(.8, -.75, 0.0), Triple(.6, -.6, -1.0), Triple(.6, -.3, 0.0), Triple(.5, -.6, 0.0), Triple(.5, 0.0, 0.0))) {
            val stage = coming(at)
            assertTrue(stage.grab()); stage.drag(by)
            assertNull(stage.endDrag(by, speed), "$at $by")
            stage.run(4.0)
            assertEquals("bramble", stage.drink?.id); assertEquals(0.0, stage.pose.x, .001)
            assertFalse(stage.grab(), "Nothing is in flight")
        }
        // Sent back out, it makes room for the one before; drawn right through, for the one after.
        val out = coming(.5)
        assertTrue(out.grab()); out.drag(.2)
        assertEquals(-1.0, out.endDrag(.2, 2.0))
        out.turn(drink("negroni"), -1.0); out.run(6.0)
        assertEquals("negroni", out.drink?.id)
        val through = coming(.3)
        assertTrue(through.grab()); through.drag(-.7)
        assertEquals(1.0, through.endDrag(-.7, -2.0))
    }

    @Test fun nothingIsSaidBetweenTheLastDropAndTheLastFruit() {
        val stage = motion("mojito")
        stage.hold(); var full = 0
        while (stage.glass!!.gate <= 0) {
            stage.step(1 / 60.0)
            val glass = stage.glass!!
            if (glass.poured >= 1) { full++; assertTrue(stage.isUnderWay || glass.isDressed) }
            else if (glass.poured > 0) assertTrue(stage.isUnderWay)
            assertTrue(full < 1000)
        }
        assertTrue(full > 1); assertFalse(stage.isUnderWay)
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
        for (i in 0..drops.size) assertEquals(i, grid.drop(grid.centerX(i), grid.centerY(i), drops.size + 1, 44f))
        assertNull(grid.drop(-200f, 200f, drops.size, 44f))
    }

    @Test fun aFilteredCardOpensOnlyLitDropsWithinReach() {
        val grid = ColourGrid(6, 5, 20f, 14f, 88f)
        fun pick(i: Int, vararg lit: Int) = grid.drop(grid.centerX(i), grid.centerY(i), 26, 6f) { it in lit }
        assertTrue((0 until 26).all { pick(it) == null })
        assertEquals(0, pick(1, 0, 25))
        assertNull(pick(16, 0, 25))
    }

    @Test fun cornersAreHeldPastTheEdgeAndOpenInsideTheCard() {
        for ((width, height) in listOf(350f to 670f, 291f to 290f, 600f to 146f)) {
            val grid = ColourGrid.fit(394, 14f, 75f, width, height)
            val right = grid.x + grid.columns * grid.cell; val bottom = grid.y + grid.rows * grid.cell
            assertEquals(grid.columns - 1, grid.drop(right + 30, grid.y - 20, 394, 44f, 24f))
            assertNull(grid.drop(right - 60, grid.y - 30, 394, 44f, 24f)); assertNull(grid.drop(right - 60, bottom + 30, 394, 44f, 24f))
            assertNotNull(grid.drop(right, bottom, 394, 44f))
            val radius = grid.cell * (1 + grid.swell(1f)) / 2
            for (i in 0 until 394) {
                val gaze = grid.gaze(grid.centerX(i), grid.centerY(i), i); val lens = grid.lens(gaze.first, gaze.second, 1f)
                assertTrue(lens.first >= grid.x + radius - .01f && lens.first <= right - radius + .01f)
                assertTrue(lens.second >= grid.y + radius - .01f && lens.second <= bottom - radius + .01f)
            }
        }
    }

    @Test fun aRollingFingertipKeepsWhatItHeld() {
        val aim = ColourAim()
        aim.move(7, 1000); assertEquals(7, aim.released(1020))
        aim.move(8, 2000); assertEquals(7, aim.released(2030)); assertEquals(8, aim.released(2200))
        aim.move(9, 2050); assertEquals(9, aim.released(2060))
        aim.move(null, 3000); assertNull(aim.released(3010))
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
