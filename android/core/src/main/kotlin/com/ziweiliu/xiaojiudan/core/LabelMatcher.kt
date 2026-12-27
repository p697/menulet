package com.ziweiliu.xiaojiudan.core

import kotlin.math.abs

data class LabelMatch(val ingredient: String, val product: Product?, val evidence: String, val score: Double) {
    val id: String get() = ingredient
    val isConfident: Boolean get() = score >= 0.6
}

/** Offline label semantics. Supply the platform's Hant–Hans transform for Traditional Chinese input. */
class LabelMatcher(val catalog: Catalog, internal val l10n: L10n = L10n(), private val simplifyHan: (String) -> String = { it }) {
    internal val listWords by lazy { ListWords(this) }
    private enum class Standing { supported, heading, alone }
    private data class Term(val characters: String, val isLatin: Boolean, val takesS: Boolean, var standing: Standing,
                            var products: List<Int>? = null, val ingredient: String? = null)
    private data class Hit(val term: Int, val span: TextSpan)
    private data class ReadLine(val evidence: String, val text: FoldedText, val hits: List<Hit>)
    private data class Reading(var score: Double = 0.0, var evidence: String = "") {
        fun keep(score: Double, evidence: String) { if (score > this.score) { this.score = score; this.evidence = evidence } }
    }
    private val terms = mutableListOf<Term>()
    private val index: Map<String, List<Int>>
    private val plain: Set<Int>
    private val forgiving: List<Int>
    private val knownWords: Set<String>
    internal fun fold(raw: String): FoldedText = FoldedText(simplifyHan(raw.replace(lineBreak, " ")))
    init {
        val brands = mutableMapOf<String, Int>(); val categories = mutableMapOf<String, Int>()
        val owners = mutableMapOf<String, MutableList<Int>>(); val keywords = mutableMapOf<Int, MutableList<String>>()
        val known = mutableSetOf<String>()
        val qualifiers = catalog.ingredients.values.flatMap { FoldedText(it.nameEn).words.dropLast(1) }.toSet()
        fun registerWords(text: FoldedText) { known += text.words.filter { !FoldedText.isCJK(it.first()) } }
        fun brand(raw: String, product: Int, keyword: Boolean) {
            val text = fold(raw); registerWords(text)
            if (text.length < 2) return
            val key = text.characters
            if (keyword) keywords.getOrPut(product) { mutableListOf() }.add(key)
            val existing = brands[key]
            if (existing == null) {
                brands[key] = terms.size; owners[key] = mutableListOf(product)
                terms += Term(text.characters, !text.hasCJK, true, if (text.isDistinctive) Standing.alone else Standing.supported, products = listOf(product))
            } else if (product !in owners[key].orEmpty()) {
                owners.getValue(key).add(product); terms[existing].products = owners.getValue(key).toList()
            }
        }
        catalog.products.forEachIndexed { index, product ->
            product.keywords.forEach { brand(it, index, true) }
            listOf(l10n.tr(product.brand), product.brand, product.brandEn).forEach { brand(it, index, false) }
        }
        catalog.ingredients.values.filter { it.kind in labelledKinds }.sortedBy { it.id }.forEach { ingredient ->
            val sources = listOf(l10n.ingredientName(ingredient), ingredient.name, ingredient.nameEn).map { it to true } + ingredient.aliases.map { it to false }
            sources.forEach { (raw, isName) ->
                val text = fold(raw); registerWords(text)
                if (text.length < 2) return@forEach
                var standing = when {
                    text.hasCJK -> if (text.isDistinctive) Standing.alone else Standing.heading
                    isName -> Standing.alone
                    text.words.size > 1 -> if (text.isDistinctive) Standing.alone else Standing.supported
                    text.isDistinctive && text.words.first() !in qualifiers -> Standing.heading
                    else -> Standing.supported
                }
                if (ingredient.kind in setOf(IngredientKind.dairy, IngredientKind.syrup)) standing = minOf(standing, Standing.heading)
                val key = text.characters + "\u0000" + ingredient.id
                val existing = categories[key]
                if (existing == null) {
                    categories[key] = terms.size; terms += Term(text.characters, !text.hasCJK, text.words.size > 1, standing, ingredient = ingredient.id)
                } else terms[existing].standing = maxOf(terms[existing].standing, standing)
            }
        }
        knownWords = known
        index = terms.indices.groupBy { terms[it].characters.take(2) }
        plain = keywords.filter { (_, words) -> words.all { owners[it].orEmpty().size > 1 } }.keys
        forgiving = terms.indices.filter { terms[it].let { term -> term.isLatin && term.characters.length >= 6 && term.characters.all { it.isLetter() } && term.products != null } }
    }
    fun match(lines: List<String>): List<LabelMatch> = matchLabels(lines.map(::LabelLine))
    fun matchLabels(lines: List<LabelLine>): List<LabelMatch> {
        checkInput(lines.map { it.text })
        var listRunsOn = false
        val read = lines.map { line ->
            val text = fold(line.text); val isList = listRunsOn || LabelLexicon.opensList(text)
            listRunsOn = isList && LabelLexicon.runsOn(line.text)
            ReadLine(line.text.trim(), text, if (isList) emptyList() else hits(text))
        }
        val around = lines.indices.map { mutableListOf(it) }
        lines.indices.filter { lines[it].frame != null }.forEach { i ->
            for (j in i + 1 until lines.size) if (lines[i].isNear(lines[j])) { around[i] += j; around[j] += i }
        }
        val accepted = read.indices.map { i ->
            val counted = read[i].hits.filter { counts(it, i, around[i], read) }
            val brands = counted.filter { terms[it.term].products != null }
            counted.filter { hit -> terms[hit.term].products != null || brands.none { it.span.overlaps(hit.span) } }
        }
        data class Shared(val owners: List<Int>, val hit: Hit, val named: Set<String>, val evidence: String)
        val products = mutableMapOf<Int, Reading>(); val categories = mutableMapOf<String, Reading>(); val shared = mutableListOf<Shared>()
        read.forEachIndexed { i, line ->
            val named = around[i].flatMap { accepted[it].mapNotNull { hit -> terms[hit.term].ingredient } }.toSet()
            accepted[i].forEach { hit ->
                val term = terms[hit.term]; val owners = term.products
                if (term.ingredient != null) categories.getOrPut(term.ingredient) { Reading() }.keep(0.2 + 0.3 * line.text.share(hit.span), line.evidence)
                else if (owners?.size == 1) products.getOrPut(owners[0]) { Reading() }.keep(score(owners[0], hit, named), line.evidence)
                else if (owners != null) shared += Shared(owners, hit, named, line.evidence)
            }
        }
        val settled = products.keys.toSet()
        shared.filter { it.owners.none(settled::contains) }.forEach { (owners, hit, named, evidence) ->
            val fitting = if (named.isEmpty()) owners else owners.filter { product -> named.any { it in catalog.lineage(catalog.products[product].ingredient) } }
            val usual = fitting.filter { it in plain }
            when {
                fitting.size == 1 -> products.getOrPut(fitting[0]) { Reading() }.keep(score(fitting[0], hit, named), evidence)
                usual.size == 1 -> products.getOrPut(usual[0]) { Reading() }.keep(0.55, evidence)
                else -> commonAncestor(fitting.map { catalog.products[it].ingredient })?.let { categories.getOrPut(it) { Reading() }.keep(0.5, evidence) }
            }
        }
        val matches = products.map { (index, reading) -> LabelMatch(catalog.products[index].ingredient, catalog.products[index], reading.evidence, reading.score) }.toMutableList()
        val branded = matches.map { it.ingredient }
        categories.forEach { (id, reading) ->
            if (branded.none { related(it, id) } && categories.keys.none { it != id && id in catalog.lineage(it) }) matches += LabelMatch(id, null, reading.evidence, reading.score)
        }
        return matches.sortedWith(compareByDescending<LabelMatch> { it.score }.thenBy { it.ingredient }.thenBy { it.product?.id ?: "" }).distinctBy { it.ingredient }
    }
    private fun hits(text: FoldedText): List<Hit> {
        val found = mutableListOf<Hit>(); val characters = text.characters
        for (start in 0 until (characters.length - 1).coerceAtLeast(0)) {
            val atWord = start in text.boundaries
            if (!atWord && !FoldedText.isCJK(characters[start])) continue
            for (term in index[characters.substring(start, start + 2)].orEmpty()) {
                val candidate = terms[term]
                if ((!atWord && candidate.isLatin) || !characters.startsWith(candidate.characters, start)) continue
                var end = start + candidate.characters.length
                if (candidate.isLatin && end !in text.boundaries) {
                    if (!candidate.takesS || end >= characters.length || characters[end] != 's' || end + 1 !in text.boundaries) continue
                    end++
                }
                found += Hit(term, TextSpan(start, end))
            }
        }
        text.words.zip(text.offsets).filter { it.first.length >= 5 }.forEach { (word, start) ->
            val range = TextSpan(start, start + word.length)
            if (!FoldedText.isCJK(characters[start]) && word !in knownWords && found.none { it.span.overlaps(range) })
                forgiving.filter { oneEditApart(word, terms[it].characters) }.forEach { found += Hit(it, range) }
        }
        val brands = found.filter { terms[it.term].products != null }
        val categories = found.filter { terms[it.term].ingredient != null && !LabelLexicon.describesSomethingElse(it.span, text) }
        fun longest(hits: List<Hit>): List<Hit> = hits.filter { hit -> hits.none { it.span != hit.span && it.span.covers(hit.span) } }
        return longest(brands) + longest(categories)
    }
    private fun counts(hit: Hit, i: Int, around: List<Int>, read: List<ReadLine>): Boolean {
        fun supported(): Boolean = around.any { j -> read[j].hits.any { other -> other.term != hit.term && (j != i || !other.span.overlaps(hit.span)) && supports(other, hit) } }
        return when (terms[hit.term].standing) { Standing.alone -> true; Standing.heading -> read[i].text.share(hit.span) > 0.5 || supported(); Standing.supported -> supported() }
    }
    private fun supports(other: Hit, hit: Hit): Boolean {
        val target = terms[hit.term]; val support = terms[other.term]
        if (target.products != null) return if (support.products != null) target.products!!.any { it in support.products!! } else target.products!!.any { about(other, it) }
        val id = target.ingredient ?: return false
        return if (support.ingredient != null) related(id, support.ingredient) else support.products?.any { about(hit, it) } ?: false
    }
    private fun score(product: Int, hit: Hit, named: Set<String>): Double = minOf(1.0, 0.6 + 0.3 * minOf(1.0, terms[hit.term].characters.length / 12.0) + if (named.any { related(it, catalog.products[product].ingredient) }) 0.1 else 0.0)
    private fun about(hit: Hit, product: Int): Boolean = terms[hit.term].ingredient?.let { related(it, catalog.products[product].ingredient) } ?: false
    internal fun related(a: String, b: String): Boolean = b in catalog.lineage(a) || a in catalog.lineage(b)
    private fun commonAncestor(ids: List<String>): String? = ids.firstOrNull()?.let { first -> catalog.lineage(first).firstOrNull { ancestor -> ids.all { ancestor in catalog.lineage(it) } } }
    companion object {
        private val lineBreak = Regex("\\R")
        val labelledKinds = setOf(IngredientKind.spirit, IngredientKind.liqueur, IngredientKind.wine, IngredientKind.bitters, IngredientKind.soda, IngredientKind.juice, IngredientKind.syrup, IngredientKind.tea, IngredientKind.dairy)
        /** Reject an oversized batch whole, instead of treating a silently cut list as complete. */
        internal fun checkInput(lines: List<String>) {
            require(lines.size <= 5000 && lines.sumOf { it.toByteArray(Charsets.UTF_8).size.toLong() } <= 1_000_000) { "Recognition text exceeds 5,000 lines or 1 MB" }
        }
        fun oneEditApart(a: String, b: String): Boolean {
            if (a == b || abs(a.length - b.length) > 1) return false
            var i = 0; var j = 0; var edits = 0
            while (i < a.length && j < b.length) {
                if (a[i] == b[j]) { i++; j++; continue }
                if (++edits > 1) return false
                if (a.length > b.length) i++ else if (a.length < b.length) j++ else { i++; j++ }
            }
            return edits + a.length - i + b.length - j == 1
        }
    }
}
