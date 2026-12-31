package com.ziweiliu.xiaojiudan

import android.app.Application
import android.content.res.Configuration
import com.ziweiliu.xiaojiudan.billing.GooglePlayBilling
import com.ziweiliu.xiaojiudan.billing.PlusStore
import com.ziweiliu.xiaojiudan.widget.MenuletHomeSurfaces
import com.ziweiliu.xiaojiudan.ui.art.withArtworkLayers
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import com.ziweiliu.xiaojiudan.ui.paint.PaintShelf
import com.ziweiliu.xiaojiudan.core.BarCollection
import com.ziweiliu.xiaojiudan.core.BarOrder
import com.ziweiliu.xiaojiudan.core.BarLetter
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import com.ziweiliu.xiaojiudan.data.LocalRepository
import kotlinx.coroutines.*
import kotlinx.serialization.json.Json

class MenuletApplication : Application() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    /** Created with the process so Play's purchase sheet can find the resumed activity; it connects on first use. */
    val plus by lazy { PlusStore(GooglePlayBilling(this), CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)) }
    val repository by lazy { LocalRepository(this) }
    override fun onCreate() {
        super.onCreate()
        plus
        MenuletHomeSurfaces.observe(this, repository, scope)
    }
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        MenuletHomeSurfaces.refresh(this)
    }
    private fun read(name: String) = assets.open(name).bufferedReader().use { it.readText() }

    /** The widget and the activity may start together. Both access these immutable assets from IO. */
    internal class RecipeAssets(val names: List<String>, val catalog: Catalog, val programs: Map<String, PreparationProgram>)
    internal val recipes by lazy {
        val names = assets.list("").orEmpty().toList()
        val programs = PreparationProgram.load(read("mixing-programs.json"))
        val catalog = Catalog.load(read("ingredients.json"), read("products.json"),
            names.filter { it.startsWith("recipes-") && it.endsWith(".json") }.sorted().map(::read), read("famous.json")).withArtworkLayers(programs)
        RecipeAssets(names, catalog, programs)
    }

    /** Which drinks have a print of their own. The first page and whatever names its drink elsewhere both ask. */
    internal val prints by lazy {
        CoastArt.index(assets, recipes.catalog)
        PaintShelf.load(read("Coast/pour.json"), read("cups.json"), read("Coast/rest.json"))
    }

    val catalog by lazy {
        scope.async {
            val names = recipes.names
            val catalog = recipes.catalog
            prints
            val tables = names.filter { it.startsWith("locale-") }.associate { name ->
                name.removePrefix("locale-").removeSuffix(".json") to Json.decodeFromString<MutableMap<String, String>>(read(name))
            }.toMutableMap()
            names.filter { it.startsWith("android-locale-") }.forEach { name ->
                val language = name.removePrefix("android-locale-").removeSuffix(".json")
                tables.getOrPut(language) { mutableMapOf() }.putAll(Json.decodeFromString<Map<String, String>>(read(name)))
            }
            Json.decodeFromString<Map<String, Map<String, String>>>(read("coast.json")).forEach { (language, additions) ->
                tables.getOrPut(language) { mutableMapOf() }.putAll(additions)
            }
            val orders = Catalog.json.decodeFromString<List<BarOrder>>(read("coast-orders.json"))
            val letters = Catalog.json.decodeFromString<List<BarLetter>>(read("coast-letters.json"))
            CatalogBundle(catalog, tables, recipes.programs, orders, letters) {
                Catalog.json.decodeFromString<Map<String, List<String>>>(read("coast-discoveries.json"))
            }
        }
    }
}

data class CatalogBundle(
    val catalog: Catalog, val translations: Map<String, Map<String, String>>, val programs: Map<String, PreparationProgram>,
    val orders: List<BarOrder> = emptyList(), val letters: List<BarLetter> = emptyList(),
    private val readDiscoveries: () -> Map<String, List<String>> = { emptyMap() },
) {
    /** First accessed by the bar's IO loader, never by the book's home page. */
    val barCollection by lazy { BarCollection(catalog, programs, readDiscoveries()) }
}
