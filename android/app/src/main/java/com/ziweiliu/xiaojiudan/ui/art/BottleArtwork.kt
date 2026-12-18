package com.ziweiliu.xiaojiudan.ui.art

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.ziweiliu.xiaojiudan.core.Ingredient
import com.ziweiliu.xiaojiudan.core.VesselShape
import com.ziweiliu.xiaojiudan.ui.coast.CoastArt
import com.ziweiliu.xiaojiudan.ui.coast.CoastImage

internal fun Ingredient.shelfArt(): String = CoastArt.objectArt(id) ?: when (vessel) {
    VesselShape.tallBottle -> "i0.webp"
    VesselShape.squareBottle -> "i1.webp"
    VesselShape.roundBottle -> "i3.webp"
    VesselShape.squatBottle -> "i5.webp"
    VesselShape.slimBottle -> "i6.webp"
    VesselShape.wineBottle -> "tool-wine.webp"
    VesselShape.dasher -> "tool-aromatic.webp"
    VesselShape.can, VesselShape.smallBottle -> "i8.webp"
    VesselShape.carton -> "i20.webp"
    VesselShape.syrupBottle -> "i9.webp"
    VesselShape.fruit -> "i12.webp"
    VesselShape.leaf -> "tool-mintLeaves.webp"
    VesselShape.jar -> "i29.webp"
    VesselShape.egg -> "tool-egg_white.webp"
}

@Composable
fun BottleArtwork(ingredient: Ingredient, modifier: Modifier = Modifier) {
    CoastImage(ingredient.shelfArt(), modifier.artCanvasBounds(.6f))
}
