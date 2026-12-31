package com.ziweiliu.xiaojiudan.ui.paint

import com.ziweiliu.xiaojiudan.core.PaintFrame
import org.junit.Assert.assertEquals
import org.junit.Test

/** The shaders are only compiled on a device, where a helper written twice takes the whole page down. */
class PaintShadersTest {
    @Test fun everyFunctionIsWrittenOnce() {
        for (source in listOf(PaintShaders.DRINK_SOURCE, PaintShaders.COLOURS)) {
            val names = Regex("""(?m)^\s*(?:half|float)\d? (\w+)\([^)]*\) \{""").findAll(source).map { it.groupValues[1] }.toList()
            assertEquals(names.distinct(), names)
            assert("main" in names)
            assertEquals(source.count { it == '{' }, source.count { it == '}' })
        }
    }

    /** `a` is as long as the highest number that is read from it, and every other array as what the frame fills it with. */
    @Test fun numbersStayInsideTheirArray() {
        val source = PaintShaders.DRINK_SOURCE
        fun length(name: String) = Regex("""uniform float4? $name\[(\d+)]""").find(source)!!.groupValues[1].toInt()
        val read = Regex("""\ba\[(\d+)]""").findAll(source).map { it.groupValues[1].toInt() }.drop(1).max()
        assertEquals(PaintFrame.COUNT, length("a"))
        assertEquals(PaintFrame.COUNT - 1, read)
        val frame = PaintFrame()
        for ((name, values) in listOf("marked" to frame.marks, "flying" to frame.drops, "fruit" to frame.fruit, "ice" to frame.ice)) assertEquals(name, values.size, length(name) * 4)
    }

    /** Packed by fours, each number is read from the place it was written to. */
    @Test fun numbersArePackedByFours() {
        val packed = PaintShaders.DRINK
        assert("uniform float4 a[21]" in packed)
        assert("float level = a[2].x, halfWidth = max(a[2].y, .001)" in packed)
        assert(Regex("""\ba\[\d+](?!\.[xyzw]\b)""").findAll(packed).count() == 1)
        // A phone compares numbers of one kind only, and knows no number called 1f.
        assert(Regex("""\df\b|\bconst\b""").find(packed) == null)
    }
}
