package com.ziweiliu.xiaojiudan

import android.app.Application
import android.content.res.Configuration
import com.ziweiliu.xiaojiudan.billing.GooglePlayBilling
import com.ziweiliu.xiaojiudan.billing.PlusStore
import com.ziweiliu.xiaojiudan.widget.MenuletHomeSurfaces
import com.ziweiliu.xiaojiudan.ui.art.withArtworkLayers
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.PreparationProgram
import com.ziweiliu.xiaojiudan.data.LocalRepository
import kotlinx.coroutines.*
import kotlinx.serialization.json.Json

class MenuletApplication : Application() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    /** Created with the process so Play's purchase sheet can find the resumed activity; it connects on first use. */
    val plus by lazy { PlusStore(GooglePlayBilling(this), CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)) }
    val repository by lazy { LocalRepository(this) { plus.entitlement() } }
    override fun onCreate() {
        super.onCreate()
        plus
        MenuletHomeSurfaces.observe(this, repository, scope)
    }
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        MenuletHomeSurfaces.refresh(this)
    }
    val catalog by lazy {
        scope.async {
            val names = assets.list("").orEmpty()
            fun read(name: String) = assets.open(name).bufferedReader().use { it.readText() }
            val programs = PreparationProgram.load(read("mixing-programs.json"))
            val catalog = Catalog.load(read("ingredients.json"), read("products.json"),
                names.filter { it.startsWith("recipes-") && it.endsWith(".json") }.sorted().map(::read), read("famous.json")).withArtworkLayers(programs)
            val tables = names.filter { it.startsWith("locale-") }.associate { name ->
                name.removePrefix("locale-").removeSuffix(".json") to Json.decodeFromString<Map<String, String>>(read(name))
            }.toMutableMap()
            names.filter { it.startsWith("android-locale-") }.forEach { name ->
                val language = name.removePrefix("android-locale-").removeSuffix(".json")
                tables[language] = tables[language].orEmpty() + Json.decodeFromString<Map<String, String>>(read(name))
            }
            CatalogBundle(catalog, tables, programs)
        }
    }
}

data class CatalogBundle(val catalog: Catalog, val translations: Map<String, Map<String, String>>, val programs: Map<String, PreparationProgram>)
