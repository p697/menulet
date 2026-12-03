package com.ziweiliu.xiaojiudan.scan

import com.ziweiliu.xiaojiudan.core.LabelLine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class ScanPolicyTest {
    @Test fun decodingPlanBoundsMemoryBeforePixelAllocation() {
        for ((width, height) in listOf(4000 to 3000, 1080 to 1920, 12000 to 8000, 1000 to 40000, 20000 to 10000)) {
            val plan = ScanImagePolicy.plan(width, height)
            val w = (width.toLong() + plan.sampleSize - 1) / plan.sampleSize
            val h = (height.toLong() + plan.sampleSize - 1) / plan.sampleSize
            assertTrue(w * h <= ScanImagePolicy.maximumPixels)
            assertTrue(maxOf(w, h) <= ScanImagePolicy.maximumEdge)
        }
        assertEquals(1, ScanImagePolicy.plan(1080, 1920).sampleSize)
        for ((width, height) in listOf(0 to 100, -1 to 50, Int.MAX_VALUE to Int.MAX_VALUE, 50001 to 100)) {
            try { ScanImagePolicy.plan(width, height); fail("Invalid dimensions accepted") } catch (_: ScanImageException) { }
        }
    }

    @Test fun duplicatesNeedTheSameImageAndSamePhysicalPosition() {
        val latin = RecognizedLine("CAMPARI", RecognitionScript.LATIN, 0, TextBounds(0.0, 0.0, 100.0, 30.0), confidence = 0.8f)
        val chinese = latin.copy(script = RecognitionScript.CHINESE, confidence = 0.95f)
        val secondBottle = latin.copy(bounds = TextBounds(200.0, 0.0, 300.0, 30.0))
        val nextImage = chinese.copy(imageIndex = 1)
        val found = RecognitionMerge.lines(listOf(latin, chinese, secondBottle, nextImage))
        assertEquals(3, found.size)
        assertEquals(0.95f, found[0].confidence)
        assertFalse(RecognitionMerge.hasAlternatives(found))
        val conflicting = chinese.copy(text = "CAMPAR")
        val alternatives = RecognitionMerge.lines(listOf(latin, conflicting))
        assertEquals(2, alternatives.size)
        assertTrue(RecognitionMerge.hasAlternatives(alternatives))
    }

    @Test fun clockwiseCornersKeepTheRotatedLabelBaseline() {
        val points = listOf(LabelLine.Point(10.0, 20.0), LabelLine.Point(10.0, 120.0), LabelLine.Point(-20.0, 120.0), LabelLine.Point(-20.0, 20.0))
        val line = RecognizedLine("GIN", RecognitionScript.LATIN, 0, corners = points).asLabelLine()
        assertEquals(points[3], line.frame?.origin)
        assertEquals(LabelLine.Point(0.0, 100.0), line.frame?.along)
        assertEquals(LabelLine.Point(30.0, 0.0), line.frame?.up)
    }

    @Test fun oldAndroidVocabularyFallbackIsExactAndLongestFirst() {
        val vocabulary = HanVocabulary(mapOf("龍舌蘭" to "龙舌兰", "白龍舌蘭" to "白龙舌兰", "絕對伏特加" to "绝对伏特加"))
        assertEquals("白龙舌兰 · 绝对伏特加", vocabulary.simplify("白龍舌蘭 · 絕對伏特加"))
        assertEquals("未收錄名稱 GIN", vocabulary.simplify("未收錄名稱 GIN"))
    }
}
