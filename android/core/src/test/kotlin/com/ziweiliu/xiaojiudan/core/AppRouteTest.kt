package com.ziweiliu.xiaojiudan.core

import org.junit.Assert.*
import org.junit.Test

class AppRouteTest {
    @Test fun documentedRoutesPreserveDestinationAndSnapshotIdentity() {
        assertEquals(AppRoute.Tab("menu", "tonight"), AppRoute.parse("xiaojiudan://tab/tonight"))
        assertEquals(AppRoute.Drink("negroni", true), AppRoute.parse("xiaojiudan://follow/negroni"))
        assertEquals(AppRoute.Drink("personal_ABC-123"), AppRoute.parse("xiaojiudan://recipe/personal_ABC-123"))
        assertEquals(AppRoute.Drink("daiquiri"), AppRoute.parse("https://menulet.app/r/daiquiri?utm_source=share"))
    }
    @Test fun unrelatedHostsSchemesMalformedAndAmbiguousPathsDoNotNavigate() {
        listOf("https://other.app/r/negroni", "http://menulet.app/r/negroni", "https://menulet.app@other.app/r/negroni",
            "https://menulet.app/r/../../negroni", "https://menulet.app:443/r/negroni", "xiaojiudan://tab/unknown",
            "xiaojiudan://recipe/%2Fnegroni", "xiaojiudan://recipe/negroni/more", "https://menulet.app/r/%", "not a uri").forEach { assertNull(it, AppRoute.parse(it)) }
    }
    @Test fun unknownAndSubregionalAgesKeepGenericConfirmation() {
        assertEquals(21, Market.drinkingAge("US")); assertEquals(20, Market.drinkingAge("JP")); assertEquals(19, Market.drinkingAge("KR"))
        assertEquals(18, Market.drinkingAge("cn")); listOf(null, "", "001", "419", "CA", "IN", "AE").forEach { assertNull(Market.drinkingAge(it)) }
    }
}
