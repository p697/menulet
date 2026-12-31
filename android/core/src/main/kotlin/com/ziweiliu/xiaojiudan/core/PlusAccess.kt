package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.DrinkMenu.PosterStyle.*

/** iOS `PlusAccess`. One purchase, kept for good: every way of painting a menu. Recipes, colours, the shelf and evenings are free. */
object PlusAccess {
    const val PRODUCT_ID = "com.ziweiliu.xiaojiudan.plus.lifetime"

    /**
     * What the app has always painted with, and the stained glass every month is made in. 几何 took the place of 剪影 and
     * stays free with it. Anything added since is Plus.
     */
    private val free = setOf(dusk, group, swatch, poem, light, window, shape, cut, signature, signatureList, handwritten, gilded, cellar, list)

    fun needsPlus(style: MenuPosterStyle): Boolean = style !in free

    /** A menu can be painted, saved and looked at in any style. Plus is asked for when it leaves the app: as a picture, or in a friend's hands. */
    fun canHandOut(menu: DrinkMenu, purchased: Boolean): Boolean = purchased || !needsPlus(menu.selectedPosterStyle)

    /** The styles being sold, in the order they are turned. */
    val paintings: List<MenuPosterStyle> get() = MenuPosterStyle.paintings.filter(::needsPlus)
}
