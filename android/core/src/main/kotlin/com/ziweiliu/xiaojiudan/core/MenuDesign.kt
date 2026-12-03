package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.Serializable
import java.util.UUID

/** Original iOS schema names. Unknown enum IDs remain raw strings until the presentation layer resolves them. */
@Serializable
data class MenuDesign(
    val showsTitle: Boolean = true,
    val artStyle: String? = null,
    val longImage: Boolean = false,
    val pageCount: Int? = null,
    val textScale: Double = 1.0,
    val spacing: Double = 1.0,
    val showsStrength: Boolean = false,
    val layout: String = "alternating",
    val caption: String = "",
    val text: Map<String, Copy> = emptyMap(),
    val stickers: List<Sticker>? = null,
) {
    enum class Layout { alternating, left, right }
    enum class ArtStyle { riso, watercolor }
    val selectedLayout: Layout get() = Layout.entries.firstOrNull { it.name == layout } ?: Layout.alternating
    val selectedArtStyle: ArtStyle? get() = ArtStyle.entries.firstOrNull { it.name == artStyle }
    fun copyFor(drinkID: String): Copy? = text[drinkID] ?: text.entries.firstOrNull { it.key.equals(drinkID, true) }?.value

    @Serializable data class Copy(val name: String? = null, val note: String? = null, val illustrationOnRight: Boolean? = null)
    @Serializable data class Sticker(
        val id: String = menuUUID(), val asset: String, val page: Int, val x: Double, val y: Double,
        val size: Double = 0.2, val rotation: Double = 0.0,
    )
    val isValid: Boolean get() = textScale.isFinite() && textScale in .9..1.2 && spacing.isFinite() && spacing in .8..1.3 &&
        (pageCount == null || pageCount in 1..100) && caption.codePointCount(0, caption.length) <= 200 && text.size <= 100 &&
        text.values.all { (it.name?.length ?: 0) <= 120 && (it.note?.length ?: 0) <= 500 } &&
        (stickers?.size ?: 0) <= maximumStickers && stickers.orEmpty().map { it.id.uppercase() }.distinct().size == stickers.orEmpty().size &&
        stickers.orEmpty().all { it.asset.length <= 80 && it.page in 0..99 && it.x.isFinite() && it.y.isFinite() &&
            it.size.isFinite() && it.rotation.isFinite() && it.x in 0.0..1.0 && it.y in 0.0..1.0 && it.size in .08..0.5 && it.rotation in -180.0..180.0 }
    companion object { const val maximumStickers = 400 }
}

enum class MenuStickerAsset(val sourceName: String) {
    lime("青柠"), orange("橙子"), lemon("柠檬"), grapefruit("西柚"), mint("薄荷"), olive("橄榄"), salt("盐"),
    cherry("樱桃"), pineapple("菠萝"), rosemary("迷迭香"), cinnamon("肉桂"), coffee("咖啡"), flower("小花"),
    ice("冰块"), candle("烛光"), vase("花瓶");
    companion object { fun fromID(id: String): MenuStickerAsset? = entries.firstOrNull { it.name == id } }
}

internal fun menuUUID(): String = UUID.randomUUID().toString().uppercase()
