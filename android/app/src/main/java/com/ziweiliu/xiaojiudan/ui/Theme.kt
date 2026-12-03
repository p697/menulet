package com.ziweiliu.xiaojiudan.ui

import androidx.activity.compose.LocalActivity
import androidx.core.view.WindowCompat

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.*
import androidx.compose.ui.unit.sp
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.JournalTags
import com.ziweiliu.xiaojiudan.ui.ink.InkColors
import com.ziweiliu.xiaojiudan.ui.ink.InkType
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk
import com.ziweiliu.xiaojiudan.ui.ink.LocalInkType
import androidx.compose.ui.text.TextStyle

val LocalWords = staticCompositionLocalOf { L10n("zh-Hans") }
val LocalJournalTags = staticCompositionLocalOf { JournalTags() }
@Composable fun tr(source: String): String = LocalWords.current.tr(source)
private fun materialColors(ink: InkColors) = (if (ink.night) darkColorScheme() else lightColorScheme()).copy(
    primary = ink.ink, onPrimary = ink.paper, primaryContainer = ink.paperShade, onPrimaryContainer = ink.ink,
    secondary = ink.accent, onSecondary = ink.paper, secondaryContainer = ink.paperShade, onSecondaryContainer = ink.ink,
    tertiary = ink.accent, onTertiary = ink.paper,
    background = ink.paper, onBackground = ink.ink, surface = ink.paper, onSurface = ink.ink,
    surfaceVariant = ink.paperShade, onSurfaceVariant = ink.inkSoft, surfaceTint = Color.Transparent,
    surfaceContainerLowest = ink.paper, surfaceContainerLow = ink.paper, surfaceContainer = ink.paperShade,
    surfaceContainerHigh = ink.paperShade, surfaceContainerHighest = ink.paperShade,
    outline = ink.inkFaint, outlineVariant = ink.inkFaint.copy(alpha = .5f), error = ink.accent, onError = ink.paper,
    inverseSurface = ink.ink, inverseOnSurface = ink.paper, inversePrimary = ink.paper, scrim = Color.Black,
)

/** The languages set in 霞鹜文楷 or Instrument; the rest keep the system face, as on iOS. */
private fun inkType(language: String, assets: android.content.res.AssetManager): InkType {
    fun font(name: String) = FontFamily(Font("Fonts/$name", assets))
    val italic = font("InstrumentSerif-Italic.ttf")
    val hand = font("Caveat-VF.ttf")
    val serif = font("InstrumentSerif-Regular.ttf")
    return when {
        language == "zh-Hans" -> InkType(font("LXGWWenKaiGB-Medium.ttc"), font("LXGWWenKaiGB-Regular.ttc"), 1f, italic, hand, serif)
        language in InkType.latinLanguages -> InkType(serif, font("InstrumentSans-Regular.ttf"), InkType.serifScale, italic, hand, serif)
        else -> InkType(FontFamily.Default, FontFamily.Default, 1f, italic, hand, serif)
    }
}

/** Material components read the ink roles too: names and titles in the name face, everything else in the body face. */
private fun materialType(type: InkType): Typography {
    val base = Typography()
    fun TextStyle.name() = copy(fontFamily = type.nameFamily, fontSize = fontSize * type.nameSizeScale, fontWeight = FontWeight.Normal)
    fun TextStyle.body() = copy(fontFamily = type.bodyFamily)
    return base.copy(
        displayLarge = base.displayLarge.copy(fontSize = 54.sp, lineHeight = 60.sp).name(),
        displayMedium = base.displayMedium.copy(fontSize = 42.sp, lineHeight = 48.sp).name(),
        displaySmall = base.displaySmall.name(),
        headlineLarge = base.headlineLarge.copy(fontSize = 34.sp, lineHeight = 42.sp).name(),
        headlineMedium = base.headlineMedium.copy(fontSize = 28.sp, lineHeight = 36.sp).name(),
        headlineSmall = base.headlineSmall.name(),
        titleLarge = base.titleLarge.copy(fontSize = 24.sp, lineHeight = 32.sp).name(),
        titleMedium = base.titleMedium.name(), titleSmall = base.titleSmall.name(),
        bodyLarge = base.bodyLarge.body(), bodyMedium = base.bodyMedium.body(), bodySmall = base.bodySmall.body(),
        labelLarge = base.labelLarge.body(), labelMedium = base.labelMedium.body(), labelSmall = base.labelSmall.body(),
    )
}

@Composable fun MenuletTheme(theme: String, content: @Composable () -> Unit) {
    val assets = LocalContext.current.assets
    val language = LocalWords.current.language
    val type = remember(language) { inkType(language, assets) }
    val typography = remember(type) { materialType(type) }
    val dark = theme == "dark" || (theme == "system" && isSystemInDarkTheme())
    val ink = if (dark) InkColors.night else InkColors.day
    val activity = LocalActivity.current
    SideEffect { activity?.let { WindowCompat.getInsetsController(it.window, it.window.decorView).apply {
        isAppearanceLightStatusBars = !dark; isAppearanceLightNavigationBars = !dark
    } } }
    CompositionLocalProvider(LocalInk provides ink, LocalInkType provides type) {
        MaterialTheme(colorScheme = remember(ink) { materialColors(ink) }, typography = typography, content = content)
    }
}
