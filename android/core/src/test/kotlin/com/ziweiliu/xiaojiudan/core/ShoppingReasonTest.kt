package com.ziweiliu.xiaojiudan.core

import java.util.Base64
import kotlin.test.*

class ShoppingReasonTest {
    @Test fun swiftAssociatedValueRepresentationsDecodeWithoutLosingQuantities() {
        fun swift(json: String) = "menulet:reason:v1:" + Base64.getEncoder().encodeToString(json.toByteArray())
        assertEquals(ShoppingReason.RunningLow, ShoppingReason.decode(swift("""{"runningLow":{}}""")))
        val amounts = listOf(ShoppingReason.PartyAmount.Ingredient(Amount(300.0, AmountUnit.ml)), ShoppingReason.PartyAmount.Grams(45.0), ShoppingReason.PartyAmount.Ice(2.5, 7))
        val json = """{"party":{"_0":[{"ingredient":{"_0":{"value":300,"unit":"ml"}}},{"grams":{"_0":45}},{"ice":{"kilograms":2.5,"pounds":7}}]}}"""
        assertEquals(ShoppingReason.Party(amounts), ShoppingReason.decode(swift(json)))
        assertEquals(ShoppingReason.Party(amounts), ShoppingReason.decode(ShoppingReason.Party(amounts).stored))
    }

    @Test fun recipeReferencesKeepIdentifiersAndFallbackNames() {
        val reason = ShoppingReason.Recipes(listOf(ShoppingReason.Drink("negroni", "尼格罗尼"), ShoppingReason.Drink("unknown", "Custom")), 3)
        assertEquals(reason, ShoppingReason.decode(reason.stored))
        assertEquals("为了尼格罗尼、Custom等 3 杯", reason.text(L10n("zh-Hans")))
    }

    @Test fun formattingUsesCurrentVolumeAndSystemMassUnitWithoutRewritingStoredData() {
        val party = ShoppingReason.Party(listOf(ShoppingReason.PartyAmount.Ingredient(Amount(29.5735, AmountUnit.ml)), ShoppingReason.PartyAmount.Ice(2.5, 7)))
        val before = party.stored
        assertTrue(party.text(L10n("en", ounces = true), pounds = true).contains("1 oz"))
        assertTrue(party.text(L10n("en", ounces = true), pounds = true).contains("7 lb"))
        assertTrue(party.text(L10n("zh-Hans")).contains("2.5 kg"))
        assertEquals(before, party.stored)
    }

    @Test fun customReasonsAreLiteralEvenWhenTheyMatchAPreset() {
        val custom = ShoppingReason.Custom("快用完了")
        assertEquals(custom, ShoppingReason.decode(custom.stored))
        assertEquals("快用完了", custom.text(L10n("en", mapOf("en" to mapOf("快用完了" to "Running low")))))
    }

    @Test fun malformedFutureAndNegativeReasonsRemainUnmodified() {
        listOf("menulet:reason:v1:broken", "menulet:reason:v2:future", "menulet:reason:v1:" + Base64.getEncoder().encodeToString("""{"party":{"_0":[{"grams":{"_0":-1}}]}}""".toByteArray())).forEach { value ->
            assertEquals(ShoppingReason.Custom(value), ShoppingReason.decode(value))
        }
    }
}
