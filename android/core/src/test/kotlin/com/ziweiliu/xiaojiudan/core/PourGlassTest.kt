package com.ziweiliu.xiaojiudan.core

import java.io.File
import kotlin.math.*
import kotlin.test.*

/** A glass is filled in one order, by things that fall: ice, bottles, fruit, and then its picture. As iOS `PourGlassTests`. */
class PourGlassTest {
    private val catalog = Fixture.catalog
    private val prints = generateSequence(File(System.getProperty("user.dir"))) { it.parentFile }
        .map { File(it, "Kit/Sources/Ink/Resources/Coast") }.first { it.isDirectory }
    private val cuts = PaintCut.load(File(prints, "pour.json").readText())
    private val rests = PaintRest.load(File(prints, "rest.json").readText())
    private fun drink(id: String) = assertNotNull(PaintDrink.of(catalog.recipe(id)!!, catalog, cuts.getValue(id), rests.getValue(id)))
    private fun glass(id: String) = PourGlass(drink(id), cells = 12)

    /** Whether `done` came true before `most` seconds were up or the clock stopped. */
    private fun PourGlass.run(held: Boolean, most: Double, done: () -> Boolean = { false }): Boolean {
        for (frame in 0 until (most * 60).toInt()) {
            if (done()) return true
            // The page stops its clock at the first false, so nothing after it would be seen.
            if (!step(1 / 60.0, held, auto = false)) return done()
        }
        return done()
    }

    @Test fun everyPrintWasMeasured() {
        for (recipe in catalog.recipes) {
            val drink = drink(recipe.id); val rest = drink.rest
            assertTrue(rest.colours.size == 16 && rest.rim.size == 4 && rest.rim[2] > .03, recipe.id)
            assertTrue(rest.fruit.size <= PaintFrame.FRUIT && rest.fruit.all { it[0] < it[2] && it[1] < it[3] }, recipe.id)
            assertTrue(drink.hasIce == recipe.ice !in listOf(Ice.none, Ice.hot) && drink.ice.size <= PaintFrame.LUMPS, recipe.id)
            assertTrue(drink.washes.size <= PaintFrame.MARKS, recipe.id)
        }
    }

    @Test fun iceComesBeforeTheFirstBottleAndFruitAfterTheLast() {
        val glass = glass("negroni")
        assertTrue(glass.ice.none { it.isIn } && glass.wash == 0.0 && glass.fruit.none { it.isOn })
        glass.hold(null)
        assertTrue(glass.run(true, 1.0) { glass.isIcing })
        assertEquals(0.0, glass.poured)
        assertTrue(glass.run(true, 3.0) { glass.poured > 0 })
        assertTrue(glass.ice.all { it.isIn } && glass.gate == 0.0)
        assertTrue(glass.run(true, 12.0) { glass.poured >= 1 })
        assertTrue(glass.fruit.none { it.isOn } && glass.gate == 0.0)
        glass.release()
        assertTrue(glass.run(false, 8.0) { glass.gate >= 1 && glass.loose == 0.0 })
        assertTrue(glass.fruit.all { it.isOn && it.up == 0.0 })
        assertTrue(PourGlass.Cue.Chime in glass.drain())
    }

    @Test fun theLastDropsFallByThemselves() {
        val glass = glass("singapore_sling")
        glass.hold(null)
        assertTrue(glass.run(true, 12.0) { glass.poured > .98 })
        glass.release()
        assertTrue(glass.run(false, 6.0) { glass.gate >= 1 })
    }

    @Test fun aTapPutsTheIceInAndTheClockStops() {
        val glass = glass("gin_tonic")
        assertTrue(glass.tap())
        assertTrue(glass.run(false, 6.0) { glass.ice.all { it.isIn } && !glass.isIcing })
        assertEquals(0.0, glass.poured)
        glass.run(false, 6.0)
        assertFalse(glass.step(1 / 60.0, isDown = false, auto = false))
        // Straight up there is nothing to put in, and a drop shows that it pours.
        assertFalse(glass("adonis").tap())
    }

