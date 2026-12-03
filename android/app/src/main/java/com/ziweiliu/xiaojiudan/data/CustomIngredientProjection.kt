package com.ziweiliu.xiaojiudan.data

import com.ziweiliu.xiaojiudan.core.*

/** Materialize imported parent chains before display, without changing the user's stored records. */
internal fun projectCustomIngredients(records: List<CustomIngredientRecord>, base: Catalog): List<Ingredient> {
    val source = records.associateBy { it.id }
    val made = mutableMapOf<String, Ingredient>()
    for (record in records) {
        val chain = linkedSetOf<String>()
        var cursor: String? = record.id
        while (cursor != null && cursor !in made && cursor in source) {
            require(chain.add(cursor)) { "Cyclic custom ingredient hierarchy" }
            cursor = source.getValue(cursor).parent
        }
        for (id in chain.toList().asReversed()) {
            val value = source.getValue(id)
            val parent = value.parent?.let { made[it] ?: base[it] }
            val kind = parent?.kind ?: IngredientKind.valueOf(value.kind)
            val appearance = when (kind) {
                IngredientKind.spirit -> VesselShape.tallBottle to "#D9E4DE"; IngredientKind.liqueur -> VesselShape.squatBottle to "#C7843A"
                IngredientKind.wine -> VesselShape.wineBottle to "#7A2433"; IngredientKind.bitters -> VesselShape.dasher to "#8C3B1F"
                IngredientKind.soda -> VesselShape.can to "#9CC5D6"; IngredientKind.juice -> VesselShape.carton to "#F2C14E"
                IngredientKind.syrup -> VesselShape.syrupBottle to "#D99A4E"; IngredientKind.dairy -> VesselShape.carton to "#EFE6D2"
                IngredientKind.fruit -> VesselShape.fruit to "#C5D86D"; IngredientKind.herb -> VesselShape.leaf to "#5E9B4C"
                IngredientKind.pantry -> VesselShape.jar to "#C9A27A"; IngredientKind.tea -> VesselShape.smallBottle to "#D8D28A"
            }
            made[id] = Ingredient(id, value.name, kind = kind, parent = value.parent,
                abv = value.abv ?: parent?.abv, vessel = parent?.vessel ?: appearance.first, color = parent?.color ?: appearance.second)
        }
    }
    return records.map { made.getValue(it.id) }
}
