package com.ziweiliu.xiaojiudan.ui.art.mixing

/** Pre-chilling water is independent of recipe ingredients and leaves before the spirit is added. */
internal object MixingMeltwater {
    const val color = "#DAE8EB"
    val drain: ClosedFloatingPointRange<Double> = 0.43..0.72

    fun fraction(board: MixingStoryboard, time: Double): Double {
        val drainIndex = board.beats.indexOfFirst { it.action == MixingStoryboard.Action.Prep(Technique.discardMeltwater) }
            .takeIf { it >= 0 } ?: return 0.0
        val ice = board.beats.indices.firstOrNull { it < drainIndex && board.beats[it].action == MixingStoryboard.Action.Ice }
            ?: return 0.0
        val start = board.start(drainIndex)
        val accumulation = MixingMotionCurve.progress(time, board.start(ice) + board.beats[ice].duration * 0.8, start)
        val p = (time - start) / board.beats[drainIndex].duration
        return 0.06 * accumulation * (1 - MixingStoryboard.ease(MixingStoryboard.unit(p, drain.start, drain.endInclusive)))
    }
}
