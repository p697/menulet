package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class BarTrialTest {
    @Test fun paperLessonsStartEmptyAndOnlyAwardTheGuidedDrink() {
        for (id in listOf("negroni", "tequila_sunrise", "gin_tonic")) {
            val trial = assertNotNull(book.trial(assertNotNull(catalog.recipe(id))))
            val opening = trial.start(guided = true)
            assertEquals(0.0, opening.cup.ml)
            assertFalse(opening.cup.iced)
            assertEquals("ice", assertNotNull(trial.guide).check(opening.cup).recommended?.key)
            assertFalse(trial.earned(opening))
            val ready = opening.copy(cup = trial.prepared)
            assertTrue(trial.earned(ready))
            assertFalse(trial.earned(ready.copy(guided = false)))
        }
    }

    private val catalog = Fixture.catalog
    private val book = BarCollection(catalog, programs)
    private companion object {
        val programs by lazy { PreparationProgram.load(Fixture.resource("mixing-programs.json")) }
    }

    @Test fun theGlassOfARecipeSurvivesTheCounter() {
        for ((glass, ice) in listOf(Glassware.hurricane to Ice.crushed, Glassware.snifter to Ice.none, Glassware.teacup to Ice.hot, Glassware.coupe to Ice.none)) {
            val recipe = assertNotNull(catalog.recipe("negroni")).copy(id = "personal_glass", glass = glass, ice = ice)
            val trial = assertNotNull(book.trial(recipe))
            assertEquals(glass to ice, trial.served(trial.prepared))
            val other = if (trial.prepared.glass == BarGlass.highball) BarGlass.rocks else BarGlass.highball
            assertEquals(other.glass, trial.served(trial.prepared.copy(glass = other)).first)
        }
    }

    @Test fun homeCreationsRememberHowManyLiquidsWereInTheGlassAtMixTime() {
        fun BarCup.add(id: String, ml: Double) = assertNotNull(pour(id, ml))
        val tea = BarCup().add("jasmine_tea", 60.0).stir().add("soda_water", 60.0)
        val gin = BarCup(BarGlass.highball, Ice.cubes).add("gin", 30.0).add("tonic_water", 75.0).stir()
        val orange = BarCup(BarGlass.highball, Ice.cubes).add("tequila", 45.0).add("orange_juice", 90.0)
            .stir().add("grenadine", 15.0)
        val coffee = assertNotNull(BarCup().add("espresso", 30.0).add("coffee_liqueur", 30.0).shake(catalog))
            .add("simple_syrup", 15.0)
        for (cup in listOf(gin, tea, orange, coffee)) {
            val saved = assertNotNull(cup.recipe("personal_test", "After dark", catalog, L10n()))
            val copy = Catalog.json.decodeFromString<Recipe>(Catalog.json.encodeToString(Recipe.serializer(), saved))
            assertEquals(if (cup.shaken) CoastMix("shake", 2) else CoastMix("stir", cup.stirredThrough), copy.coastMix)
            val plan = assertNotNull(book.trial(copy))
            assertNotNull(plan.guide)
            assertTrue(plan.unchanged(cup))
            assertEquals(cup.layer, plan.prepared.layer)
            assertEquals(cup.stirredThrough, plan.prepared.stirredThrough)
            assertEquals(cup.shakenThrough, plan.prepared.shakenThrough)
            val draft = RecipeEditorDraft.from(copy, catalog, L10n()).copy(name = "Still after dark")
            assertEquals(copy.coastMix, draft.preview(catalog, L10n()).coastMix)
            assertNull(draft.copy(steps = "A different way").preview(catalog, L10n()).coastMix)
            assertNull(draft.copy(items = draft.items.reversed()).preview(catalog, L10n()).coastMix)
            assertNull(draft.copy(method = Method.blend).preview(catalog, L10n()).coastMix)
            val snapshot = FollowSnapshots.capture(copy, catalog)
            val newMeasures = copy.items.map { it.copy(amount = it.amount.copy(value = 5.0)) }
            assertEquals(copy.coastMix, snapshot.withItems(newMeasures, catalog).recipe.coastMix)
            assertNull(snapshot.withItems(copy.items.dropLast(1), catalog).recipe.coastMix)
        }
        val version = assertNotNull(tea.recipe("personal_tea", "Rain", catalog, L10n()))
        val guide = assertNotNull(book.trial(version)?.guide)
        assertEquals(listOf("jasmine_tea", "stir", "soda_water"), guide.steps.map { it.key })
        for (early in listOf(tea.copy(stirredThrough = 0), tea.stir())) {
            val check = guide.check(early)
            assertEquals("soda_water", check.setAside)
            val lifted = assertNotNull(check.withoutBlocker(early))
            assertTrue(guide.check(lifted.stir().add("soda_water", 60.0)).ready)
        }
        // The pre-metadata fallback for a Method.stir recipe mixes once all pours are in.
        assertEquals(Method.stir, version.method)
        for (bad in listOf(null, CoastMix("stir", 13), CoastMix("shake", 2), CoastMix("unexpected", 1))) {
            val plan = assertNotNull(book.trial(version.copy(coastMix = bad)))
            assertEquals(2, plan.prepared.stirredThrough)
            assertFalse(plan.prepared.shaken)
            val built = assertNotNull(book.trial(version.copy(method = Method.build, coastMix = bad)))
            assertEquals(0, built.prepared.stirredThrough)
        }
    }

    @Test fun aRimIsNotAnObstacleToPressingSugarAndCreamCanBelongInsideTheShaker() {
        for (rim in BarCup.rims) {
            val lined = assertNotNull(BarCup(BarGlass.rocks).decorate(rim))
            val wet = assertNotNull(lined.sweeten(BarSugar.Cube)?.pour("angostura_bitters", 1.6))
            val finished = assertNotNull(wet.press()?.pour("gin", 45.0)?.stir())
            val recipe = assertNotNull(finished.recipe("personal_rim", "Sundowner", catalog, L10n()))
            val plan = assertNotNull(book.trial(recipe))
            assertTrue(plan.unchanged(finished))
            assertNotNull(plan.guide)
            assertEquals("muddle", plan.guide.check(wet).recommended?.key)
        }
        val plan = assertNotNull(book.trial(assertNotNull(catalog.recipe("ramos_gin_fizz"))))
        val instructions = assertNotNull(plan.guide)
        assertFalse(instructions.requiresLayer == true)
        assertTrue(instructions.steps.indexOfFirst { it.key == "cream" } < instructions.steps.indexOfFirst { it.key == "shake" })
    }

    @Test fun everyGuidedTrialIsCompletableWithoutChangingGuestProgress() {
        var count = 0
        var complete = 0
        var authored = 0
        for (recipe in catalog.recipes) {
            val trial = book.trial(recipe)
            if (trial == null) {
                println("No trial: ${recipe.id}")
                continue
            }
            val film = assertNotNull(programs[recipe.id])
            assertTrue(film.matchesArtwork(recipe), recipe.id)
            val expected = (film.garnishes ?: recipe.garnish).filter { it in BarCup.decorations }.take(BarCup.MAX_GARNISH)
            assertEquals(expected.toSet(), trial.prepared.garnish.toSet(), recipe.id)
            if (expected.toSet() != recipe.garnish.filter { it in BarCup.decorations }.toSet()) authored++
            assertTrue(trial.prepared.fits(), recipe.id)
            assertEquals(trial.prepared, trial.start(false).cup)
            val goal = trial.guide
            if (goal == null) {
                println("No guide: ${recipe.id}")
                continue
            }
            count++
            if (!trial.partial) complete++
            var round = trial.start(true)
            assertFalse(round.cup.hasLiquid)
            for ((i, step) in goal.steps.withIndex()) {
                val cup = round.cup
                assertEquals(step, goal.check(cup).next, "${recipe.id} step $i")
                val next = when (step.key) {
                    "mintLeaves" -> cup.addMint(trial.prepared.mintLeaves)
                    "sugarCube", "sugarSpoon" -> cup.sweeten(step.sugar)
                    "muddle" -> cup.press()
                    "ice" -> cup.ice(goal.ice)
                    "shake" -> cup.shake(catalog)
                    "stir" -> cup.stir()
                    else -> if (step.isPour) {
                        val item = assertNotNull(catalog[step.key])
                        cup.pour(step.key, round.target(item, goal))
                    } else step.garnish?.let { cup.decorate(it) }
                }
                round = round.copy(cup = assertNotNull(next))
            }
            assertTrue(goal.check(round.cup).ready, recipe.id)
            assertEquals(trial.prepared.doses, round.cup.doses, recipe.id)
            assertEquals(0, round.awards(goal))
            assertTrue(trial.earned(round), recipe.id)
            assertTrue(trial.unchanged(round.cup), recipe.id)
            assertFalse(trial.earned(trial.start(false)), recipe.id)
        }
        println("Bar trial coverage: $count/${catalog.recipes.size}, $complete with all tools, $authored with extra film garnish")
        assertEquals(catalog.recipes.size, count)
        assertTrue(complete >= 280)
    }

    @Test fun signedFilmGarnishOnlyAppliesToAnUneditedCatalogRecipe() {
        val source = assertNotNull(catalog.recipe("black_manhattan"))
        val program = assertNotNull(programs[source.id])
        assertTrue(source.garnish.isEmpty())
        assertEquals(listOf(Garnish.cherry), book.trial(source)?.prepared?.garnish)
        val stale = BarCollection(catalog, mapOf(source.id to program.copy(signature = "stale")))
        assertEquals(source.garnish, stale.trial(source)?.prepared?.garnish)
        val copy = source.copy(id = "personal_sunday", sourceRecipeID = source.id)
        assertEquals(source.garnish, book.trial(copy)?.prepared?.garnish)
        val first = source.items.first()
        val changed = source.copy(items = listOf(first.copy(amount = first.amount.copy(value = 42.0))) + source.items.drop(1))
        assertEquals(PreparationProgram.signature(source), PreparationProgram.signature(changed))
        assertEquals(source.garnish, book.trial(changed)?.prepared?.garnish)
        assertEquals(source.garnish, book.trial(source.copy(versionWasAdjusted = true))?.prepared?.garnish)
    }

    @Test fun practiceLeavesSideDrinksOutOfTheMainGlassAndPreservesTheFullRecipe() {
        for ((id, drink) in mapOf("pickleback" to "pickle_brine", "porn_star_martini" to "champagne", "porn_star_martini_iba" to "champagne")) {
            val source = assertNotNull(catalog.recipe(id))
            val trial = assertNotNull(book.trial(source))
            assertTrue(trial.hasSidecar && trial.partial, id)
            assertFalse(trial.prepared.has(drink), id)
            assertTrue(assertNotNull(trial.guide).steps.none { it.key == drink })
            assertTrue(trial.recipe.items.any { it.ingredient == drink })
            assertSame(source, trial.recipe)
        }
        val reference = assertNotNull(catalog.recipe("pickleback"))
        val personal = assertNotNull(book.trial(reference.copy(id = "personal_brine", sourceRecipeID = reference.id)))
        assertFalse(personal.hasSidecar)
        assertTrue(personal.prepared.has("pickle_brine"))
    }

    @Test fun blueCuracaoTintsPaleJuiceAndRespectsTheRatio() {
        fun tint(id: String): List<Int> {
            val cup = assertNotNull(book.trial(assertNotNull(catalog.recipe(id)))).prepared
            val rgb = BarPigment.of(cup, catalog).top
            return listOf(rgb shr 16 and 255, rgb shr 8 and 255, rgb and 255)
        }
        val (red, green, blue) = tint("blue_hawaiian")
        assertTrue(red < green && green < blue, "$red $green $blue")
        val (r, g, b) = tint("blue_hawaii")
        assertTrue(r < b && b <= g, "$r $g $b")
    }

    @Test fun largeBeersKeepTheirProportionsAndLeavesAreNotGarnishes() {
        fun sketch(id: String) = assertNotNull(book.trial(assertNotNull(catalog.recipe(id))))
        assertTrue(sketch("michelada").half)
        assertEquals(250.0, sketch("michelada").prepared.amount("beer"))
        assertTrue(sketch("boilermaker").half)
        assertEquals(15.0, sketch("boilermaker").prepared.amount("bourbon"))
        val mojito = sketch("mojito")
        val guide = assertNotNull(mojito.guide)
        assertEquals(listOf("mintLeaves", "muddle", "ice"), guide.steps.take(3).map { it.key })
        val dry = assertNotNull(guide.opening().addMint())
        assertEquals(0.0, dry.ml)
        assertTrue(assertNotNull(dry.press()).pressed)
        assertNull(dry.ice(Ice.crushed)?.press())
        assertEquals(listOf(Garnish.limeWheel, Garnish.mint), mojito.prepared.garnish)
        assertTrue(mojito.prepared.pressed)
        assertTrue(guide.check(mojito.prepared).ready)
        assertEquals(listOf(Garnish.candiedGinger), sketch("mosquito").prepared.garnish)
        assertEquals(listOf(Garnish.pineapple, Garnish.cherry), sketch("blue_hawaiian").prepared.garnish)
    }

    @Test fun whitePaperDoesNotWashOutAFluteOfSparklingTea() {
        for (item in listOf("jasmine_tea", "green_tea", "chamomile")) {
            val cup = BarCup(glass = BarGlass.flute, doses = listOf(Dose(item, 60.0), Dose("soda_water", 60.0)))
            val top = BarPigment.of(cup, catalog).top
            val yellow = (top shr 8 and 255) - (top and 255)
            assertTrue(yellow > 42, "$item ${top.toString(16)}")
        }
    }

    @Test fun wetSugarPrecedesIceAndGarnishesAndRinsesStayOutOfTheLiquid() {
        fun sketch(id: String) = assertNotNull(book.trial(assertNotNull(catalog.recipe(id))))
        val classic = sketch("old_fashioned")
        val guide = assertNotNull(classic.guide)
        assertEquals(listOf("sugarCube", "angostura_bitters", "muddle", "ice", "bourbon", "stir"), guide.steps.take(6).map { it.key })
        assertEquals(46.6, classic.prepared.ml, .001)
        assertEquals(BarSugar.Cube, classic.prepared.sugar)
        assertEquals(1.6, classic.prepared.amount("angostura_bitters"), .001)
        assertFalse(classic.partial)
        assertNull(guide.opening().ice(Ice.bigCube)?.sweeten(BarSugar.Cube))
        val cube = assertNotNull(guide.opening().sweeten(BarSugar.Cube))
        assertEquals(0.0, cube.ml)
        assertNull(cube.press())
        val damp = assertNotNull(cube.pour("angostura_bitters", 1.6))
        assertEquals(0.0, BarPigment.of(damp, catalog).fill)
        assertTrue(BarPigment.of(classic.prepared, catalog).fill > 0.0)
        assertTrue(assertNotNull(cube.pour("angostura_bitters", .8)?.press()).pressed)
        assertNull(cube.changeGlass(BarGlass.martini))
        val drink = sketch("champagne_cocktail")
        assertFalse(drink.prepared.pressed)
        assertNull(drink.prepared.press())
        assertNull(drink.prepared.sweeten(BarSugar.Spoon))
        assertTrue(assertNotNull(drink.guide).steps.none { it.key == "muddle" })
        for (id in listOf("sazerac", "sazerac_iba", "remember_the_maine")) {
            val omitted = sketch(id)
            assertTrue(omitted.partial && omitted.hasRinse, id)
            val film = assertNotNull(programs[id])
            val rinse = film.operations.first { it.kind == PreparationProgram.Kind.rinse }
            val wash = omitted.recipe.items[assertNotNull(rinse.ingredient)].ingredient
            assertFalse(omitted.prepared.has(wash), id)
        }
        for ((id, expected) in mapOf("mojito_sugar" to BarSugar.TwoSpoons, "mint_julep" to BarSugar.Spoon)) {
            val trial = sketch(id)
            val press = assertNotNull(trial.guide).steps.map { it.key }
            assertEquals(listOf("mintLeaves", "sugarSpoon", if (id == "mint_julep") "water" else "lime_juice", "muddle", "ice"), press.take(5))
            assertEquals(expected, trial.prepared.sugar)
            assertTrue(trial.prepared.mint && trial.prepared.pressed)
            assertTrue(trial.prepared.stirredThrough > 0)
        }
        for (id in listOf("old_fashioned", "champagne_cocktail", "mojito_sugar", "mint_julep")) {
            val cup = sketch(id).prepared
            val draft = assertNotNull(cup.recipe("personal_sugar", "Sugar", catalog, L10n()), id)
            val line = draft.items.first { it.ingredient == "sugar" }
            assertEquals(cup.sugar, BarSugar.of(line), id)
            if (cup.has("angostura_bitters")) {
                assertEquals(Amount(2.0, AmountUnit.dash), draft.items.first { it.ingredient == "angostura_bitters" }.amount)
            }
            assertEquals(cup.sugar, book.trial(draft)?.prepared?.sugar)
        }
    }

    @Test fun allBlockedLayersLateAdditionsAndEarlyIceCanBeRepairedWithoutChangingOtherPours() {
        var layers = 0
        var gas = 0
        var earlyIce = 0
        val sunrise = assertNotNull(book.trial(assertNotNull(catalog.recipe("tequila_sunrise"))))
        assertEquals(listOf("ice", "tequila", "orange_juice", "stir", "grenadine", "orangeSlice"),
            sunrise.guide?.steps?.map { it.key })
        val noScore = assertNotNull(book.trial(sunrise.recipe.copy(versionWasAdjusted = true)))
        assertFalse(assertNotNull(noScore.guide).steps.any { it.key == "stir" })
        fun recover(trial: BarTrial, damaged: BarCup) {
            val guide = assertNotNull(trial.guide)
            val id = trial.recipe.id
            var cup = damaged
            assertNotNull(guide.check(cup).setAside, id)
            repeat(guide.steps.size * 2 + 1) {
                val check = guide.check(cup)
                if (check.ready) {
                    assertTrue(trial.earned(trial.start(true).copy(cup = cup)), id)
                    return
                }
                assertTrue(check.completed < guide.steps.size, id)
                val aside = check.setAside
                if (aside != null) {
                    assertNull(check.recommended, id)
                    val fixed = assertNotNull(check.withoutBlocker(cup), id)
                    assertEquals(cup.doses.filterNot { it.id == aside }, fixed.doses, id)
                    assertEquals(cup.garnish, fixed.garnish, id)
                    assertEquals(if (aside == "ice") Ice.none else cup.ice, fixed.ice, id)
                    cup = fixed
                } else {
                    val step = assertNotNull(check.recommended, id)
                    cup = assertNotNull(when (step.key) {
                        "muddle" -> cup.press()
                        "ice" -> cup.ice(guide.ice)
                        "stir" -> cup.stir()
                        "shake" -> cup.shake(catalog)
                        else -> if (step.isPour) cup.pour(step.key, step.ml) else fail("$id: unexpected $step")
                    }, id)
                }
            }
            fail("$id: could not recover")
        }
        for (source in catalog.recipes) {
            val trial = assertNotNull(book.trial(source))
            val guide = assertNotNull(trial.guide)
            val cup = trial.prepared
            if (guide.requiresLayer == true) {
                layers++
                recover(trial, cup.stir())
                if (cup.stirredThrough > 0) recover(trial, cup.copy(stirredThrough = 0))
            }
            if (cup.shaken && cup.doses.any { BarCup.fizzy(it.id, catalog) }) {
                gas++
                recover(trial, cup.copy(shakenThrough = 0))
            }
            if (cup.iced && cup.pressed) {
                earlyIce++
                recover(trial, cup.copy(pressed = false))
            }
        }
        println("Blocked trial checks: $layers layers, $gas sparkling after shake, $earlyIce ice before muddling")
        assertTrue(layers > 0 && gas > 0 && earlyIce > 0)
    }

    @Test fun customSugarCanBeWettedWithWaterOrTeaBeforePressing() {
        for (wet in listOf("water", "jasmine_tea")) {
            val base = assertNotNull(BarCup(BarGlass.rocks).sweeten(BarSugar.Spoon))
            val pressed = assertNotNull(base.pour(wet, 20.0)?.press())
            val cup = assertNotNull(pressed.pour("white_rum", 40.0))
            val recipe = assertNotNull(cup.recipe("personal_wet", "Tea", catalog, L10n()))
            val next = assertNotNull(book.trial(recipe))
            assertEquals(listOf("sugarSpoon", wet, "muddle", "white_rum"), next.guide?.steps?.map { it.key })
            assertTrue(next.prepared.pressed)
        }
    }

    @Test fun illustratedCollectionRecommendsUnseenRelatedFamiliesAndRespectsZeroProof() {
        assertEquals(catalog.recipes.map { it.cocktailID }.distinct().size, book.count)
        val source = assertNotNull(catalog.recipe("negroni"))
        val next = assertNotNull(book.after(source, emptySet(), onlyZero = false))
        assertTrue(source.items.any { pour -> next.items.any { it.ingredient == pour.ingredient } })
        assertNotEquals(source.cocktailID, next.cocktailID)
        val other = book.after(source, setOf(next.cocktailID), onlyZero = false)
        assertNotEquals(next.cocktailID, other?.cocktailID)
        for (zero in catalog.recipes.filter { it.isNonAlcoholic }) {
            val variant = book.after(zero, emptySet(), onlyZero = false) ?: continue
            assertTrue(variant.isNonAlcoholic)
            assertTrue(variant.items.none { !it.optional && catalog.containsAlcohol(it.ingredient) })
        }
    }

    @Test fun trialRecognitionKeepsModifiedRecipesAndExcludesPersonalCopies() {
        val source = assertNotNull(catalog.recipe("negroni"))
        val trial = assertNotNull(book.trial(source))
        assertTrue(trial.unchanged(trial.prepared))
        assertFalse(trial.unchanged(assertNotNull(trial.prepared.set("gin", 22.0))))
        assertFalse(trial.unchanged(assertNotNull(trial.prepared.changeGlass(BarGlass.highball))))
        val custom = assertNotNull(book.trial(source.copy(id = "personal_001")))
        assertFalse(custom.earned(custom.start(true).copy(cup = custom.prepared)))
    }

    @Test fun ramosFoamFollowsSodaAndNeverAppearsWithoutAeration() {
        val trial = assertNotNull(book.trial(assertNotNull(catalog.recipe("ramos_gin_fizz"))))
        val cup = trial.prepared
        assertTrue(cup.shaken)
        val still = assertNotNull(cup.set("soda_water", 0.0))
        val half = assertNotNull(still.pour("soda_water", 15.0))
        assertEquals(0.0, BarPigment.of(still, catalog).crown)
        assertTrue(BarPigment.of(half, catalog).crown in .1..0.9)
        assertEquals(1.0, BarPigment.of(cup, catalog).crown)
        assertEquals(0.0, BarPigment.of(cup.stir(), catalog).crown)
        assertEquals(16.0, BarPigment.of(cup, catalog).look().foamRise)
        val dry = BarCup(doses = listOf(Dose("egg_white", 15.0), Dose("cream", 25.0), Dose("lemon_juice", 10.0)))
        val atMinimum = assertNotNull(dry.shake(catalog)?.pour("soda_water", 30.0))
        assertEquals(1.0, BarPigment.of(atMinimum, catalog).crown)
        assertEquals(0.0, BarPigment.of(assertNotNull(atMinimum.set("lemon_juice", 9.0)), catalog).crown)
        assertEquals(0.0, BarPigment.of(assertNotNull(atMinimum.ice(Ice.cubes)), catalog).crown)
        assertEquals(0.0, BarPigment.of(assertNotNull(atMinimum.changeGlass(BarGlass.collins)), catalog).crown)
    }

    @Test fun openingIceComesBackWithTheRequestedGlassWhenThereIsRoom() {
        val goal = BarOrder("flower", 0, "花影", BarGlass.highball, Ice.cubes, "", "",
            start = BarStep("pea_tea", 90.0), steps = listOf(BarStep("lemon_juice", 15.0)))
        val base = assertNotNull(goal.opening().pour("lemon_juice", 15.0))
        val wrong = assertNotNull(base.changeGlass(BarGlass.martini, goal))
        assertEquals(Ice.none, wrong.ice)
        assertEquals(BarIssue.Glass, goal.check(wrong).issue)
        assertEquals(base, wrong.changeGlass(goal.glass, goal))
        val noStart = goal.copy(start = null)
        assertEquals(Ice.none, wrong.changeGlass(goal.glass, noStart)?.ice)
        val heavy = assertNotNull(BarCup(BarGlass.wine).pour("pea_tea", 270.0))
        val restored = assertNotNull(heavy.changeGlass(goal.glass, goal))
        assertEquals(270.0, restored.ml)
        assertEquals(Ice.none, restored.ice)
        assertNull(heavy.changeGlass(BarGlass.shot, goal))
        assertEquals(goal.start, goal.check(BarCup(goal.glass, goal.ice)).next)
        assertEquals(90.0, goal.measure("pea_tea"))
    }

    @Test fun trialsCannotShowReadyWithUnrequestedIceOrGarnish() {
        val trial = assertNotNull(book.trial(assertNotNull(catalog.recipe("ramos_gin_fizz"))))
        val guide = assertNotNull(trial.guide)
        val cup = trial.prepared
        assertTrue(guide.check(cup).ready)
        val iced = assertNotNull(cup.ice(Ice.cubes))
        assertEquals(BarIssue.Ice, guide.check(iced).issue)
        val dressed = assertNotNull(cup.decorate(Garnish.cherry))
        assertEquals("cherry", guide.check(dressed).extraDecoration)
        assertEquals("mintLeaves", guide.check(assertNotNull(cup.addMint())).extraDecoration)
        assertFalse(guide.check(dressed).ready)
        assertFalse(trial.earned(trial.start(true).copy(cup = dressed)))
        assertTrue(guide.check(assertNotNull(dressed.decorate(Garnish.cherry))).ready)
    }

    @Test fun repeatedDosesAreCombinedSaltComesFirstAndFizzNeverGoesInAShaker() {
        fun item(name: String, ml: Double) = RecipeItem(name, Amount(ml, AmountUnit.ml))
        val sour = assertNotNull(catalog.recipe("daiquiri"))
        val recipe = sour.copy(
            items = listOf(item("soda_water", 60.0), item("gin", 15.0), item("lime_juice", 15.0), item("gin", 30.0)),
            garnish = listOf(Garnish.saltRim, Garnish.limeWheel),
        )
        val trial = assertNotNull(book.trial(recipe))
        val guide = assertNotNull(trial.guide)
        assertEquals(listOf("saltRim", "gin", "lime_juice", "shake", "soda_water", "limeWheel"), guide.steps.map { it.key })
        assertEquals(45.0, trial.prepared.amount("gin"))
        assertTrue(guide.check(trial.prepared).ready)
        assertEquals(2, trial.prepared.shakenThrough)
        assertNull(trial.prepared.shake(catalog))
        assertEquals(0, trial.start(true).awards(guide))
    }

    @Test fun garnishSlotsReplaceInPlaceAndSmallMeasuresAreNeverSkipped() {
        var cup = BarCup()
        for (item in listOf(Garnish.saltRim, Garnish.lemonWedge, Garnish.olive,
            Garnish.sugarRim, Garnish.limeWedge, Garnish.onion)) cup = assertNotNull(cup.decorate(item))
        assertEquals(listOf(Garnish.sugarRim, Garnish.limeWedge, Garnish.onion), cup.garnish)
        assertNull(cup.decorate(Garnish.cherry))
        val shot = BarOrder("test", 0, "test", BarGlass.shot, Ice.none, "", "",
            steps = listOf(BarStep("angostura_bitters", .8)))
        assertFalse(shot.check(shot.opening()).ready)
        assertTrue(shot.check(assertNotNull(shot.opening().pour("angostura_bitters", .8))).ready)
    }
}
