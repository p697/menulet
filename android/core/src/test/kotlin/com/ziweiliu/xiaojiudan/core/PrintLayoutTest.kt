package com.ziweiliu.xiaojiudan.core

import kotlin.math.abs
import kotlin.test.*

class PrintLayoutTest {
    private val catalog get() = Fixture.catalog
    private val planner = MenuLayoutPlanner(cut = { Fixture.cuts[it.id] })
    private val painted = listOf(MenuPosterStyle.dusk, MenuPosterStyle.swatch, MenuPosterStyle.light, MenuPosterStyle.group, MenuPosterStyle.window, MenuPosterStyle.shape, MenuPosterStyle.field, MenuPosterStyle.curtain, MenuPosterStyle.night, MenuPosterStyle.mobile, MenuPosterStyle.impasto, MenuPosterStyle.memphis, MenuPosterStyle.lily, MenuPosterStyle.dots, MenuPosterStyle.engraving)
    private fun menu(style: MenuPosterStyle, vararg ids: String) = ids.fold(DrinkMenu.create("海边的午后").copy(subtitle = "An afternoon by the sea").withPosterStyle(style)) { menu, id ->
        menu.adding(requireNotNull(catalog.recipe(id)) { id }, catalog)
    }

    @Test fun everyPrintOpensIntactAndKeepTheirLanguageAndOrder() {
        val source = catalog.drinks.take(16).fold(DrinkMenu.create("海边的午后")) { menu, recipe -> menu.adding(recipe, catalog) }
        assertEquals(17, PaintedStyles.ready.size)
        for (style in PaintedStyles.ready) for (size in listOf(1, 2, 3, 4, 5, 6, 7, 16)) for (long in listOf(false, true)) {
            val menu = source.withPosterStyle(style).copy(drinks = source.drinks.take(size)).let { if (long) it.copy(design = MenuDesign(longImage = true)) else it }
            val decoded = MenuDocument.decode(MenuDocument.create(menu).encode()).menu
            assertEquals(menu, decoded)
            val pages = planner.plan(decoded, catalog)
            assertEquals(menu.drinks.map { it.id }, pages.flatMap { it.entries.map { cell -> cell.entry.id } })
            pages.forEach { page ->
                assertEquals(style, page.template)
                assertTrue(page.entries.isNotEmpty())
                page.texts.forEach { assertTrue(it.bounds.bottom <= page.height && it.bounds.x + it.bounds.width / 2 in 0.0..page.width, "$style $size ${it.role} ${it.request.text} ${it.bounds}") }
                page.entries.forEach { cell ->
                    val shown = cell.texts.filter { it.role == "name" }.joinToString("") { it.request.text.replace("\n", "") }
                    // On a hanging a dot between two lines falls away, and what lies down in a column is set by itself.
                    if (style == MenuPosterStyle.curtain) assertEquals(cell.entry.name.filterNot { it in " ·・•" }.toList().sorted(), shown.filterNot { it in " \u3000·・•" }.toList().sorted())
                    else assertEquals(cell.entry.name, shown)
                }
                assertEquals(if (style in painted) (page.entries.size + style.pageCapacity - 1) / style.pageCapacity else 0, page.paintings.size)
            }
        }
    }

    /** A drink has one pigment, whatever stands beside it: the hue of what is in its glass, however pale (iOS `everyDrinkIsPaintedInItsOwnHue`). */
    @Test fun everyDrinkIsPaintedInItsOwnHue() {
        for (recipe in catalog.drinks) for (hex in recipe.look.colors) {
            val own = Pigment.of(hex); val voice = own.oklab
            // Under this a grey has no hue to speak of.
            if (voice.chroma <= .012) continue
            val paint = MenuPigments.pigment(own).oklab; val turn = abs((paint.hue - voice.hue + 540 + 360) % 360 - 180)
            assertTrue(turn < 15, "${recipe.id} $hex ${voice.hue} ${paint.hue}")
            if (voice.x > .8 && voice.chroma < .075) assertTrue(paint.chroma > voice.chroma, recipe.id)
        }
    }

