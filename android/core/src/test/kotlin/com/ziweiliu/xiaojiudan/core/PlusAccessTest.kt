package com.ziweiliu.xiaojiudan.core

import kotlin.test.*

class PlusAccessTest {
    @Test fun firstTwoPersonalRecipesAreFree() {
        assertTrue(PlusAccess.freeTierCanSaveRecipe("personal_a", emptySet()))
        assertTrue(PlusAccess.freeTierCanSaveRecipe("personal_b", setOf("personal_a")))
        assertFalse(PlusAccess.freeTierCanSaveRecipe("personal_c", setOf("personal_a", "personal_b")))
    }

    @Test fun existingRecipesStayEditableOverTheLimit() {
        val imported = setOf("personal_a", "personal_b", "personal_c", "personal_d")
        assertTrue(PlusAccess.freeTierCanSaveRecipe("personal_d", imported))
        assertFalse(PlusAccess.freeTierCanSaveRecipe("personal_e", imported))
    }

    @Test fun onlyTheAlcoholFreeCollectionIsLocked() {
        assertTrue(PlusAccess.locks(MenuCollection.alcoholFree, purchased = false))
        assertFalse(PlusAccess.locks(MenuCollection.alcoholFree, purchased = true))
        assertTrue(MenuCollection.entries.filter { it != MenuCollection.alcoholFree }.none { PlusAccess.locks(it, purchased = false) })
    }
}
