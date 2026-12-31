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
    /** In the order they are turned. 剪影 stays until 几何, which takes its place, can be painted. */
    val ready: List<MenuPosterStyle> = listOf(dusk, group, swatch, poem, cut, light)

    operator fun contains(style: MenuPosterStyle): Boolean = style in ready

    /** What a style looks like on this device. */
    fun shown(style: MenuPosterStyle): MenuPosterStyle = if (style.isPainting && style !in ready) list else style

    /** Every template that can be chosen, the older plain ones included. */
    val choices: List<MenuPosterStyle> get() = MenuPosterStyle.entries.filter { shown(it) == it }
}