    /** Heights of the approved iOS sheets, 440 wide. */
    @Test fun everyPaintingKeepsItsOwnHeight() {
        val expected = mapOf(MenuPosterStyle.dusk to 744.0, MenuPosterStyle.swatch to 744.0, MenuPosterStyle.light to 708.0, MenuPosterStyle.group to 625.0)
        for ((style, height) in expected) {
            val painting = planner.plan(menu(style, "negroni", "mojito"), catalog).single().paintings.single()
            assertEquals(height, painting.height)
            assertEquals(style == MenuPosterStyle.light, painting.top > 60)
        }
    }

    @Test fun dinnerGlassesLeaveRoomForTheirRimsAndNames() {
        val cells = planner.plan(menu(MenuPosterStyle.group, "negroni", "espresso_martini", "ramos_gin_fizz", "old_fashioned"), catalog).single().entries
        assertEquals(listOf("后排", "前排"), cells.flatMap { it.texts }.filter { it.role == "rowName" }.map { it.request.text })
        fun feet(cell: MenuEntryLayout) = cell.illustration.y + cell.illustration.height * Fixture.cuts.getValue(cell.entry.recipe.id).foot / 100
        assertTrue(cells.take(2).maxOf(::feet) + 180 < cells.takeLast(2).minOf(::feet))
        assertTrue(cells.minOf { it.texts.first().bounds.y } - cells.maxOf(::feet) >= 50.0)
    }

    @Test fun namesLieInTheLightOfTheirOwnGlass() {
        val cells = planner.plan(menu(MenuPosterStyle.light, "spritz", "mojito", "tequila_sunrise", "gin_tonic", "daiquiri"), catalog).single().entries
        for (cell in cells) {
            val name = cell.texts.first(); val cut = Fixture.cuts.getValue(cell.entry.recipe.id)
            assertTrue(name.rotation < 0)
            val foot = cell.illustration.y + cell.illustration.height * cut.foot / 100
            assertTrue(name.bounds.y > foot, cell.entry.name)
            assertTrue(name.bounds.x + name.bounds.width / 2 > cell.illustration.x + cell.illustration.width * cut.cx / 100)
        }
    }

    @Test fun askedForDetailsStandBelowThePaintingInFull() {
        val source = DrinkMenu.create("今晚").adding(catalog.drinks.first(), catalog)
        val copy = "朋友自带的一瓶。".repeat(25)
        val menu = source.copy(showsMeasures = true, showsDescriptions = true,
            design = MenuDesign(text = mapOf(source.drinks.single().id to MenuDesign.Copy(note = copy))))
        for (style in PaintedStyles.ready) {
            val page = planner.plan(menu.withPosterStyle(style), catalog).single()
            val note = page.texts.single { it.role == "note" }
            assertEquals(copy, note.request.text)
            assertTrue(note.bounds.y > page.contentBounds.bottom)
            assertTrue(page.texts.any { it.role == "composition" })
            assertEquals(1, page.entries.size)
        }
    }

    @Test fun aNameTooLongForThePaintingIsAlsoPrintedInFull() {
        val source = menu(MenuPosterStyle.light, "negroni", "mojito")
        val long = "一直坐到海风把杯子吹凉的那一杯"
        val menu = source.copy(design = MenuDesign(text = mapOf(source.drinks.first().id to MenuDesign.Copy(name = long))))
        for (style in painted) {
            val page = planner.plan(menu.withPosterStyle(style), catalog).single()
            assertEquals(long, page.texts.single { it.role == "drink" }.request.text)
        }
    }

    @Test fun aSubtitleThatNearlyFitsStaysOnOneLine() {
        val measure = object : MenuTextMeasure {
            override fun height(request: MenuTextRequest) = MenuTextMeasure.approximate.height(request)
            override fun preferredWidth(request: MenuTextRequest) = request.text.length * request.fontSize * .5
        }
        val menu = menu(MenuPosterStyle.dusk, "negroni").copy(subtitle = "The night we stayed until the lights came on")
        val echo = MenuLayoutPlanner(measure).plan(menu, catalog).single().texts.single { it.role == "subtitle" }
        assertTrue(echo.request.fontSize < 18.0)
        assertTrue(echo.request.text.length * echo.request.fontSize * .5 <= echo.request.width)
    }

