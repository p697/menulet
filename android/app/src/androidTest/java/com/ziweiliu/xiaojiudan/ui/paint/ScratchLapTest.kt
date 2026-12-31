package com.ziweiliu.xiaojiudan.ui.paint

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.ziweiliu.xiaojiudan.CatalogBundle
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.core.*
import java.io.File
import kotlinx.coroutines.runBlocking
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class ScratchLapTest {
    @Test fun laps() {
        val context: Context = ApplicationProvider.getApplicationContext()
        val bundle: CatalogBundle = runBlocking { ApplicationProvider.getApplicationContext<MenuletApplication>().catalog.await() }
        val out = File(requireNotNull(context.getExternalFilesDir(null)), "press").apply { mkdirs() }; val tag = InstrumentationRegistry.getArguments().getString("tag") ?: "x"
        val menus = listOf(listOf("negroni"), listOf("blue_hawaii", "bramble", "whiskey_sour", "mojito", "negroni", "pina_colada"))
        repeat(3) { round ->
            for (style in listOf(MenuPosterStyle.light, MenuPosterStyle.swatch, MenuPosterStyle.dusk)) for (ids in menus) {
                val menu = ids.mapNotNull(bundle.catalog::recipe).fold(DrinkMenu.create("海边的午后")) { menu, recipe -> menu.adding(recipe, bundle.catalog) }.withPosterStyle(style)
                val order = MenuLayoutPlanner(cut = PigmentPlates::cut).plan(menu, bundle.catalog).single().paintings.single().order
                PigmentPress.clear(context)
                val sheet = requireNotNull(runBlocking { PigmentPress.print(context, order, 1100, PrintEdge.page) })
                if (round == 2) File(out, "lap-$tag-${style.name}-${ids.size}.png").outputStream().use { sheet.image.asAndroidBitmap().compress(Bitmap.CompressFormat.PNG, 100, it) }
            }
        }
    }
}
