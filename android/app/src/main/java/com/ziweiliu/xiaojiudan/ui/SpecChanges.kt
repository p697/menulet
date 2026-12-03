package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*

internal fun specChangeText(change: SpecDiff.Change, catalog: Catalog, words: L10n): String = when (change) {
    is SpecDiff.Change.Measure -> (catalog[change.ingredient]?.let(words::ingredientName) ?: change.ingredient) + " · " +
        (change.before?.let { Serving.comparison(it, change.after, words.ounces, words) } ?: "—") + " → " +
        (change.after?.let { Serving.comparison(it, change.before, words.ounces, words) } ?: "—")
    is SpecDiff.Change.Brand -> (catalog[change.ingredient]?.let(words::ingredientName) ?: change.ingredient) + " · " + (change.before ?: "—") + " → " + (change.after ?: "—")
    is SpecDiff.Change.Preparation -> words.label(change.before) + " → " + words.label(change.after)
    is SpecDiff.Change.ServingIce -> words.label(change.before) + " → " + words.label(change.after)
}