    @Test fun theSamePaperIsMixedOnEveryDevice() {
        val dice = PigmentDice(20_261_226)
        val first = List(5) { dice.next() }
        assertTrue(first.all { it in 0.0..1.0 } && first.toSet().size == 5)
        assertEquals(first, PigmentDice(20_261_226).let { again -> List(5) { again.next() } })
        // Lightness, and which way a colour leans, survive the round trip.
        for (hex in listOf("#FAF6EB", "#C1272D", "#2AA5A0", "#3B241A")) {
            val color = Pigment.of(hex); val back = color.lab.pigment()
            assertTrue(abs(color.relativeLuminance - back.relativeLuminance) < .03, "$hex $back")
            assertEquals(color.r > color.b, back.r > back.b, hex)
        }
    }

    /** With no paint to read, a name still gets the ink its band asks for; with paint, the band is thinned until it reads. */
    @Test fun namesAreReadOffThePaintItself() {
        val order = planner.plan(menu(MenuPosterStyle.dusk, "negroni", "gin_tonic", "espresso_martini"), catalog).single().paintings.single().order
        val plan = MenuPigments.plan(order); val job = plan.job as PrintJob.Dusk
        class Flat(val light: Double) : PrintProof { override fun light(area: MenuRect, paper: Pigment) = Triple(light, light, light) }
        val (_, blind) = job.settle<Flat> { null }
        assertEquals(3, blind.size)
        assertTrue(blind.toSet().size == 2)
        var proofs = 0
        val (values, inks) = job.settle { proofs++; Flat(.9) }
        assertTrue(inks.zip(blind).any { (seen, _) -> seen == MenuPigments.ink })
        assertEquals(294, values.size)
        assertTrue(proofs <= 11)
    }

    /** The ink on the paint is read off the paper it lies on: a blackboard under its own pale ground, kraft as it is. */
    @Test fun namesAreReadAgainstThePaperUnderThePaint() {
        val menu = menu(MenuPosterStyle.dusk, "negroni", "gin_tonic")
        fun order(paper: MenuPaper) = planner.plan(menu.copy(paper = paper.name), catalog).single().paintings.single().order
        for ((paper, under) in mapOf(MenuPaper.ivory to "#FAF6EB", MenuPaper.kraft to "#E3CDA2", MenuPaper.chalkboard to "#F3ECDC")) {
            val seen = mutableSetOf<Pigment>()
            val proof = object : PrintProof { override fun light(area: MenuRect, paper: Pigment) = Triple(.9, .9, .9).also { seen += paper } }
            (MenuPigments.plan(order(paper)).job as PrintJob.Dusk).settle { proof }
            assertEquals(setOf(Pigment.of(under)), seen)
        }
        assertEquals(Pigment.of("#F3ECDC"), order(MenuPaper.chalkboard).ground)
        assertNull(order(MenuPaper.kraft).ground)
    }

    /** Two menus share a sheet only when everything the paint depends on is the same. */
    @Test fun aSheetIsKeptUnderEverythingItIsPaintedFrom() {
        for (style in painted) {
            val menu = menu(style, "negroni", "gin_tonic")
            fun order(menu: DrinkMenu) = planner.plan(menu, catalog).single().paintings.single().order
            val base = order(menu)
            assertEquals(base, order(menu.copy(id = "another")))
            val own = style == MenuPosterStyle.dusk || style == MenuPosterStyle.swatch
            for (paper in listOf(MenuPaper.kraft, MenuPaper.chalkboard)) assertEquals(own, base != order(menu.copy(paper = paper.name)), "$style $paper")
            val drink = base.drinks.first()
            for (other in listOf(drink.copy(plate = null), drink.copy(ice = Ice.crushed), drink.copy(glass = Glassware.flute)))
                assertNotEquals(base, base.copy(drinks = listOf(other) + base.drinks.drop(1)))
        }
    }

