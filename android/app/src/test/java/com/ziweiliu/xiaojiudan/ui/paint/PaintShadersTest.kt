package com.ziweiliu.xiaojiudan.ui.paint

import org.junit.Assert.assertEquals
import org.junit.Test

/** The shaders are only compiled on a device, where a helper written twice takes the whole page down. */
class PaintShadersTest {
    @Test fun everyFunctionIsWrittenOnce() {
        for (source in listOf(PaintShaders.DRINK, PaintShaders.COLOURS)) {
            val names = Regex("""(?m)^\s*(?:half|float)\d? (\w+)\([^)]*\) \{""").findAll(source).map { it.groupValues[1] }.toList()
            assertEquals(names.distinct(), names)
            assert("main" in names)
            assertEquals(source.count { it == '{' }, source.count { it == '}' })
        }
    }

    /** `a` is as long as the highest number that is read from it. */
    @Test fun numbersStayInsideTheirArray() {
        val length = Regex("""uniform float a\[(\d+)]""").find(PaintShaders.DRINK)!!.groupValues[1].toInt()
        val read = Regex("""\ba\[(\d+)]""").findAll(PaintShaders.DRINK.substringAfter("uniform shader")).maxOf { it.groupValues[1].toInt() }
        assertEquals(length - 1, read)
    }
}
