package com.ziweiliu.xiaojiudan.ui.coast

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.ImageBitmap
import com.ziweiliu.xiaojiudan.core.Recipe
import com.ziweiliu.xiaojiudan.ui.ink.LocalInk

/** `daylight` is for the pages that stay cream at night. */
@Composable internal fun FolioDrink(recipe: Recipe, modifier: Modifier, small: Boolean = false, daylight: Boolean = false) {
    // By lamplight an original print stands on the page itself; only a drawing with no cut of its own needs light behind it.
    if (LocalInk.current.night && !daylight && CoastArt.original(recipe) != null) {
        val plate = rememberPlate(recipe.id, small)
        Box(modifier, contentAlignment = Alignment.Center) { if (plate != null) Image(plate, null, Modifier.fillMaxSize().scale(1.12f)) }
    } else PrintedGlass(rememberPrint(recipe, small), modifier)
}

@Composable internal fun PrintedGlass(plate: ImageBitmap?, modifier: Modifier, finish: Modifier = Modifier) {
    val ink = LocalInk.current
    Box(modifier, contentAlignment = Alignment.Center) {
        if (ink.night) Box(Modifier.fillMaxHeight().aspectRatio(1f).drawBehind {
            drawCircle(androidx.compose.ui.graphics.Brush.radialGradient(
                listOf(cream.copy(alpha = .8f), cream.copy(alpha = .38f), cream.copy(alpha = 0f))))
        })
        if (plate != null) Image(plate, null, Modifier.fillMaxSize().scale(1.12f).then(finish))
    }
}