    @Test fun onlyTheEdgeAStyleReallyPaintsMakesANewSheet() {
        val near = PrintEdge.onPaper(beside = .012); val far = PrintEdge.onPaper(beside = .8)
        assertEquals(PrintEdge.page, far.of(MenuPosterStyle.light))
        assertEquals(near.of(MenuPosterStyle.group), far.of(MenuPosterStyle.group))
        assertEquals(near.of(MenuPosterStyle.dusk), far.of(MenuPosterStyle.dusk))
        assertEquals(0.0, PrintEdge.onPaper(beside = .001).of(MenuPosterStyle.dusk).sides)
        // A drop runs on over the paper beside the page, and only stops where that ends.
        assertEquals(PrintEdge(spare = .05), near.of(MenuPosterStyle.swatch))
        assertEquals(PrintEdge(sides = .024, spare = .35), far.of(MenuPosterStyle.swatch))
    }

    @Test fun aTapFindsTheNameThenTheGlassInFront() {
        val page = planner.plan(menu(MenuPosterStyle.group, "negroni", "espresso_martini", "ramos_gin_fizz", "old_fashioned"), catalog).single()
        for (cell in page.entries) {
            val name = cell.texts.first { it.role == "name" }.bounds
            assertEquals(cell.entry.id, page.drinkAt(name.x + name.width / 2, name.y + name.height / 2)?.entry?.id)
        }
        val front = page.entries.last(); val glass = front.illustration
        assertEquals(front.entry.id, page.drinkAt(glass.x + glass.width / 2, glass.y + glass.height * .7)?.entry?.id)
        assertNull(page.drinkAt(-20.0, 5.0))
    }

    /** Type runs from the reading side by itself; only boxes are mirrored by hand. */
    @Test fun rightToLeftPagesStartOnTheRight() {
        val words = L10n("ar", emptyMap())
        for (style in PaintedStyles.ready) {
            val texts = planner.plan(menu(style, "negroni", "mojito"), catalog, words).single().texts
            // A plate is lettered down its middle, and so are the evening and the pond.
            assertEquals(setOf(if (style in setOf(MenuPosterStyle.window, MenuPosterStyle.night, MenuPosterStyle.lily, MenuPosterStyle.engraving)) MenuAlignment.center else MenuAlignment.leading), texts.filter { it.role in setOf("title", "subtitle") }.map { it.request.alignment }.toSet(), "$style")
        }
        val dusk = planner.plan(menu(MenuPosterStyle.dusk, "negroni", "mojito"), catalog, words).single()
        assertTrue(dusk.entries.flatMap { it.texts }.all { it.request.alignment == MenuAlignment.leading })
        assertTrue(MenuPigments.plan(dusk.paintings.single().order).marks.all { it.x > .5 })
    }

    /** 剪影 left the deck when 几何 came. A menu saved in it still opens in it, and keeps its name. */
    @Test fun aRetiredPaintingIsStillPrinted() {
        assertFalse(MenuPosterStyle.cut in PaintedStyles.deck || MenuPosterStyle.cut in PaintedStyles.choices)
        assertEquals(PaintedStyles.deck, MenuPosterStyle.paintings.filter { it in PaintedStyles.deck })
        val old = menu(MenuPosterStyle.cut, "negroni")
        assertEquals(MenuPosterStyle.cut, planner.plan(old, catalog).single().template)
        assertEquals("cut", MenuDocument.decode(MenuDocument.create(old).encode()).menu.posterStyle)
    }

    @Test fun aDrinkKeepsItsColourWhereverItStands() {
        fun light(vararg ids: String) = (MenuPigments.plan(planner.plan(menu(MenuPosterStyle.window, *ids), catalog).single().paintings.single().order).job as PrintJob.Window)
            .glows.drop(7).zip(ids).toMap().entries.associate { it.value to it.key.color }
        assertEquals(light("gin_tonic", "negroni", "daiquiri").getValue("gin_tonic"), light("daiquiri", "negroni", "gin_tonic").getValue("gin_tonic"))
    }

