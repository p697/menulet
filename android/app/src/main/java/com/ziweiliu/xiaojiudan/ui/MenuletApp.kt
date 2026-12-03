@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.ProductAnalytics
import com.ziweiliu.xiaojiudan.ProductEvent

import android.content.res.Configuration
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.ziweiliu.xiaojiudan.ui.ink.HandRule
import com.ziweiliu.xiaojiudan.ui.ink.InkColors
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.ink.LocalInkType
import com.ziweiliu.xiaojiudan.ui.ink.paper
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalConfiguration
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import kotlinx.serialization.json.JsonObject
import java.util.Locale
import java.util.UUID
import com.ziweiliu.xiaojiudan.SaveStatus
import com.ziweiliu.xiaojiudan.ui.art.resolveMixingPlan

private data class Destination(val id: String, val title: String, val icon: ImageVector)
private val destinations = listOf(
    Destination("menu", "配方", Icons.Outlined.LocalBar),
    Destination("cabinet", "酒柜", Icons.Outlined.Liquor),
    Destination("drinkMenus", "酒单", Icons.AutoMirrored.Outlined.MenuBook),
    Destination("journal", "记录", Icons.Outlined.Book),
    Destination("search", "搜索", Icons.Outlined.Search)
)

@Composable fun MenuletApp(model: MenuletViewModel, initialRoute: String?, incomingVersion: Long = 0L) {
    val content by model.content.collectAsStateWithLifecycle()
    val bundle = content.bundle
    val state = content.state
    if (bundle == null || state == null) {
        MenuletTheme("system") { Surface(Modifier.fillMaxSize()) {
            Column(Modifier.fillMaxSize().padding(32.dp), verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally) {
                if (content.error == null) CircularProgressIndicator()
                else { Text(content.error.orEmpty()); Button(onClick = model::reload) { Text("Retry / 重试") } }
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
            var selectedRecipe by rememberSaveable { mutableStateOf("") }
            var recipeOrigin by rememberSaveable { mutableStateOf("") }
            var homeCollection by rememberSaveable { mutableStateOf("") }
            var homeRequestVersion by rememberSaveable { mutableLongStateOf(0L) }
            val snapshots = rememberNavigationSnapshots()
            var selectedServings by rememberSaveable { mutableIntStateOf(1) }
            var handledRouteVersion by rememberSaveable { mutableLongStateOf(Long.MIN_VALUE) }
            var selectedMenu by rememberSaveable { mutableStateOf("") }
            var selectedJournal by rememberSaveable { mutableStateOf<String?>(null) }
            val tabState = rememberSaveableStateHolder()
            val workflowState = rememberSaveableStateHolder()
            var workflowID by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var preparationID by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var logSession by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var logOrigin by rememberSaveable { mutableStateOf("") }
            var logAllowsChoice by rememberSaveable { mutableStateOf(false) }
            var demoOrigin by rememberSaveable { mutableStateOf("recipe") }
            var workflowOrigin by rememberSaveable { mutableStateOf("recipe") }
            var shareOrigin by rememberSaveable { mutableStateOf("recipe") }
            var shareJournalID by rememberSaveable { mutableStateOf<String?>(null) }
            var partyOrigin by rememberSaveable { mutableStateOf("menuEditor") }
            var batchSession by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var partySession by rememberSaveable { mutableStateOf(UUID.randomUUID().toString()) }
            var partySeedID by rememberSaveable { mutableStateOf<String?>(null) }
            var partyServings by rememberSaveable { mutableStateOf<Int?>(null) }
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
            fun share(value: RecipeSnapshot? = null, entry: JournalEntry? = null) {
                snapshots["share"] = value; shareJournalID = entry?.id; shareOrigin = route; route = "share"
            }
            fun log(value: RecipeSnapshot?, origin: String, allowsChoice: Boolean, before: RecipeSnapshot? = null) {
                snapshots["log"] = value; snapshots["beforeTasting"] = before
                logSession = UUID.randomUUID().toString(); logOrigin = origin; logAllowsChoice = allowsChoice; route = "log"
            }
            val saves by model.saves.collectAsStateWithLifecycle()
            LaunchedEffect(pendingMenuID, saves) {
                val id = pendingMenuID ?: return@LaunchedEffect
                val key = "cabinet-menu-$id"
                if (saves[key] == SaveStatus.SAVED) { model.consumeSave(key); selectedMenu = id; pendingMenuID = null; route = "menuEditor" }
                else if (saves[key] == null) pendingMenuID = null
            }
            LaunchedEffect(incomingVersion) {
                if (handledRouteVersion != incomingVersion) initialRoute?.let(AppRoute::parse)?.let { target ->
                    snapshots["history"] = null; recipeOrigin = ""
                    when (target) {
                        is AppRoute.Tab -> { tab = target.id; route = ""; if (tab == "menu") { homeCollection = target.collection; homeRequestVersion++ } }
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
            BackHandler(route.isNotEmpty()) { route = when (route) {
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
                else -> ""
            } }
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
                BoxWithConstraints(Modifier.paper(ink)) {
                    val wide = maxWidth >= 720.dp
                    Row(Modifier.fillMaxSize()) {
                        if (wide && route.isEmpty()) NavigationRail(containerColor = Color.Transparent) {
                            Spacer(Modifier.height(24.dp))
                            destinations.forEach { destination -> NavigationRailItem(
                                selected = tab == destination.id, onClick = { tab = destination.id },
                                icon = { Icon(destination.icon, null) }, label = { Text(tr(destination.title)) }, colors = inkRailColors(ink)) }
                        }
                        Scaffold(
                            modifier = Modifier.weight(1f), snackbarHost = { SnackbarHost(snackbar) }, containerColor = Color.Transparent,
                            bottomBar = {
                                // Paper like the page, set off by a faint pen rule: the tab chosen is in ink, the rest soft.
                                if (!wide && route.isEmpty()) Column {
                                    HandRule(seed = 71, color = ink.inkFaint)
                                    NavigationBar(containerColor = Color.Transparent, tonalElevation = 0.dp) {
                                        destinations.forEach { destination -> NavigationBarItem(
                                            selected = tab == destination.id, onClick = { tab = destination.id },
                                            icon = { Icon(destination.icon, null) }, label = { Text(tr(destination.title), style = LocalInkType.current.caption(12f)) },
                                            colors = NavigationBarItemDefaults.colors(selectedIconColor = ink.ink, selectedTextColor = ink.ink,
                                                unselectedIconColor = ink.inkSoft, unselectedTextColor = ink.inkSoft, indicatorColor = ink.paperShade)) }
                                    }
                                }
                            }
                        ) { padding ->
                            Box(Modifier.fillMaxSize().padding(padding)) {
                                when (route) {
                                    "recipe" -> if (recipe == null) Column { PageBar(tr("配方"), { route = "" }); EmptyMessage(tr("找不到这份配方"), tr("配方可能已被删除。")) } else recipe.let { RecipeDetail(it, readingCatalog, state, model,
                                        onBack = { route = recipeOrigin }, onFollow = { count -> prepare(snapshot?.copy(servings = count) ?: captureFollowSnapshot(it, catalog, state, count)) },
                                        onLog = { count -> selectedServings = count; log(snapshot?.copy(servings = count) ?: captureFollowSnapshot(it, catalog, state, count), "recipe", false) },
                                        onEdit = { route = "editRecipe" }, onRecipe = ::openRecipe, initialServings = selectedServings, onBatch = { count -> selectedServings = count; workflowState.removeState("batch-$batchSession"); batchSession = UUID.randomUUID().toString(); route = "batch" },
                                        onDemonstration = if (resolveMixingPlan(it, bundle.catalog, bundle.programs, bundle.translations) != null) { { demonstration(snapshot ?: captureFollowSnapshot(it, catalog, state)) } } else null, historical = snapshot, availableCatalog = catalog, onShare = { count -> selectedServings = count; share(snapshot?.copy(servings = count) ?: captureFollowSnapshot(it, catalog, state, count)) }) }
                                    "prepare" -> snapshots["follow"]?.let { making -> workflowState.SaveableStateProvider("prepare-$preparationID") {
                                        PreparationScreen(making, state, catalog, model, onBack = { route = workflowOrigin }, onStart = { actual -> snapshots["follow"] = actual; route = "follow" }, onDemonstration = ::demonstration, canDemonstrate = ::canDemonstrate)
                                    } }
                                    "follow" -> snapshots["follow"]?.let { making -> workflowState.SaveableStateProvider("follow-$workflowID") {
                                        FollowWorkspace(making, state, catalog, onBack = { route = workflowOrigin }, onFinish = { actual, before -> log(actual, "recipe", false, before) }, onDemonstration = ::demonstration, canDemonstrate = ::canDemonstrate, onPrepare = { prepare(it, workflowOrigin) },
                                            film = { made -> mixingFilm(made, catalog, bundle.catalog, bundle.programs, bundle.translations, words, followPantry(made, state)) })
                                    } }
                                    "demo" -> snapshots["demo"]?.let { demo ->
                                        val film = remember(demo, catalog, words, state.cabinetIngredientIDs) {
                                            mixingFilm(demo, catalog, bundle.catalog, bundle.programs, bundle.translations, words, Pantry(state.cabinetIngredientIDs))
                                        }
                                        // Only the recipe page offers 跟着调 from here; the guide already is one.
                                        MixingDemoScreen(film, demo.recipe, state.settings.artStyle == "watercolor", onBack = { route = demoOrigin },
                                            onFollow = if (demoOrigin == "recipe") { { prepare(demo) } } else null)
                                    }
                                    "share" -> {
                                        val sharedJournal = state.journal.firstOrNull { it.id == shareJournalID }
                                        val sharedSnapshot = snapshots["share"]
                                        if (sharedJournal != null || sharedSnapshot != null) ShareScreen(sharedSnapshot, sharedJournal, catalog, state, model, onBack = { route = shareOrigin })
                                        else Column { PageBar(tr("分享"), { route = shareOrigin }); EmptyMessage(tr("找不到这份配方"), tr("配方可能已被删除。")) }
                                    }
                                    "log" -> JournalEditor(snapshots["log"]?.recipe, model, snapshots["log"]?.servings ?: 1, catalog, state,
                                        onDone = { snapshots["log"] = null; snapshots["beforeTasting"] = null; route = ""; tab = "journal" }, onBack = { route = logOrigin },
                                        makingSnapshot = snapshots["log"], beforeTasting = snapshots["beforeTasting"], allowRecipeSelection = logAllowsChoice,
                                        onSnapshotChange = { snapshots["log"] = it }, sessionID = logSession)
                                    "journalDetail" -> if (journalEntry == null) LaunchedEffect(selectedJournal) { selectedJournal?.let { model.consumeSave("delete-journal-$it") }; route = "" } else journalEntry.let { entry -> JournalDetail(entry, catalog, state, model, onBack = { route = "" }, onEdit = { route = "editJournal" }, onRecipe = { openJournal(entry) }, onShare = { share(entry = entry) }) }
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
                                    "editRecipe" -> RecipeEditor(recipe, catalog, model, onDone = { id -> snapshots["history"] = null; selectedRecipe = id; route = "recipe" }, onBack = { route = if (recipe == null) "" else "recipe" })
                                    "menuEditor" -> state.drinkMenus.firstOrNull { menuId(it) == selectedMenu }?.let { menu ->
                                        MenuEditor(menu, catalog, model, onBack = { route = "" }, onRecipe = { saved ->
                                            recipeOrigin = "menuEditor"
                                            snapshots["history"] = saved
                                            selectedRecipe = saved.recipe.id; selectedServings = saved.servings; route = "recipe"
                                        }, onParty = { workflowState.removeState("party-$partySession"); partySession = UUID.randomUUID().toString(); partyOrigin = "menuEditor"; partySeedID = null; partyServings = null; route = "party" })
                                    }
                                    else -> tabState.SaveableStateProvider(tab) { when (tab) {
                                        "cabinet" -> CabinetScreen(catalog, state, model, onAdd = { route = "ingredients" }, onRecipe = ::openRecipe, onKitchen = { route = "kitchen" }, onNextBottle = { route = "nextBottle" }, onScan = { route = "scan" }, onCreateMenu = { ids ->
                                            val menu = DrinkMenu.create("").copy(usesIngredients = true, ingredients = (ids + Catalog.stapleIDs).sorted().mapNotNull(catalog::ingredient))
                                            pendingMenuID = menu.id; model.save("cabinet-menu-${menu.id}") { update { it.copy(drinkMenus = it.drinkMenus + MenuDocument.create(menu).encode()) } }
                                        })
                                        "drinkMenus" -> MenusScreen(catalog, state, model) { id -> selectedMenu = id; route = "menuEditor" }
                                        "journal" -> JournalScreen(catalog, state, model, onEntry = { entry -> selectedJournal = entry.id; route = "journalDetail" }, onNew = { log(null, "", true) })
                                        "search" -> SearchScreen(catalog, state, personal, ::openRecipe)
                                        else -> RecipesScreen(catalog, state, ::openRecipe, onSettings = { route = "settings" }, onWrite = { selectedRecipe = ""; recipeOrigin = ""; snapshots["history"] = null; route = "editRecipe" }, onReplay = { replay -> recipeOrigin = ""; snapshots["history"] = replay; prepare(replay) }, onSetUpCabinet = { tab = "cabinet"; route = "ingredients" }, onNextBottle = { route = "nextBottle" }, plus = model.plus, collectionRequest = homeCollection, requestVersion = homeRequestVersion)
                                    } }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable private fun inkRailColors(ink: InkColors) = NavigationRailItemDefaults.colors(selectedIconColor = ink.ink, selectedTextColor = ink.ink,
    unselectedIconColor = ink.inkSoft, unselectedTextColor = ink.inkSoft, indicatorColor = ink.paperShade)
