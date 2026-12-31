@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.ProductAnalytics
import com.ziweiliu.xiaojiudan.ProductEvent

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material3.*
import androidx.activity.compose.LocalActivity
import androidx.compose.runtime.*
import androidx.core.view.WindowCompat
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.ui.ink.HandRule
import com.ziweiliu.xiaojiudan.ui.ink.InkColors
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.ink.LocalInkType
import com.ziweiliu.xiaojiudan.ui.ink.paper
import com.ziweiliu.xiaojiudan.ui.ink.paperFade
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalConfiguration
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import java.util.Locale
import java.util.UUID
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.ui.art.resolveMixingPlan
import com.ziweiliu.xiaojiudan.ui.coast.CoastImage
import com.ziweiliu.xiaojiudan.ui.coast.BarScreen
import com.ziweiliu.xiaojiudan.ui.coast.AlbumScreen
import com.ziweiliu.xiaojiudan.ui.coast.BarMode
import com.ziweiliu.xiaojiudan.ui.coast.PersonalBook
import com.ziweiliu.xiaojiudan.ui.coast.HouseOrders
import com.ziweiliu.xiaojiudan.ui.party.EveningRoute
import com.ziweiliu.xiaojiudan.ui.shelf.ShelfRoute
import com.ziweiliu.xiaojiudan.ui.today.TodayRoute
import com.ziweiliu.xiaojiudan.ui.wall.MonthRoute
import com.ziweiliu.xiaojiudan.ui.wall.WallRoute
import com.ziweiliu.xiaojiudan.ui.wall.YearRoute

