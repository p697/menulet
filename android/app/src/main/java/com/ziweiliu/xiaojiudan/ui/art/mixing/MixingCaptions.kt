package com.ziweiliu.xiaojiudan.ui.art.mixing

import com.ziweiliu.xiaojiudan.core.Amount
import com.ziweiliu.xiaojiudan.core.AmountUnit
import com.ziweiliu.xiaojiudan.core.Garnish
import com.ziweiliu.xiaojiudan.core.L10n
import com.ziweiliu.xiaojiudan.core.Method
import com.ziweiliu.xiaojiudan.core.Serving
import com.ziweiliu.xiaojiudan.ui.art.mixing.MixingStoryboard.Action
import kotlin.math.max

/**
 * Presentation copy is separate from the recipe's instructions and physical score (iOS `MixingCaptions`).
 * One ingredient keeps its label while it is measured, poured and returned.
 */
internal class MixingCaptions(board: MixingStoryboard, words: L10n) {
    data class Cue(val start: Double, val text: String)
    data class Reading(val current: Cue, val previous: Cue, val age: Double)

    val cues: List<Cue>

    init {
        val cues = mutableListOf<Cue>()
        val split = mutableMapOf<Int, Amount>()
        for ((slot, uses) in board.beats.indices.groupBy { board.beats[it].action.ingredient }) {
            val source = slot?.let { board.ingredients.getOrNull(it)?.amount } ?: continue
            if (uses.size < 2) continue
            val fractions = uses.map { (board.beats[it].action as? Action.Pour)?.portion ?: board.beats[it].quantity }
            val portions = Serving.portions(source, fractions) ?: continue
            uses.forEachIndexed { index, beat -> split[beat] = portions[index] }
        }
        for ((index, beat) in board.beats.withIndex()) {
            val item = beat.action.ingredient?.takeIf { it in board.ingredients.indices }
            val text = if (item != null) {
                val ingredient = board.ingredients[item]
                var amount = ingredient.measure
                val portion = (beat.action as? Action.Pour)?.portion ?: beat.quantity
                val original = ingredient.amount
                val poured = split[index]
                if (poured != null) {
                    val measure = Serving.text(poured, 1, words.ounces, words)
                    amount = if (poured.unit == AmountUnit.ml) words.tr("约 {0}", measure) else measure
                } else if (original?.unit == AmountUnit.topUp) {
                    amount = words.tr("加满")
                } else if (portion != 1.0 && original != null) {
                    amount = Serving.text(Amount(original.value * portion, original.unit), 1, words.ounces, words)
                } else if (portion != 1.0 && ingredient.millilitres > 0) {
                    amount = Serving.volume(ingredient.millilitres * portion, words.ounces, words)
                }
                if (words.isChinese) amount = amount.replace(" ml", " " + words.tr("毫升"))
                ingredient.name + " " + amount
            } else when (val action = beat.action) {
                Action.Prepare -> ""
                Action.Serve -> words.tr("完成")
                Action.Seal -> board.beats.drop(index + 1).firstOrNull { it.action == Action.Shake }?.caption ?: words.label(Method.shake)
                Action.Unseal -> words.tr(if (board.beats.drop(index + 1).takeWhile { it.action != Action.Seal }.any { it.action == Action.Strain }) "过滤" else "开盖")
                Action.FitStrainer -> words.tr("过滤")
                // Each beat describes only its current action. A recipe paragraph
                // can contain several earlier/later actions and belongs in the guide.
                is Action.Prep -> preparation(action.technique, words)
                Action.Chill -> preparation(if (beat.technique == Technique.warmGlass) Technique.warmGlass else Technique.chillGlass, words)
                Action.Rim -> words.tr(when {
                    Garnish.sugarRim in board.drink.garnish -> "杯口蘸糖"
                    Garnish.saltRim in board.drink.garnish -> "杯口蘸盐"
                    else -> "装饰杯口"
                })
                else -> beat.caption
            }
            if (cues.lastOrNull()?.text != text) cues += Cue(board.start(index), text)
        }
        this.cues = cues
    }

    fun cue(time: Double): Reading {
        val index = cues.indexOfLast { it.start <= time }.takeIf { it >= 0 } ?: 0
        return Reading(cues[index], cues[max(0, index - 1)], max(0.0, time - cues[index].start))
    }

    companion object {
        private fun preparation(technique: Technique, words: L10n): String = words.tr(when (technique) {
            Technique.coffeeFilter, Technique.coffeeDrip -> "萃取咖啡"
            Technique.coolAndStrain -> "放凉后过滤"
            Technique.cutFruit -> "切成小块"
            Technique.discardMeltwater -> "倒掉化出的水"
            Technique.returnPulp -> "倒回果渣"
            Technique.rinseTool -> "冲洗器具"
            Technique.simmerSpices, Technique.simmer -> "小火慢煮"
            Technique.strainSolids -> "滤掉残渣"
            Technique.swirlGlass -> "转杯润壁"
            Technique.warmMilk -> "温热牛奶"
            Technique.whipCream -> "轻打奶油"
            Technique.whipEggWhite -> "打发蛋清"
            Technique.cool -> "放凉"
            Technique.refrigerate -> "冷藏"
            Technique.soak, Technique.steep -> "浸泡"
            Technique.chillGlass -> "冰镇杯子"
            Technique.warmGlass -> "温杯"
            Technique.doubleStrain -> "双重过滤"
            Technique.alongSpoon -> "沿吧勺倒入"
            Technique.swizzle -> "提拉搅拌"
            Technique.caramelize -> "烤出焦糖"
            Technique.taste -> "尝味调整"
            Technique.peel -> "削取果皮"
            Technique.straw -> "插入吸管"
            Technique.clapHerb -> "轻拍香草"
        })
    }
}
