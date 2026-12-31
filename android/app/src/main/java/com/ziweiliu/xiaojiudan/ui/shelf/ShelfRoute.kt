package com.ziweiliu.xiaojiudan.ui.shelf

import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.FileProvider
import androidx.lifecycle.viewmodel.compose.viewModel
import com.ziweiliu.xiaojiudan.MenuletViewModel
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.Ingredient
import com.ziweiliu.xiaojiudan.core.colourKey
import com.ziweiliu.xiaojiudan.data.AppState
import com.ziweiliu.xiaojiudan.data.CabinetItem
import com.ziweiliu.xiaojiudan.scan.ScanMedia
import com.ziweiliu.xiaojiudan.ui.*
import java.io.File
import java.util.UUID

/** The shelf over the records. */
@Composable internal fun ShelfRoute(catalog: Catalog, state: AppState, menu: HomeMenu, model: MenuletViewModel, onRecipe: (String) -> Unit, onScan: () -> Unit, onBack: () -> Unit) {
    val host = rememberShelfHost(catalog, state, menu, model, onScan)
    PaintShelfPage(host.pans, host.supply, host.suggested, host.photo, host.actions, close = onBack)
}

/** The shelf as the pages that show it use it. */
internal class ShelfHost(val pans: List<Ingredient>, val supply: ShelfSupply, val suggested: Ingredient?, val photo: ShelfPhoto?, val actions: ShelfActions)

/** The shelf over the records, with its side doors: the camera, the gallery, a list from another app, and things no pan is mixed for. */
@Composable internal fun rememberShelfHost(catalog: Catalog, state: AppState, menu: HomeMenu, model: MenuletViewModel, onBringList: () -> Unit): ShelfHost {
    val words = LocalWords.current
    val context = LocalContext.current
    val scan = viewModel<ShelfScan>()
    val now by rememberUpdatedState(state)
    val next = rememberNextBottle(catalog, state)
    var adding by rememberSaveable { mutableStateOf<String?>(null) }
    var looking by rememberSaveable { mutableStateOf<String?>(null) }
    var removing by remember { mutableStateOf<Pair<Ingredient, List<CabinetItem>>?>(null) }
    var capture by rememberSaveable { mutableStateOf<String?>(null) }
    // Only a phone too old to write Chinese one way needs these to read a label written the other.
    fun translations() = model.content.value.bundle?.translations?.get("zh-Hant").orEmpty()
    fun read(uri: Uri) = scan.read(uri, catalog, words, translations()) { now.cabinetIngredientIDs }
    val gallery = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri -> uri?.let(::read) }
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { taken ->
        capture?.let { if (taken) read(Uri.parse(it)) else ScanMedia.removeCamera(context, it) }
        capture = null
    }
    val hasCamera = remember(context) { context.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY) }

    adding?.let { CabinetCustomIngredientEditor(catalog, state, model, suggestedName = it, onDismiss = { adding = null }) }
    looking?.let { label -> RecipeEditorIngredientSheet(catalog, model, label, onDismiss = { looking = null }) { found -> looking = null; scan.reading = scan.reading.answering(found, now.cabinetIngredientIDs) } }
    removing?.let { (bottle, written) ->
        PaperAsk(words.tr("拿走{0}？", words.ingredientName(bottle)), written.mapNotNull { it.brand ?: it.name }.distinct().joinToString(words.listSeparator), words.tr("拿走"), { removing = null }) {
            removing = null
            model.change { update { it.removing(bottle.id, written) } }
        }
    }

    val pans = remember(catalog) { catalog.pans() }
    val supply = remember(menu, state.cabinet, next) {
        ShelfSupply(state.cabinetIngredientIDs, menu.ready.associate { it.recipe.colourKey to it.recipe }, next?.takeIf { it.ingredient !in state.cabinetIngredientIDs },
            menu.ready.filter { it.losesColour }.mapTo(mutableSetOf()) { it.recipe.colourKey })
    }
    val actions = ShelfActions(
        toggle = { one ->
            val written = now.cabinet.filter { it.ingredient == one.id }
            if (written.isEmpty() || written.singleOrNull()?.isPlain == true) model.togglePan(one.id) else removing = one to written
        },
        stock = model::stockPans,
        unstock = { ids -> model.change { update { it.unstocking(ids) } } },
        takePhoto = if (!hasCamera) null else ({
            val file = File(File(context.cacheDir, "exports").apply { mkdirs() }, "scan-${UUID.randomUUID()}.jpg")
            val uri = FileProvider.getUriForFile(context, context.packageName + ".files", file)
            capture = uri.toString()
            runCatching { camera.launch(uri) }.onFailure { capture = null; ScanMedia.removeCamera(context, uri.toString()); scan.refuse(words.tr("识别失败，请重试或手动添加。")) }
        }),
        choosePhoto = { gallery.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) },
        bringList = onBringList,
        custom = { adding = it },
        retryPhoto = { scan.again(catalog, words, translations()) { now.cabinetIngredientIDs } },
        closePhoto = scan::close,
        refuse = { scan.reading = scan.reading.turning(it.id) },
        keepPhoto = {
            val bottles = scan.reading.bottles
            scan.close()
            model.change { update { it.shelving(bottles) } }
        },
        answer = { scan.reading = scan.reading.answering(it, now.cabinetIngredientIDs) },
        identify = { looking = scan.reading.unsettled.firstOrNull()?.label.orEmpty() },
    )
    return ShelfHost(pans, supply, supply.next?.let { catalog[it.ingredient] }, scan.shown(catalog), actions)
}
