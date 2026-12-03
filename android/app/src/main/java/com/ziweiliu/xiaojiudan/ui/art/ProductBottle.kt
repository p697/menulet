package com.ziweiliu.xiaojiudan.ui.art

import android.content.Context
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.ziweiliu.xiaojiudan.core.Catalog
import com.ziweiliu.xiaojiudan.core.Ingredient
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.Product
import java.text.Normalizer
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The bundled bottle portraits shared with iOS (`Ink/Resources/Bottles`), decoded small and kept in memory once seen. */
internal object BottlePortraits {
    private const val FOLDER = "Bottles"
    private const val MAX_PIXELS = 256
    private var available: Set<String>? = null
    private val cache = LruCache<String, ImageBitmap>(96)

    fun has(context: Context, id: String): Boolean = (available ?: context.assets.list(FOLDER).orEmpty()
        .mapTo(mutableSetOf()) { it.removeSuffix(".webp") }.also { available = it }).contains(id)

    fun cached(id: String): ImageBitmap? = cache.get(id)

    fun load(context: Context, id: String): ImageBitmap? = cache.get(id) ?: runCatching {
        val path = "$FOLDER/$id.webp"
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.assets.open(path).use { BitmapFactory.decodeStream(it, null, bounds) }
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= MAX_PIXELS) sample *= 2
        context.assets.open(path).use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample }) }
            ?.asImageBitmap()?.also { cache.put(id, it) }
    }.getOrNull()

    /** Relative height on a shelf, as iOS `BottleArtwork.height`: a bitters bottle must not become a full-size spirit bottle. */
    fun height(id: String): Float = heights[id] ?: 1f

    /** Mirrors the iOS switch, first match wins; `BottlePortraitsTest` keeps the two in step. */
    internal val heights: Map<String, Float> = buildMap {
        listOf(
        0.82f to "hendricks cointreau roku monkey_47 woodford_reserve midori amaro_nonino",
        0.92f to "makers_mark ki_no_bi gordons_london_dry appleton_signature bulleit_bourbon bulleit_rye hibiki_harmony chivas_12 diplomatico_reserva amaro_montenegro grand_marnier drambuie",
        0.8f to "patron_silver patron_reposado don_julio_blanco don_julio_reposado hennessy_xo remy_martin_xo disaronno",
        0.7f to "chambord nikka_from_the_barrel",
        0.67f to "angostura_aromatic",
        0.45f to "yakult",
        0.56f to "yeshu_coconut",
        0.58f to "coca_cola coca_cola_zero pepsi sprite seven_up fanta_orange canada_dry_ginger_ale sanpellegrino_aranciata sanpellegrino_limonata",
        0.66f to "schweppes_tonic schweppes_ginger_ale schweppes_soda_water watsons_soda_water watsons_tonic watsons_ginger_ale angostura_orange peychauds regans_orange bitter_truth_peach fee_brothers_peach fee_brothers_old_fashion fee_brothers_aztec",
        0.72f to "fever_tree_indian_tonic fever_tree_mediterranean_tonic fever_tree_ginger_beer fever_tree_ginger_ale fever_tree_soda_water fever_tree_pink_grapefruit perrier schweppes_bitter_lemon jinro_chamisul jinro_green_grape chum_churum jiangxiaobai vita_coco",
        0.82f to "meijian choya_umeshu malfy aviation_gin",
        0.9f to "ocean_spray tropicana minute_maid_pulpy dongfangshuye_jasmine suntory_oolong moutai gentleman_jack chivas_18",
        0.58f to "mirinda",
        0.6f to "vita_lemon_tea kara_coconut_cream",
        0.66f to "angostura_cocoa schweppes_plus_c",
        0.7f to "beibingyang bingfeng xinyuanzhai telunsu",
        0.72f to "fever_tree_elderflower_tonic nescafe_silky_latte",
        0.8f to "patron_xo_cafe freenow_coconut",
        0.82f to "crown_royal bruichladdich_classic_laddie kwai_feh",
        0.85f to "royal_salute_21 genki_forest_peach genki_forest_calamansi genki_forest_cucumber genki_forest_grape kagome_tomato",
        0.9f to "singleton_12 tullamore_dew chita nikka_yoichi nikka_taketsuru pierre_ferrand_dry_curacao nongfu_c100 dongfangshuye_oolong dongfangshuye_green itoen_green_tea master_kong_iced_tea uni_president_iced_tea calpis",
        0.58f to "dr_pepper_original aw_root_beer mountain_dew_original diet_coke pepsi_zero_sugar fresca_grapefruit squirt_grapefruit strongbow",
        0.65f to "asahi_super_dry kirin_ichiban sapporo_premium",
        0.68f to "red_bull_original",
        0.72f to "guinness_draught monster_original arizona_green_tea bundaberg_ginger_beer fentimans_tonic q_tonic topo_chico orangina hatakosen_ramune",
        0.8f to "knob_creek knob_creek_rye crown_royal_regal_apple old_parr_12 cardhu_12 patron_anejo don_papa_7 mateus_rose",
        0.9f to "buchanans_12 aberlour_12 remy_martin_club camus_vsop ruinart_blanc_de_blancs pocari_sweat gatorade_lemon_lime lipton_lemon_iced_tea snapple_peach_tea evian_water fiji_water",
        0.78f to "heineken_original corona_extra budweiser_original stella_artois carlsberg_pilsner tsingtao_premium modelo_especial singha_lager tiger_lager san_miguel_pale hoegaarden_white leffe_blonde pilsner_urquell becks_original peroni_nastro_azzurro kronenbourg_1664_blanc angry_orchard",
        0.95f to "paulaner_weissbier erdinger_weissbier",
        ).forEach { (height, ids) -> ids.split(' ').forEach { putIfAbsent(it, height) } }
    }
}

/** Letters and digits only, case and accents folded: how a typed brand is compared with the catalog's names. */
private fun productNameKey(name: String) = Normalizer.normalize(name, Normalizer.Form.NFD).replace(Regex("\\p{M}+"), "")
    .lowercase().filter { it.isLetterOrDigit() }

/**
 * The catalog product a cabinet bottle's brand names, as iOS `Catalog.product(brand:ingredient:)`: exact names only, and
 * only when one product matches, so a family keyword never turns a different release into the illustrated bottle.
 */
fun Catalog.product(brand: String?, ingredient: String, words: L10n): Product? {
    val key = brand?.let(::productNameKey)?.takeIf { it.isNotEmpty() } ?: return null
    fun related(a: String, b: String) = b in lineage(a) || a in lineage(b)
    return products.filter { product ->
        related(product.ingredient, ingredient) && listOf(product.brand, words.tr(product.brand), product.brandEn).any { productNameKey(it) == key }
    }.singleOrNull()
}

/** A product's own bottle portrait when one is bundled; otherwise the ingredient's drawn vessel. */
@Composable fun ProductBottleArtwork(ingredient: Ingredient, product: Product?, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val id = product?.id?.takeIf { BottlePortraits.has(context, it) }
    if (id == null) { BottleArtwork(ingredient, modifier); return }
    val image by produceState(BottlePortraits.cached(id), id) { if (value == null) value = withContext(Dispatchers.IO) { BottlePortraits.load(context, id) } }
    Box(modifier.artCanvasBounds(.6f).clearAndSetSemantics { }, contentAlignment = Alignment.BottomCenter) {
        image?.let {
            Image(it, null, Modifier.fillMaxHeight(BottlePortraits.height(id)), contentScale = ContentScale.Fit, filterQuality = FilterQuality.High)
        }
    }
}