@Composable fun MenuletApp(model: MenuletViewModel, initialRoute: String?, incomingVersion: Long = 0L) {
    val content by model.content.collectAsStateWithLifecycle()
    val bundle = content.bundle
    val state = content.state
    if (bundle == null || state == null) {
        MenuletTheme("system") { Surface(Modifier.fillMaxSize()) {
            Column(Modifier.fillMaxSize().padding(32.dp), verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally) {
                if (content.error == null) {
                    val type = LocalInkType.current
                    val ink = LocalInk.current
                    CoastImage("obj2.webp", Modifier.size(118.dp))
                    Text("Menulet", style = type.numeral(46f), color = ink.ink)
                    HandRule(Modifier.padding(top = 12.dp).width(164.dp), seed = 3)
                    HandRule(Modifier.padding(top = 3.dp).width(164.dp), seed = 5)
                } else { Text(content.error.orEmpty()); Button(onClick = model::reload) { Text("Retry / 重试") } }
            }
        } }
        return
    }
    val context = LocalContext.current
    val nativeLanguage by com.ziweiliu.xiaojiudan.platform.LanguageController.language.collectAsStateWithLifecycle()
    val configuration = LocalConfiguration.current
    val chosenLanguage = nativeLanguage ?: state.settings.language
    val systemLanguages = remember(configuration) { com.ziweiliu.xiaojiudan.platform.LanguageController.systemLanguageTags(context) }
    val language = if (chosenLanguage == "system") L10n.resolve(systemLanguages) else chosenLanguage
    val ounces = state.settings.volumeUnit == "oz" || (state.settings.volumeUnit == "auto" && Locale.forLanguageTag(systemLanguages.firstOrNull().orEmpty()).country == "US")
    val words = remember(language, bundle, ounces) { L10n(language, bundle.translations, ounces) }
    val tags = remember(bundle) { JournalTags(bundle.translations.values) }
    CompositionLocalProvider(LocalWords provides words, LocalJournalTags provides tags,
        LocalLayoutDirection provides if (words.isRTL) LayoutDirection.Rtl else LayoutDirection.Ltr) {
        MenuletTheme(state.settings.theme) {
            var tab by rememberSaveable { mutableStateOf("menu") }
            var route by rememberSaveable { mutableStateOf("") }
            var recipeOrigin by rememberSaveable { mutableStateOf("") }
            var coastEntry by rememberSaveable { mutableStateOf<String?>(null) }
            var coastOrigin by rememberSaveable { mutableStateOf("") }
            var coastMode by rememberSaveable { mutableStateOf<BarMode?>(null) }
            var volumeOrigin by rememberSaveable { mutableStateOf("") }
            var journalOrigin by rememberSaveable { mutableStateOf("") }
            fun enterBar(id: String? = null, mode: BarMode? = null) {
                coastMode = mode
                coastEntry = id
                if (route != "recipe" || recipeOrigin != "coast") coastOrigin = route
                route = "coast"
            }
            fun switchTab(id: String) {
                if (id == "coast") enterBar()
                else tab = id
            }
            var selectedRecipe by rememberSaveable { mutableStateOf("") }
            var shelf by rememberSaveable { mutableStateOf(MenuShelf.TONIGHT) }
            var shelfOrigin by rememberSaveable { mutableStateOf("colours") }
            fun openShelf(id: String, origin: String = "colours") { shelf = id; shelfOrigin = origin; tab = "shelf"; route = "" }
            val snapshots = rememberNavigationSnapshots()
            var selectedServings by rememberSaveable { mutableIntStateOf(1) }
            var handledRouteVersion by rememberSaveable { mutableLongStateOf(Long.MIN_VALUE) }
            var selectedMenu by rememberSaveable { mutableStateOf("") }
            var selectedJournal by rememberSaveable { mutableStateOf<String?>(null) }
            val tabState = rememberSaveableStateHolder()
            val workflowState = rememberSaveableStateHolder()
            fun openVolume() {
                // An intentional new visit always opens the creations page, never the last private note.
                workflowState.removeState("volume")
                volumeOrigin = route
                route = "volume"
            }
            fun showJournal(entry: JournalEntry) {
                journalOrigin = route
                selectedJournal = entry.id
                route = "journalDetail"
            }
            var menuOrigin by rememberSaveable { mutableStateOf("") }
            var guestOrigin by rememberSaveable { mutableStateOf("") }
            var workflowID by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var preparationID by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var logSession by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var logOrigin by rememberSaveable { mutableStateOf("") }
            var logAllowsChoice by rememberSaveable { mutableStateOf(false) }
            var demoOrigin by rememberSaveable { mutableStateOf("recipe") }
            var workflowOrigin by rememberSaveable { mutableStateOf("recipe") }
            var shareOrigin by rememberSaveable { mutableStateOf("recipe") }
            var shareOriginal by rememberSaveable { mutableStateOf<String?>(null) }
            var shareJournalID by rememberSaveable { mutableStateOf<String?>(null) }
            var partyOrigin by rememberSaveable { mutableStateOf("menuEditor") }
            var batchSession by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var partySession by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var partySeedID by rememberSaveable { mutableStateOf<String?>(null) }
            var partyServings by rememberSaveable { mutableStateOf<Int?>(null) }
            var selectedMonth by rememberSaveable { mutableIntStateOf(0) }
            var monthOrigin by rememberSaveable { mutableStateOf("wall") }
            /** The round of the evening being made, ticked off when its last step is done. */
            var servingRound by rememberSaveable { mutableStateOf<String?>(null) }
            var pendingMenuID by rememberSaveable { mutableStateOf<String?>(null) }
            if (!snapshots.ready || snapshots.error) {
                Surface(Modifier.fillMaxSize()) {
                    Column(Modifier.fillMaxSize().padding(32.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                        if (!snapshots.ready) CircularProgressIndicator() else {
                            Text(tr("无法读取数据"), style = MaterialTheme.typography.headlineMedium)
                            Button(onClick = snapshots::retry) { Text(tr("重试")) }
                            TextButton(onClick = { snapshots.discard(); route = ""; selectedRecipe = ""; recipeOrigin = "" }) { Text(tr("返回")) }
                        }
                    }
                }
                return@MenuletTheme
            }
            val personal = remember(state.personalRecipes) {
                state.personalRecipes.mapNotNull { runCatching { StorageJson.format.decodeFromJsonElement(Recipe.serializer(), it.recipe) }.getOrNull() }
            }
            val catalogResult = remember(bundle, personal, state.customIngredients) {
                runCatching { bundle.catalog.withUserContent(projectCustomIngredients(state.customIngredients, bundle.catalog), personal) }
            }
            if (catalogResult.isFailure) {
                Surface(Modifier.fillMaxSize()) {
                    Column(Modifier.fillMaxSize().padding(32.dp), verticalArrangement = Arrangement.Center) {
                        Text(tr("无法读取数据"), style = MaterialTheme.typography.headlineMedium)
                        Text(tr("材料关系无效，原始数据仍保存在本机。"), Modifier.padding(vertical = 16.dp))
                        Button(onClick = model::reload) { Text(tr("重试")) }
                    }
                }
                return@MenuletTheme
            }
            val catalog = catalogResult.getOrThrow()
            fun findRecipe(id: String) = personal.firstOrNull { it.id == id } ?: catalog.recipe(id)
            val snapshot = snapshots["history"]
            val recipe = snapshot?.recipe ?: findRecipe(selectedRecipe)
            val journalEntry = state.journal.firstOrNull { it.id == selectedJournal }
            val readingCatalog = remember(snapshot, catalog) { snapshot?.catalog(catalog) ?: catalog }
            val planningCatalog = remember(snapshot, catalog) { snapshot?.let { catalog.withUserContent(it.ingredients, listOf(it.recipe)) } ?: catalog }
            fun openRecipe(id: String) { recipeOrigin = if (route == "recipe") recipeOrigin else route; snapshots["history"] = null; selectedRecipe = id; selectedServings = 1; route = "recipe" }
            fun openJournal(entry: JournalEntry) {
                recipeOrigin = "journalDetail"
                snapshots["history"] = entry.recipeSnapshot?.let { runCatching { StorageJson.format.decodeFromJsonElement(RecipeSnapshot.serializer(), it) }.getOrNull() }
                selectedServings = entry.recipeSnapshot?.let { runCatching { StorageJson.format.decodeFromJsonElement(RecipeSnapshot.serializer(), it).servings }.getOrDefault(1) } ?: 1
                selectedRecipe = entry.recipe.orEmpty()
                route = "recipe"
            }
            fun openMenu(id: String) {
                workflowState.removeState("house-orders")
                selectedMenu = id
                menuOrigin = ""
                guestOrigin = ""
                route = if (state.drinkMenus.firstOrNull { menuId(it) == id }?.let(::menuRecipes).isNullOrEmpty()) "menuEditor" else "guest"
            }
            /** The shelf opens a menu's poster; guests' order survives a trip back to the same menu, as on iOS. */
            fun openPoster(id: String) {
                selectedMenu = id
                menuOrigin = ""
                route = "menuEditor"
            }
            fun orderMenu(id: String, origin: String) {
                if (selectedMenu != id) workflowState.removeState("house-orders")
                selectedMenu = id
                guestOrigin = origin
                route = "guest"
            }
            fun showMenuRecipe(saved: RecipeSnapshot) {
                recipeOrigin = route
                snapshots["history"] = saved
                selectedRecipe = saved.recipe.id
                selectedServings = saved.servings
                route = "recipe"
            }
            fun prepare(value: RecipeSnapshot, origin: String = "recipe") {
                workflowOrigin = origin
                workflowState.removeState("follow-$workflowID"); workflowState.removeState("prepare-$preparationID")
                workflowID = UUID.randomUUID().toString(); preparationID = UUID.randomUUID().toString()
                snapshots["follow"] = value; snapshots["beforeTasting"] = null
                selectedRecipe = value.recipe.id; selectedServings = value.servings; route = "prepare"
            }
            fun canDemonstrate(value: RecipeSnapshot) = resolveMixingPlan(value.recipe, bundle.catalog, bundle.programs, bundle.translations) != null
            fun demonstration(value: RecipeSnapshot) { snapshots["demo"] = value; demoOrigin = route; route = "demo" }
            fun prepareChosen(value: Recipe, count: Int) {
                if (route == "party" && partyOrigin == "menuEditor") recipeOrigin = "party"
                snapshots["history"] = null
                prepare(captureFollowSnapshot(value, planningCatalog, state, count), route)
            }
            fun share(value: RecipeSnapshot? = null, entry: JournalEntry? = null, original: String? = null) {
                shareOriginal = original
                snapshots["share"] = value; shareJournalID = entry?.id; shareOrigin = route; route = "share"
            }
            fun log(value: RecipeSnapshot?, origin: String, allowsChoice: Boolean, before: RecipeSnapshot? = null) {
                snapshots["log"] = value; snapshots["beforeTasting"] = before
                logSession = UUID.randomUUID().toString(); logOrigin = origin; logAllowsChoice = allowsChoice; route = "log"
            }
            fun openMonth(id: Int, origin: String) { selectedMonth = id; monthOrigin = origin; route = "month" }
            val saves by model.saves.collectAsStateWithLifecycle()
            LaunchedEffect(pendingMenuID, saves, state.drinkMenus) {
                val id = pendingMenuID ?: return@LaunchedEffect
                val key = "cabinet-menu-$id"
                if (saves[key] == SaveStatus.SAVED) {
                    val fresh = state.drinkMenus.firstOrNull { menuId(it) == id } ?: return@LaunchedEffect
                    model.consumeSave(key)
                    pendingMenuID = null
                    if (menuRecipes(fresh).isEmpty()) openMenu(id) else {
                        tabState.removeState("drinkMenus")
                        tab = "drinkMenus"
                        openPoster(id)
                    }
                }
                else if (saves[key] == null) pendingMenuID = null
            }
            LaunchedEffect(incomingVersion) {
                if (handledRouteVersion != incomingVersion) initialRoute?.let(AppRoute::parse)?.let { target ->
                    snapshots["history"] = null; recipeOrigin = ""
                    when (target) {
                        is AppRoute.Tab -> { tab = if (target.id == "search") "menu" else target.id; route = if (target.id == "search") "search" else ""; if (tab == "menu" && target.collection.isNotEmpty()) openShelf(if (target.collection == "almost") MenuShelf.TONIGHT else target.collection, "menu") }
                        is AppRoute.Drink -> {
                            selectedRecipe = target.id; selectedServings = 1; route = "recipe"
                            if (target.follow) findRecipe(selectedRecipe)?.let { prepare(captureFollowSnapshot(it, catalog, state)) }
                        }
                    }
                }
                handledRouteVersion = incomingVersion
            }
            LaunchedEffect(state.settings.defaultMenusSeeded) {
                if (!state.settings.defaultMenusSeeded) model.change {
                    update { current ->
                        if (current.settings.defaultMenusSeeded) current else current.copy(
                            drinkMenus = current.drinkMenus + defaultMenus(catalog).filter { fresh ->
                                current.drinkMenus.none { menuId(it) == menuId(fresh) } && menuId(fresh) !in current.deletedDefaultMenuIDs
                            }, settings = current.settings.copy(defaultMenusSeeded = true))
                    }
                }
            }
            BackHandler(route.isNotEmpty() && route != "volume") { route = when (route) {
                "menuEditor" -> menuOrigin
                "coast" -> coastOrigin
                "journalDetail" -> journalOrigin
                "recipe" -> recipeOrigin
                "follow", "prepare" -> workflowOrigin
                "batch" -> "recipe"
                "demo" -> demoOrigin
                "share" -> shareOrigin
                "log" -> logOrigin
                "editRecipe" -> if (recipe == null) "" else "recipe"
                "party" -> partyOrigin
                "editJournal" -> "journalDetail"
                "privacy", "licenses", "plus" -> "settings"
                "month" -> monthOrigin
                "year", "evening" -> "wall"
                else -> ""
            } }
            // The utilities behind the colour sheet return to it. The primary pages return home.
            fun leaveChapter() { tab = when (tab) { "colours", "drinkMenus" -> "menu"; "shelf" -> shelfOrigin; else -> "colours" } }
            BackHandler(route.isEmpty() && tab != "menu") { leaveChapter() }
            val snackbar = remember { SnackbarHostState() }
            val message by model.message.collectAsStateWithLifecycle()
            LaunchedEffect(message) { message?.let { snackbar.showSnackbar(words.tr(it)); model.consumeMessage() } }
            if (!state.settings.onboardingCompleted) {
                WelcomeScreen(catalog, busy = saves["welcome"] == SaveStatus.SAVING) { add ->
                    model.save("welcome") {
                        update { it.copy(settings = it.settings.copy(onboardingCompleted = true)) }
                        ProductAnalytics.capture(ProductEvent.ONBOARDING)
                    }
                    if (add) { tab = "cabinet"; route = "ingredients" }
                }
            } else {
                val ink = LocalInk.current
                val menu = rememberHomeMenu(catalog, state)
                // The counter keeps its cream paper by night, so its sheet and the marks on it run under the system bars too.
                val counter = route == "coast"
                // A menu lies on more of its own paper, tabs and all, unless it was printed for the other half of the day.
                var menuPaper by remember { mutableStateOf<DrinkMenu.Paper?>(null) }
                val leaf = menuPaper?.colors?.takeIf { route.isEmpty() && tab == "drinkMenus" && it.night == ink.night } ?: ink
                val window = LocalActivity.current?.window
                SideEffect { if (window != null) WindowCompat.getInsetsController(window, window.decorView).apply {
                    isAppearanceLightStatusBars = counter || !ink.night; isAppearanceLightNavigationBars = counter || !ink.night
                } }
                Scaffold(
                    modifier = Modifier.fillMaxSize().paper(if (counter) InkColors.day else leaf), snackbarHost = { SnackbarHost(snackbar) }, containerColor = Color.Transparent,
                    bottomBar = {
                        if (route.isEmpty() && tab in studioTabs) CompositionLocalProvider(LocalInk provides leaf) { StudioTabs(tab, ::switchTab) }
                        else if (route.isEmpty() && tab in chapters) ChapterReturn(::leaveChapter)
                    }
                ) { padding ->
                    // A painted sheet runs under the system bars, and its page keeps clear of them by itself.
                    val painted = route == "recipe" && recipe != null || route.isEmpty() && (tab == "menu" || tab == "colours")
                    Box(Modifier.fillMaxSize().then(if (painted) Modifier else Modifier.padding(padding))) {
                        when (route) {
                            "album" -> workflowState.SaveableStateProvider("album") {
                                AlbumScreen(bundle.catalog, state, onBack = { route = "" },
                                    onRecipe = ::openRecipe, onVolume = ::openVolume)
                            }
                            "volume" -> workflowState.SaveableStateProvider("volume") {
                                PersonalBook(catalog, bundle, state, model.repository::photoFile,
                                    onBack = { route = volumeOrigin }, onRecipe = ::openRecipe, onJournal = ::showJournal,
                                    onMix = { enterBar(mode = BarMode.Free) }, onTry = { enterBar(it) },
                                    onWrite = { log(null, "volume", true) },
                                    onLetter = { enterBar(it.id, BarMode.Letter) })
                            }
                            "coast" -> BarScreen(catalog, bundle, state, model, coastEntry, coastMode, onEntryHandled = { coastEntry = null; coastMode = null },
                                onBack = { route = coastOrigin }, onRecipe = { id ->
                                    // Saving from a recipe trial replaces that recipe, without a detail → bar → detail loop.
                                    if (coastOrigin == "recipe") coastOrigin = recipeOrigin.takeIf { it == "album" || it == "volume" }.orEmpty()
                                    openRecipe(id)
                                }, onShareCard = { made, original -> share(made, original = original) })
                            "search" -> tabState.SaveableStateProvider("search") {
                                SearchScreen(catalog, state, personal, ::openRecipe, onBack = { route = "" })
                            }
                            "recipe" -> if (recipe == null) Column { PageBar(tr("配方"), { route = "" }); EmptyMessage(tr("找不到这份配方"), tr("配方可能已被删除。")) } else recipe.let { RecipeDetail(it, readingCatalog, state, model, padding,
                                onBack = { route = recipeOrigin }, onMix = if (snapshot == null) { { enterBar(it.id) } } else null, onFollow = { count -> prepare(snapshot?.copy(servings = count) ?: captureFollowSnapshot(it, catalog, state, count)) },
                                onLog = { count -> selectedServings = count; log(snapshot?.copy(servings = count) ?: captureFollowSnapshot(it, catalog, state, count), "recipe", false) },
                                onEdit = { route = "editRecipe" }, onRecipe = ::openRecipe, initialServings = selectedServings, onBatch = { count -> selectedServings = count; workflowState.removeState("batch-$batchSession"); batchSession = UUID.randomUUID().toString(); route = "batch" },
                                onDemonstration = if (resolveMixingPlan(it, bundle.catalog, bundle.programs, bundle.translations) != null) { { demonstration(snapshot ?: captureFollowSnapshot(it, catalog, state)) } } else null, historical = snapshot, availableCatalog = catalog, onShare = { count -> selectedServings = count; share(snapshot?.copy(servings = count) ?: captureFollowSnapshot(it, catalog, state, count)) }) }
                            "prepare" -> snapshots["follow"]?.let { making -> workflowState.SaveableStateProvider("prepare-$preparationID") {
                                PreparationScreen(making, state, catalog, model, program = bundle.programs[making.recipe.id], onBack = { route = workflowOrigin }, onStart = { actual -> snapshots["follow"] = actual; route = "follow" }, onDemonstration = ::demonstration, canDemonstrate = ::canDemonstrate)
                            } }
                            "follow" -> snapshots["follow"]?.let { making -> workflowState.SaveableStateProvider("follow-$workflowID") {
                                FollowWorkspace(making, state, catalog, program = bundle.programs[making.recipe.id], onBack = { route = workflowOrigin }, onFinish = { actual, before ->
                                    val round = servingRound
                                    if (workflowOrigin == "evening" && round != null) { model.changeEvening { it.copy(made = it.made + round) }; servingRound = null; route = "evening" }
                                    else log(actual, "recipe", false, before)
                                }, onDemonstration = ::demonstration, canDemonstrate = ::canDemonstrate, onPrepare = { prepare(it, workflowOrigin) },
                                    film = { made -> mixingFilm(made, catalog, bundle.catalog, bundle.programs, bundle.translations, words, followPantry(made, state)) })
                            } }
                            "demo" -> snapshots["demo"]?.let { demo ->
                                val film = remember(demo, catalog, words, state.cabinetIngredientIDs) {
                                    mixingFilm(demo, catalog, bundle.catalog, bundle.programs, bundle.translations, words, Pantry(state.cabinetIngredientIDs))
                                }
                                // Only the recipe page offers 跟着调 from here; the guide already is one.
                                MixingDemoScreen(film, demo.recipe, onBack = { route = demoOrigin },
                                    onFollow = if (demoOrigin == "recipe") { { prepare(demo) } } else null)
                            }
                            "share" -> {
                                val sharedJournal = state.journal.firstOrNull { it.id == shareJournalID }
                                val sharedSnapshot = snapshots["share"]
                                if (sharedJournal != null || sharedSnapshot != null) ShareScreen(sharedSnapshot, sharedJournal, catalog, state, model, onBack = { route = shareOrigin }, original = shareOriginal?.let(bundle.catalog::recipe))
                                else Column { PageBar(tr("分享"), { route = shareOrigin }); EmptyMessage(tr("找不到这份配方"), tr("配方可能已被删除。")) }
                            }
                            "log" -> JournalEditor(snapshots["log"]?.recipe, model, snapshots["log"]?.servings ?: 1, catalog, state,
                                onDone = {
                                    snapshots["log"] = null; snapshots["beforeTasting"] = null
                                    if (logOrigin == "volume") route = "volume"
                                    else { route = ""; tab = "journal" }
                                }, onBack = { route = logOrigin },
                                makingSnapshot = snapshots["log"], beforeTasting = snapshots["beforeTasting"], allowRecipeSelection = logAllowsChoice,
                                onSnapshotChange = { snapshots["log"] = it }, sessionID = logSession)
                            "journalDetail" -> if (journalEntry == null) LaunchedEffect(selectedJournal) { selectedJournal?.let { model.consumeSave("delete-journal-$it") }; route = journalOrigin } else journalEntry.let { entry -> JournalDetail(entry, catalog, state, model, onBack = { route = journalOrigin }, onEdit = { route = "editJournal" }, onRecipe = { openJournal(entry) }, onShare = { share(entry = entry) }) }
                            "editJournal" -> if (journalEntry == null) LaunchedEffect(selectedJournal) { route = "" } else journalEntry.let { entry -> JournalEditor(entry.recipeSnapshot?.let { runCatching { StorageJson.format.decodeFromJsonElement(RecipeSnapshot.serializer(), it).recipe }.getOrNull() } ?: entry.recipe?.let(catalog::recipe), model, 1, catalog, state, onDone = { route = "journalDetail" }, onBack = { route = "journalDetail" }, existing = entry) }
                            "ingredients" -> IngredientPicker(catalog, state, model, onBack = { route = "" })
                            "scan" -> ScanScreen(catalog, bundle.translations["zh-Hant"].orEmpty(), model, onBack = { route = "" })
                            "settings" -> SettingsScreen(state, model, catalog, onBack = { route = "" }, onInfo = { route = it })
                            "privacy", "licenses" -> SupportScreen(route, onBack = { route = "settings" })
                            "plus" -> PlusScreen(model.plus, catalog, onBack = { route = "settings" })
                            "nextBottle" -> NextBottleScreen(catalog, state, model, onBack = { route = "" }, onRecipe = ::openRecipe, onAdd = { route = "ingredients" })
                            "kitchen" -> KitchenScreen(catalog, state, model, onBack = { route = "" })
                            "batch" -> recipe?.let { workflowState.SaveableStateProvider("batch-$batchSession") { BatchScreen(it, readingCatalog, onBack = { route = "recipe" }, onFollow = ::prepareChosen, onParty = { seed, count -> workflowState.removeState("party-$partySession"); partySession = UUID.randomUUID().toString(); partyOrigin = "batch"; partySeedID = seed.id; partyServings = count; route = "party" }) } }
                            "party" -> workflowState.SaveableStateProvider("party-$partySession") { PartyScreen(if (partySeedID != null) listOfNotNull(planningCatalog.recipe(partySeedID!!)) else state.drinkMenus.firstOrNull { menuId(it) == selectedMenu }?.let(::menuRecipes).orEmpty(), if (partySeedID != null) planningCatalog else catalog, state, model, onBack = { route = partyOrigin }, onFollow = ::prepareChosen, seedServings = partyServings) }
                            "editRecipe" -> RecipeWorkspace(recipe, catalog, bundle, state, model, onDone = { id -> snapshots["history"] = null; selectedRecipe = id; route = "recipe" }, onBack = { route = if (recipe == null) "" else "recipe" })
                            // The glass a day, the shelf, the wall and evenings with friends. Nothing sets these routes yet: the
                            // pages they replace stay on until each new one is drawn.
                            "today" -> TodayRoute(catalog, state, menu, model, padding, ::openRecipe, onCounter = { enterBar(mode = BarMode.Free) }, onEntry = ::showJournal, onMonth = { Day.today().let { openMonth(MonthPage.idOf(it.year, it.month), "today") } })
                            "paintShelf" -> ShelfRoute(catalog, state, menu, model, ::openRecipe, onScan = { route = "scan" }, onBack = { route = "" })
                            "wall" -> WallRoute(catalog, state, model, onMonth = { openMonth(it.id, "wall") }, onYear = { route = "year" }, onEvening = { route = "evening" },
                                onOpen = { openPoster(it); menuOrigin = "wall" },
                                onCreate = {
                                    if (pendingMenuID == null) DrinkMenu.create(words.tr("新建酒单")).let { draft ->
                                        pendingMenuID = draft.id
                                        model.save("cabinet-menu-${draft.id}") { upsertDrinkMenu(MenuDocument.create(draft).encode()) }
                                    }
                                }, onArchive = { route = ""; tab = "drinkMenus" })
                            "month" -> MonthRoute(selectedMonth, catalog, state, model, ::openRecipe, onBack = { route = monthOrigin })
                            "year" -> YearRoute(catalog, state, model, onMonth = { openMonth(it.id, "year") }, onBack = { route = "wall" })
                            "evening" -> EveningRoute(catalog, state, model,
                                onFollow = { round -> servingRound = round.id; recipeOrigin = "evening"; snapshots["history"] = null; prepare(round.snapshot, "evening") },
                                onShelf = { route = "paintShelf" }, onKept = { Day.today().let { openMonth(MonthPage.idOf(it.year, it.month), "wall") } }, onBack = { route = "wall" })
                            "guest" -> workflowState.SaveableStateProvider("house-orders") {
                                val menu = state.drinkMenus.firstOrNull { menuId(it) == selectedMenu }
                                if (menu == null) LaunchedEffect(Unit) { route = "" }
                                else HouseOrders(menu, catalog, onBack = { route = guestOrigin },
                                    onEdit = { if (guestOrigin != "menuEditor") menuOrigin = "guest"; route = "menuEditor" }, onRecipe = ::showMenuRecipe,
                                    onMake = { saved ->
                                        recipeOrigin = "guest"
                                        snapshots["history"] = saved
                                        prepare(saved, "guest")
                                    })
                            }
                            "menuEditor" -> state.drinkMenus.firstOrNull { menuId(it) == selectedMenu }?.let { menu ->
                                MenuEditor(menu, catalog, model, onBack = { route = menuOrigin }, onRecipe = ::showMenuRecipe,
                                    onGuests = { orderMenu(menuId(menu), "menuEditor") }, onParty = { workflowState.removeState("party-$partySession"); partySession = UUID.randomUUID().toString(); partyOrigin = "menuEditor"; partySeedID = null; partyServings = null; route = "party" })
                            }
                            else -> tabState.SaveableStateProvider(tab) { when (tab) {
                                "cabinet" -> CabinetScreen(catalog, state, model, onAdd = { route = "ingredients" }, onRecipe = ::openRecipe, onKitchen = { route = "kitchen" }, onNextBottle = { route = "nextBottle" }, onScan = { route = "scan" }, onCreateMenu = { ids ->
                                    val menu = DrinkMenu.create("").copy(usesIngredients = true, ingredients = (ids + Catalog.stapleIDs).sorted().mapNotNull(catalog::ingredient))
                                    pendingMenuID = menu.id; model.save("cabinet-menu-${menu.id}") { update { it.copy(drinkMenus = it.drinkMenus + MenuDocument.create(menu).encode()) } }
                                })
                                "drinkMenus" -> MenusScreen(catalog, state, model, selectedMenu, onCabinet = { switchTab("cabinet") }, onOpen = ::openPoster, onOrder = { orderMenu(it, "") }, onDrink = ::showMenuRecipe, onPaper = { menuPaper = it })
                                "journal" -> JournalScreen(catalog, state, model, onEntry = ::showJournal, onNew = { log(null, "", true) })
                                "shelf" -> key(shelf) { ShelfPage(shelf, menu, catalog, state, ::openRecipe, onBack = ::leaveChapter,
                                    onCabinet = { tab = "cabinet"; route = "ingredients" }, onNextBottle = { route = "nextBottle" }, onSearch = { route = "search" },
                                    onWrite = { selectedRecipe = ""; recipeOrigin = ""; snapshots["history"] = null; route = "editRecipe" }) }
                                "colours" -> ColourPage(menu, catalog, state, model, remember(state.journal, catalog) { hadCocktails(state, catalog) }, doors = listOf(
                                    ColourDoor("今晚能调", "tonight") { openShelf(MenuShelf.TONIGHT) },
                                    ColourDoor("酒柜", "cabinet") { switchTab("cabinet") },
                                    ColourDoor("我的收藏", "favorites") { openShelf(MenuShelf.FAVORITES) },
                                    ColourDoor("记录", "journal") { switchTab("journal") },
                                    ColourDoor("我的酒谱", "volume", ::openVolume),
                                    ColourDoor("翻画册", "album") { route = "album" },
                                    ColourDoor("无酒精", "alcohol-free") { openShelf(MenuCollection.alcoholFree.name) },
                                    ColourDoor("设置", "settings") { route = "settings" }),
                                    insets = padding, onPicked = { tab = "menu" }, onOpen = ::openRecipe, onCounter = { enterBar(mode = BarMode.Free) }, onSearch = { route = "search" },
                                    onMenu = { draft ->
                                        if (pendingMenuID == null) {
                                            pendingMenuID = draft.id
                                            model.save("cabinet-menu-${draft.id}") { upsertDrinkMenu(MenuDocument.create(draft).encode()) }
                                        }
                                    })
                                else -> HomePage(menu, catalog, padding, ::openRecipe, onCounter = { enterBar(mode = BarMode.Free) })
                            } }
                        }
                    }
                }
            }
        }
    }
}

/** The chapters behind the colour card. No bar holds them together: one line at the foot leads back. */
private val chapters = setOf("cabinet", "journal")

@Composable private fun ChapterReturn(onBack: () -> Unit) {
    val ink = LocalInk.current
    val label = tr("返回") + LocalWords.current.listSeparator + tr("色谱")
    Row(Modifier.fillMaxWidth().paperFade(ink).navigationBarsPadding().clickable(role = Role.Button, onClick = onBack).testTag("chapter.back")
        .clearAndSetSemantics { contentDescription = label; role = Role.Button; onClick { onBack(); true } }
        .heightIn(min = 50.dp).padding(horizontal = 19.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(Icons.AutoMirrored.Outlined.ArrowBack, null, Modifier.size(20.dp), tint = ink.ink)
        Text(tr("色谱"), style = LocalInkType.current.body(17f), color = ink.ink)
    }
}

/** The cocktails in the journal: whose drops keep their colour under "我喝过的". */
private fun hadCocktails(state: AppState, catalog: Catalog): Set<String> = state.journal.mapNotNullTo(mutableSetOf()) { entry ->
    entry.recipe?.let(catalog::recipe)?.colourKey ?: entry.recipeSnapshot?.let {
        runCatching { StorageJson.format.decodeFromJsonElement(RecipeSnapshot.serializer(), it).recipe.colourKey }.getOrNull()
    }
}
