package com.ziweiliu.xiaojiudan.core

import com.ziweiliu.xiaojiudan.core.DrinkMenu.PosterStyle.*

/**
 * The one list of painting styles this app has a painter for. iOS knows more of them, and a menu may arrive in any: until
 * its painter stands here it is shown as the plain list, and the style it was saved in stays in the document.
 *
 * To add a painter: compose the style in `PrintLayout`, print it in `ui/MenuPrint.kt`, then name it here. The gallery, the
 * style picker and the layout all follow this list.
 */
object PaintedStyles {
    /** Everything there is a painter for. 剪影 is one of them for the menus that were saved in it. */
    val ready: List<MenuPosterStyle> = listOf(dusk, group, swatch, light, window, lily, dots, engraving, memphis, impasto, field, curtain, night, poem, mobile, shape, cut)

    /** What the gallery turns through, in the order of iOS. 几何 stands where 剪影 did. */
    val deck: List<MenuPosterStyle> = MenuPosterStyle.paintings.filter { it in ready }

    operator fun contains(style: MenuPosterStyle): Boolean = style in ready

    /** What a style looks like on this device. */
    fun shown(style: MenuPosterStyle): MenuPosterStyle = if (style.isPainting && style !in ready) list else style

    /** Every template there is something to print with, the older plain ones included. */
    val choices: List<MenuPosterStyle> get() = MenuPosterStyle.entries.filter { shown(it) == it && it != cut }

    /** The plain list, and the older template a menu came in: what it can go back to while it is being edited. */
    fun older(arrived: MenuPosterStyle): List<MenuPosterStyle> = listOf(list, arrived).distinct().filter { it !in deck }
}
