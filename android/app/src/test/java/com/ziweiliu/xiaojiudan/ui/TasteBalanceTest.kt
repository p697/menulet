package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.TasteFix.Verdict
import com.ziweiliu.xiaojiudan.ui.art.BalanceGeometry
import org.junit.Assert.*
import org.junit.Test

class TasteBalanceTest {
    @Test fun theIndicatedPanDropsWhileBothArmsKeepTheirLengthAndClearTheBase() {
        for (verdict in listOf(null) + Verdict.entries) {
            val tilt = BalanceGeometry.degrees(verdict)
            val left = BalanceGeometry.suspension(tilt, -1)
            val right = BalanceGeometry.suspension(tilt, 1)
            assertEquals(88f, (left - BalanceGeometry.pivot).getDistance(), .001f)
            assertEquals(88f, (right - BalanceGeometry.pivot).getDistance(), .001f)
            assertEquals(84f, left.y + right.y, .001f)
            assertTrue(left.x > 35 && right.x < 223)
            assertTrue(maxOf(left.y, right.y) + 82f < 148f)
            when (verdict) {
                Verdict.tooSour, Verdict.tooStrong -> assertTrue(left.y > right.y)
                Verdict.tooSweet -> assertTrue(right.y > left.y)
                else -> assertEquals(left.y, right.y, .001f)
            }
        }
    }
}
