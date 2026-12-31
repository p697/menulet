package com.ziweiliu.xiaojiudan

import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.widget.WidgetRepository
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class CatalogLoadingTest {
    @Test fun activityAndWidgetShareRecipesAndAllLocaleOverridesSurvive() = runBlocking {
        val app = ApplicationProvider.getApplicationContext<MenuletApplication>()
        val widget = async { WidgetRepository(app).load() }
        val bundle = app.catalog.await()
        assertSame(app.recipes.catalog, bundle.catalog)
        val featured = requireNotNull(widget.await().glass.drink)
        if (!featured.isPersonal) assertSame(bundle.catalog.recipe(featured.id), featured)

        fun read(name: String) = app.assets.open(name).bufferedReader().use { it.readText() }
        val coast = Catalog.json.decodeFromString<Map<String, Map<String, String>>>(read("coast.json"))
        for ((language, table) in bundle.translations) {
            val files = listOf("locale-$language.json", "android-locale-$language.json")
            val expected = files.filter { it in app.recipes.names }.fold(emptyMap<String, String>()) { result, name ->
                result + Catalog.json.decodeFromString<Map<String, String>>(read(name))
            }
            assertEquals(language, expected + coast[language].orEmpty(), table)
        }
    }
}
