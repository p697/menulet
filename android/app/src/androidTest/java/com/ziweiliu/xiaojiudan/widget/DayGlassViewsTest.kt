package com.ziweiliu.xiaojiudan.widget

import android.graphics.drawable.BitmapDrawable
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.ziweiliu.xiaojiudan.MenuletApplication
import com.ziweiliu.xiaojiudan.R
import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.AppState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.time.ZoneId

/** A launcher lays a new day over the old views instead of starting again. */
@RunWith(AndroidJUnit4::class)
class DayGlassViewsTest {
    @Test fun nothingOfTheLastViewsIsLeftBehind() {
        val app = ApplicationProvider.getApplicationContext<MenuletApplication>()
        app.prints
        val pick = DailyPick(Day(2026, 12, 30), "negroni", DailyReason.Known)
        val glass = DayGlass.of(AppState(), app.recipes.catalog, pick.day, pick, DailyDrink.Climate.north, ZoneId.of("UTC"))
        val views = DayGlassViews(app, WidgetSnapshot(glass, emptyList(), L10n("zh-Hans"), "light"))
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            val tall = views.of(260f, 300f).apply(app, FrameLayout(app))
            fun shown(id: Int) = tall.findViewById<View>(id).visibility == View.VISIBLE
            assertEquals(true, shown(R.id.widget_tagline))
            val label = (tall.findViewById<ImageView>(R.id.widget_label).drawable as BitmapDrawable).bitmap
            assertTrue("Its smallest line can be read", label.height >= 12 * app.resources.displayMetrics.density)
            views.of(172f, 224f).reapply(app, tall)
            assertEquals(listOf(false, true, false, false), DayGlassViews.LINES.map(::shown))
            assertEquals(true, shown(R.id.widget_art))
        }
    }
}
