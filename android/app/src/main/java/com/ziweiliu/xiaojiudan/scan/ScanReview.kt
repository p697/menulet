package com.ziweiliu.xiaojiudan.scan

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.CabinetItem
import kotlinx.serialization.Serializable

/** OCR evidence is immutable; review edits change the actual inventory identity, never just its label. */
@Serializable internal data class ScanReviewEntry(
    val id: String,
    val ingredient: String?,
    val brand: String = "",
    val evidence: String,
    val confirmed: Boolean,
    val selected: Boolean,
    val brandEdited: Boolean = false,
) {
    val identity: Pair<String?, String> get() = ingredient to L10n.searchKey(brand.trim())
    fun choosing(value: Ingredient) = copy(ingredient = value.id, confirmed = true, selected = true)
    fun editingBrand(value: String) = copy(brand = value, brandEdited = true)
}

@Serializable internal data class ScanReview(
    val entries: List<ScanReviewEntry> = emptyList(),
    val removed: List<String> = emptyList(),
    val originalLines: List<String> = emptyList(),
    val reviewedInput: Boolean = false,
) {
    val visible: List<ScanReviewEntry> get() = entries.filterNot { it.id in removed }
    fun edit(id: String, update: (ScanReviewEntry) -> ScanReviewEntry) = copy(entries = entries.map { if (it.id == id) update(it) else it })
    fun remove(id: String) = if (id in removed) this else copy(removed = removed + id)
    fun undoRemoval() = copy(removed = removed.dropLast(1))
    fun append(matches: List<LabelMatch>, unread: List<String>, lines: List<String>): ScanReview {
        val candidates = matches.map { match ->
            ScanReviewEntry("match:${match.ingredient}:${match.product?.id.orEmpty()}", match.ingredient, match.product?.brand.orEmpty(), match.evidence,
                confirmed = match.isConfident, selected = match.isConfident)
        } + unread.filter(String::isNotBlank).distinctBy(L10n::searchKey).map { line ->
            ScanReviewEntry("unread:${L10n.searchKey(line)}", null, evidence = line, confirmed = false, selected = false)
        }
        val existing = entries.mapTo(mutableSetOf()) { it.id }
        val updated = entries + candidates.filter { existing.add(it.id) }
        val originals = (originalLines + lines).distinct()
        require(updated.size <= 5000 && originals.size <= 5000)
        require(originals.sumOf { it.toByteArray().size.toLong() } <= 1_000_000)
        return copy(entries = updated, originalLines = originals, reviewedInput = true)
    }
    /** Resolve against today's complete catalog, including persisted custom ingredients. Unknown IDs never enter inventory. */
    fun additions(catalog: Catalog, owned: List<CabinetItem>): List<CabinetItem> {
        val identities = owned.mapTo(mutableSetOf()) { identity(it) }
        return visible.mapNotNull { row ->
            val ingredient = row.ingredient?.takeIf { catalog.ingredient(it) != null } ?: return@mapNotNull null
            if (!row.selected || !row.confirmed) return@mapNotNull null
            val brand = row.brand.trim().ifEmpty { null }
            val item = CabinetItem(ingredient, brand = brand)
            item.takeIf { identities.add(identity(it)) }
        }
    }
    companion object {
        fun identity(item: CabinetItem) = item.ingredient to L10n.searchKey(item.brand.orEmpty().trim())
        /** Keep distinct bottles of the same category across images; don't mix their spatial evidence. */
        fun mergePhotoMatches(matches: List<LabelMatch>): List<LabelMatch> = matches.sortedByDescending { it.score }
            .distinctBy { it.ingredient to (it.product?.id ?: "") }
    }
}

@Serializable internal data class ScanDraft(
    val review: ScanReview = ScanReview(),
    val mode: ScanMode = ScanMode.BOTTLE_LABELS,
    val pending: List<String> = emptyList(),
    val inputID: String = "",
    val paste: String = "",
    val camera: String? = null,
    val showPaste: Boolean = false,
    val acquiredGrants: List<String> = emptyList(),
)