    @Test fun theIceOutlastsTheDrink() {
        val glass = glass("old_fashioned")
        glass.full(painted = true)
        assertFalse(glass.step(1 / 60.0, isDown = false, auto = false))
        glass.hold(null)
        assertTrue(glass.run(true, 3.0) { glass.poured == 0.0 })
        assertTrue(glass.ice.all { it.isIn })
        assertTrue(glass.run(true, 2.0) { glass.poured > 0 })
        assertTrue(glass.run(true, 12.0) { glass.poured >= 1 })
        // The finger is still down: the picture comes up under it all the same, and is not drunk again.
        assertTrue(glass.run(true, 10.0) { glass.gate >= 1 && glass.loose == 0.0 })
        glass.run(true, 3.0)
        assertTrue(glass.poured >= 1.0 && glass.loose == 0.0)
        assertTrue(glass.ice.all { abs(it.x - it.homeX) < .03 && abs(it.y - it.homeY) < .03 }, "Back where the picture has it")
    }

    @Test fun aStirredDrinkComesToRest() {
        val glass = glass("negroni")
        glass.full(painted = true)
        repeat(40) { k -> glass.stir(.5, glass.level + .06, if (k % 20 < 10) 1.2 else -1.2, 0.0); glass.step(1 / 60.0, isDown = false, auto = false) }
        assertTrue(glass.loose > 0 && glass.water.energy > 0)
        assertTrue(glass.run(false, 8.0) { glass.loose == 0.0 })
        glass.run(false, 3.0)
        assertFalse(glass.step(1 / 60.0, isDown = false, auto = false))
    }

    @Test fun withoutMotionNothingFalls() {
        val glass = glass("negroni")
        glass.isStill = true
        glass.hold(null)
        repeat(1200) {
            glass.step(1 / 60.0, isDown = true, auto = false)
            assertTrue(glass.ice.all { !it.isIn || it.x == it.homeX && it.y == it.homeY })
            assertTrue(glass.fruit.all { it.up == 0.0 })
        }
        assertTrue(glass.poured > 0)
    }

    /** Every drink of the book, to its end: lumps that land in one another must not throw each other out, however many come at once. */
    @Test fun everyDrinkIsPouredToTheEndAndKeepsItsIceInside() {
        val wrong = catalog.recipes.parallelStream().map { recipe ->
            val glass = PourGlass(drink(recipe.id), cells = 8); var seconds = 0.0; var stray = false
            glass.hold(null)
            while (seconds < 12 && glass.poured < 1) {
                glass.step(1 / 60.0, isDown = true, auto = false)
                seconds += 1 / 60.0
                for (lump in glass.ice) if (lump.isIn) {
                    val beside = hypot(lump.x - glass.middle(lump.y), lump.z) + lump.half - glass.halfWidth(lump.y)
                    // Not a number is not inside either.
                    if (!(beside < .03 && lump.y < 1)) stray = true
                }
            }
            val slow = seconds > 10.5
            glass.release()
            glass.run(false, 14.0)
            val open = glass.step(1 / 60.0, isDown = false, auto = false) || glass.gate < 1 || glass.loose > 0
            if (stray || slow || open || glass.water.ink.any { !it.isFinite() }) "${recipe.id} stray=$stray seconds=$seconds open=$open" else null
        }.toList().filterNotNull()
        assertEquals(emptyList(), wrong)
    }

    /** What the shader reads stays a number between 0 and 1, and its three axes stay an upright box. */
    @Test fun theFrameIsWhatTheGlassHolds() {
        val glass = PourGlass(drink("negroni"), cells = 58); val frame = PaintFrame()
        glass.hold(null)
        repeat(200) { glass.step(1 / 60.0, isDown = true, auto = false) }
        frame.set(glass, PaintMotion.Pose(), 1080.0, 2400.0, 100.0, 700.0, 900.0, 1080.0, 2300.0, 1.0)
        assertTrue(frame.a.all { it.isFinite() } && frame.ice.all { it.isFinite() })
        assertEquals(glass.ice.count { it.isIn }, frame.a[53].toInt())
        assertEquals(frame.wide * frame.tall * 4, frame.dyes.size)
        for (k in 0 until 3) assertEquals(1f, hypot(hypot(frame.ice[8 + k * 4], frame.ice[9 + k * 4]), frame.ice[10 + k * 4]), 1e-4f)
        assertEquals(0x3C00, PaintFrame.half(1f).toInt()); assertEquals(0x3800, PaintFrame.half(.5f).toInt()); assertEquals(0, PaintFrame.half(0f).toInt())
    }
}
