package com.ziweiliu.xiaojiudan.core

/** iOS `PlusAccess`: the whole Menulet Plus policy, shared by every screen and the repository. */
object PlusAccess {
    const val PRODUCT_ID = "com.ziweiliu.xiaojiudan.plus.lifetime"
    const val FREE_RECIPE_LIMIT = 2

    /** Only the alcohol-free collection page is locked; its drinks stay reachable from search and recipe pages. */
    fun locks(collection: MenuCollection, purchased: Boolean): Boolean = collection == MenuCollection.alcoholFree && !purchased

    /** The free tier's half of iOS `canSaveRecipe`: existing work never becomes read-only, even after a refund or import. */
    fun freeTierCanSaveRecipe(id: String, existingIDs: Set<String>): Boolean = id in existingIDs || existingIDs.size < FREE_RECIPE_LIMIT
}
