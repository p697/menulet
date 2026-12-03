package com.ziweiliu.xiaojiudan.core

import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.round

object Serving {
    const val millilitresPerOunce = 29.5735
    private const val millilitresPerTeaspoon = 4.92892
    private val barFractions = listOf(0.0 to "", 0.25 to "¼", 1.0 / 3 to "⅓", 0.5 to "½", 2.0 / 3 to "⅔", 0.75 to "¾", 1.0 to "")
    private val exactFractions = listOf(0.0 to "", 0.125 to "⅛", 0.25 to "¼", 1.0 / 3 to "⅓", 0.5 to "½", 2.0 / 3 to "⅔", 0.75 to "¾")
    fun text(amount: Amount, servings: Int = 1, ounces: Boolean = false, l10n: L10n = L10n()): String {
        val value = amount.value * servings.coerceAtLeast(1)
        if (amount.unit == AmountUnit.ml) return volume(value, ounces, l10n)
        if (amount.unit == AmountUnit.topUp) return l10n.tr("加满（约 {0}）", volume(value, ounces, l10n))
        val unit = when (amount.unit) {
            AmountUnit.drop -> "滴"; AmountUnit.scoop -> "球"; AmountUnit.cm -> "厘米"; AmountUnit.dash -> "抖"
            AmountUnit.barspoon -> "吧勺"; AmountUnit.tsp -> "茶匙"; AmountUnit.piece -> "个"; AmountUnit.slice, AmountUnit.leaf -> "片"
            AmountUnit.wedge -> "角"; AmountUnit.sprig -> "枝"; AmountUnit.pinch -> "撮"; AmountUnit.cube -> "块"
            else -> error("Volume is handled above")
        }
        return l10n.plural("{0} $unit", value, if (amount.unit in setOf(AmountUnit.drop, AmountUnit.cm)) number(value, l10n) else fraction(value, l10n))
    }
    fun volume(millilitres: Double, ounces: Boolean = false, l10n: L10n = L10n()): String {
        if (!ounces) return "${number(millilitres, l10n)} ml"
        val oz = millilitres / millilitresPerOunce
        if (oz >= 0.25) return "${barMeasure(oz).second} oz"
        val teaspoons = millilitres / millilitresPerTeaspoon
        if (teaspoons < 0.1875) return l10n.plural("{0} 茶匙", 0.125, "⅛")
        val measured = floor(teaspoons * 4 + 0.5) / 4
        return l10n.plural("{0} 茶匙", measured, fraction(measured, l10n))
    }
    fun comparison(amount: Amount, against: Amount?, ounces: Boolean = false, l10n: L10n = L10n()): String {
        val shown = text(amount, ounces = ounces, l10n = l10n)
        return if (ounces && amount.unit.isMillilitres && against != null && against.unit.isMillilitres && amount != against && shown == text(against, ounces = true, l10n = l10n))
            "$shown (${volume(amount.value, l10n = l10n)})" else shown
    }
    fun number(value: Double, l10n: L10n = L10n()): String {
        if (round(value) == value) return value.toLong().toString()
        return DecimalFormat("0.###", DecimalFormatSymbols(l10n.locale)).format(value)
    }
    fun fraction(value: Double, l10n: L10n = L10n()): String {
        val whole = floor(value)
        val glyph = exactFractions.firstOrNull { abs(whole + it.first - value) < 0.0001 }?.second ?: return number(value, l10n)
        return when { glyph.isEmpty() -> number(whole, l10n); whole == 0.0 -> glyph; else -> number(whole, l10n) + glyph }
    }
    fun barMeasure(ounces: Double): Pair<Double, String> {
        val whole = floor(ounces)
        val part = barFractions.minBy { abs(whole + it.first - ounces) }
        val total = whole.toLong() + if (part.first == 1.0) 1 else 0
        val text = if (part.second.isEmpty()) total.toString() else if (total == 0L) part.second else "$total${part.second}"
        return (whole + part.first) to text
    }
    private val inlineVolume = Regex("(?<![\\d.,])(\\d+(?:[.,]\\d+)?)\\s?(?:ml(?![A-Za-z])|مل(?!\\p{InArabic}))")
    fun inline(text: String, ounces: Boolean = false, l10n: L10n = L10n()): String = if (!ounces) text else inlineVolume.replace(text) { match ->
        val ml = match.groupValues[1].replace(',', '.').toDoubleOrNull()
        if (ml != null && ml < 500) volume(ml, true, l10n) else match.value
    }
}