    /** Titles are set before the glass is cut: a longer one makes a taller page, and never smaller drinks. */
    @Test fun aLongTitleGrowsThePageAndNotIntoTheDrinks() {
        for (style in listOf(MenuPosterStyle.window, MenuPosterStyle.shape, MenuPosterStyle.night, MenuPosterStyle.impasto, MenuPosterStyle.memphis, MenuPosterStyle.dots, MenuPosterStyle.engraving)) {
            val short = planner.plan(menu(style, "negroni", "mojito"), catalog).single()
            val long = planner.plan(menu(style, "negroni", "mojito").copy(title = "从傍晚一直坐到海风把所有杯子都吹凉的那个漫长的夏天".repeat(2)), catalog).single()
            val bare = planner.plan(menu(style, "negroni", "mojito").let { it.copy(design = MenuDesign(showsTitle = false)) }, catalog).single()
            assertTrue(long.height > short.height, "$style")
            for (page in listOf(short, long, bare)) {
                val foot = page.texts.filter { it.role in setOf("title", "subtitle") }.maxOfOrNull { it.bounds.bottom } ?: 0.0
                val cups = page.paintings.single().order.let { order -> (MenuPigments.plan(order).job as? PrintJob.Standing)?.cups?.map { it.y * page.width } }
                    ?: page.entries.map { it.illustration.y + it.illustration.height * .1 }
                assertTrue(cups.min() > foot - 4, "$style $foot $cups")
            }
        }
    }

    /** A title at the foot does the same from below. */
    @Test fun aLongTitleAtTheFootGrowsThePage() {
        for (style in listOf(MenuPosterStyle.field, MenuPosterStyle.curtain, MenuPosterStyle.mobile, MenuPosterStyle.lily)) {
            fun page(title: String) = planner.plan(menu(style, "negroni", "mojito").copy(title = title), catalog).single()
            val short = page("海边的午后"); val long = page("从傍晚一直坐到海风把所有杯子都吹凉的那个漫长的夏天".repeat(2))
            fun cups(page: MenuPageLayout) = (MenuPigments.plan(page.paintings.single().order).job as PrintJob.Standing).cups
            assertTrue(long.height > short.height, "$style"); assertTrue(cups(long)[0].height > cups(short)[0].height * .97, "$style")
            for (page in listOf(short, long)) assertTrue(page.texts.first { it.role == "title" }.bounds.y > cups(page).maxOf { it.bottom } * page.width, "$style")
        }
    }

    /** Nine kinds of glass, garnish and an unpainted recipe: nothing leaves its place, and every name has room. */
    @Test fun picturesStandInsideTheirPage() {
        for (glass in Glassware.entries) for (count in 1..6) {
            val drinks = List(count) { i -> val recipe = catalog.drinks[(glass.ordinal * 7 + i * 5) % catalog.drinks.size]
                PrintDrink.of(MenuEntry("$i", recipe, recipe.name, null, null, "", "", false, null), Fixture.cuts[recipe.id]).let { if (i == 0) it.copy(plate = null, cut = null, glass = glass) else it } }
            for (style in listOf(MenuPosterStyle.window, MenuPosterStyle.shape, MenuPosterStyle.field, MenuPosterStyle.curtain, MenuPosterStyle.night, MenuPosterStyle.mobile, MenuPosterStyle.impasto, MenuPosterStyle.memphis, MenuPosterStyle.lily, MenuPosterStyle.dots, MenuPosterStyle.engraving)) for (mirrored in listOf(false, true)) {
                val foot = style in setOf(MenuPosterStyle.mobile, MenuPosterStyle.lily); val order = PrintOrder(style, drinks, 587 / 440.0, mirrored = mirrored, head = (if (foot) 9 else 98) / 440.0, tail = (if (!foot) 0 else if (style == MenuPosterStyle.lily) 112 else 62) / 440.0); val plan = MenuPigments.plan(order)
                assertEquals((0 until count).toList(), plan.marks.map { it.drink }.sorted())
                plan.marks.forEach { assertTrue(it.x - it.width / 2 > -.001 && it.x + it.width / 2 < 1.001 && it.y + it.height / 2 < order.height, "$style $glass $count") }
                (plan.job as? PrintJob.Standing)?.cups?.forEach { assertTrue(it.x > 0 && it.right < 1 && it.y > order.head && it.height > .1, "$glass $count $it") }
                (plan.job as? PrintJob.Shapes)?.tiles?.let { tiles ->
                    assertEquals(minOf(count, 6), tiles.map { it.ground }.toSet().size, "$glass $count")
                    tiles.forEach { assertTrue(it.foot - it.cup.tall * plan.job.size > it.box.y, "$glass $count") }
                }
            }
        }
    }
}
