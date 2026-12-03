import Catalog
import Foundation

/// Something found on a label: a known product, or just its category.
public struct LabelMatch: Sendable, Hashable, Identifiable {
    public let ingredient: IngredientID
    /// The recognised product, or nil when only the category was read ("GIN", or "BACARDÍ" without saying which one).
    public let product: Product?
    /// The recognised line that matched, as read, so the user can sanity-check it.
    public let evidence: String
    /// Confidence in 0...1. A product the label settles scores 0.6 and up. Everything else stays below: categories, and
    /// a brand's usual bottle when the label does not say which one ("JAMESON" without "BLACK BARREL").
    public let score: Double

    public var id: IngredientID { ingredient }

    /// Whether the label settles it: offer the rest too, but leave it to the user to opt in.
    public var isConfident: Bool { score >= 0.6 }

    public init(ingredient: IngredientID, product: Product?, evidence: String, score: Double) {
        self.ingredient = ingredient
        self.product = product
        self.evidence = evidence
        self.score = score
    }
}

/// Turns text read from bottle labels into catalog ingredients.
///
/// Reading a line:
/// - Brands come from product keywords and brand names; categories from the names and aliases of ingredients that
///   come in labelled bottles. Spacing and punctuation are ignored ("JACKDANIELS", "Jiang Xiao Bai"); Latin terms
///   match whole words, Han terms match anywhere. Where readings overlap, the longest brand wins, and a brand beats
///   a category: "百加得" is Bacardi even though the catalog also lists it as a nickname of white rum.
/// - Lists of ingredients or allergens ("配料：…" and the lines it runs on to, "Contains milk") are skipped, and
///   categories used to describe something else ("BOURBON CASK", "Fine Champagne", "PORT of Shanghai") are ignored.
/// - Full names count anywhere ("London Dry Gin", "伏特加", "Bacardi"). Everyday-looking names count when they are
///   most of their line ("糖浆", "Cream", "Whisky"). Short brand words ("绝对", "J&B") and style words ("Gold") need a
///   related term on the same label: on the same line, or on one right above or below it.
///
/// Combining a photo's lines:
/// - Several products may share a brand word ("absolut": Absolut, Absolut Citron…). Their own words pick one
///   ("ABSOLUT CITRON"). Without them, the categories on the label may leave just one ("ABSOLUT" over "VODKA").
///   Failing that, a bare brand is read as the product without words of its own ("JAMESON"), or else as the category
///   the products share ("BACARDÍ" is rum), both for the user to confirm.
/// - Categories are reported alongside products, except those related to a product found ("GIN" under Bombay
///   Sapphire) and the parents of other categories.
/// - One result per ingredient, best score first.
public struct LabelMatcher: Sendable {
    public let catalog: Catalog
    private let terms: [Term]
    /// Terms by their first two characters.
    private let index: [String: [Int]]
    /// Products a bare brand word means: those whose keywords are all shared ("absolut" for Absolut, while Absolut
    /// Citron also has "absolut citron").
    private let plain: Set<Int>
    /// Long single-word Latin brand terms, which may be read with one letter wrong.
    private let forgiving: [Int]
    /// Every Latin word the catalog uses. A word that is one of these was read correctly and is never stretched
    /// into a near-miss brand ("vanilla" is not "Vanilia").
    private let knownWords: Set<String>

    public init(catalog: Catalog) {
        self.catalog = catalog
        let ingredients = catalog.ingredients.values.filter { Self.labelledKinds.contains($0.kind) }.sorted { $0.id < $1.id }
        var sources: [(raw: String, source: Source)] = []
        for (index, product) in catalog.products.enumerated() {
            sources += product.keywords.map { ($0, .keyword(index)) }
            sources += [product.brand, product.canonicalBrand, product.brandEn].map { ($0, .brand(index)) }
        }
        for ingredient in ingredients {
            sources += [ingredient.name, ingredient.canonicalName, ingredient.nameEn].map { ($0, .name(ingredient)) }
            sources += ingredient.aliases.map { ($0, .alias(ingredient)) }
        }
        // "gold" in "Gold Rum", "rye" in "Rye Whiskey": style words, not names, wherever else they appear.
        let qualifiers = Set(catalog.ingredients.values.flatMap { FoldedText($0.nameEn).words.dropLast() })

        var vocabulary = Vocabulary()
        var keywords: [Int: [String]] = [:]
        let folded = FoldedText.fold(sources.map(\.raw))
        knownWords = Set(folded.flatMap(\.words).filter { !FoldedText.isCJK($0.first ?? " ") })
        for ((_, source), text) in zip(sources, folded) where text.length >= 2 {
            let key = String(text.characters)
            switch source {
            case .keyword(let product):
                keywords[product, default: []].append(key)
                vocabulary.addBrand(text, key: key, product: product)
            case .brand(let product):
                vocabulary.addBrand(text, key: key, product: product)
            case .name(let ingredient), .alias(let ingredient):
                var standing = Self.standing(of: text, isName: source.isName, qualifiers: qualifiers)
                if Self.looseKinds.contains(ingredient.kind) { standing = min(standing, .heading) }
                vocabulary.addCategory(text, key: key, ingredient: ingredient.id, standing: standing)
            }
        }
        let terms = vocabulary.terms
        self.terms = terms
        index = Dictionary(grouping: terms.indices) { String(terms[$0].characters.prefix(2)) }
        plain = Set(keywords.filter { $0.value.allSatisfy { vocabulary.owners[$0, default: []].count > 1 } }.keys)
        forgiving = terms.indices.filter { i in
            let term = terms[i]
            guard term.isLatin, term.characters.count >= Self.forgivingLength, term.characters.allSatisfy(\.isLetter),
                  case .products = term.target else { return false }
            return true
        }
    }

    /// OCR often drops or swaps one letter of a big, stylised brand word ("CAMPAR" for CAMPARI). Words this long
    /// are rare enough that one wrong letter still identifies them; shorter ones must match exactly.
    private static let forgivingLength = 6

    /// Matches lines read from one photo whose positions are unknown, so each line is read on its own.
    public func match(_ lines: [String]) -> [LabelMatch] {
        match(lines.map { LabelLine($0) })
    }

    /// Matches the lines read from one photo.
    public func match(_ lines: [LabelLine]) -> [LabelMatch] {
        var listRunsOn = false
        let read = zip(lines, FoldedText.fold(lines.map(\.text))).map { line, text in
            let isList = listRunsOn || LabelLexicon.opensList(text)
            listRunsOn = isList && LabelLexicon.runsOn(line.text)
            return ReadLine(evidence: line.text.trimmingCharacters(in: .whitespacesAndNewlines), text: text,
                            hits: isList ? [] : hits(in: text))
        }
        // Each line with the lines right above and below it on the same label.
        var around = lines.indices.map { [$0] }
        for i in lines.indices where lines[i].frame != nil {
            for j in lines.indices where j > i && lines[i].isNear(lines[j]) {
                around[i].append(j)
                around[j].append(i)
            }
        }
        let accepted = read.indices.map { i in
            let counted = read[i].hits.filter { counts($0, on: i, around: around[i], in: read) }
            // A brand the catalog also lists as a category's nickname ("百加得" for white rum) is just the brand.
            let brands = counted.filter { productTargets(of: $0) != nil }
            return counted.filter { hit in productTargets(of: hit) != nil || !brands.contains { $0.range.overlaps(hit.range) } }
        }

        var products: [Int: Reading] = [:]
        var categories: [IngredientID: Reading] = [:]
        var shared: [(owners: [Int], hit: Hit, named: Set<IngredientID>, evidence: String)] = []
        for (i, line) in read.enumerated() {
            let named = Set(around[i].flatMap { accepted[$0].compactMap(ingredientTarget(of:)) })
            for hit in accepted[i] {
                switch terms[hit.term].target {
                case .ingredient(let id):
                    categories[id, default: Reading()].keep(0.2 + 0.3 * line.text.share(of: hit.range), line.evidence)
                case .products(let owners) where owners.count == 1:
                    products[owners[0], default: Reading()].keep(score(of: owners[0], hit, named), line.evidence)
                case .products(let owners):
                    shared.append((owners, hit, named, line.evidence))
                }
            }
        }

        // A brand word several products share. Their own words, read anywhere in the photo, settle it; else the
        // categories named around it may leave one; else it is their usual bottle or the category they share.
        let settled = Set(products.keys)
        for (owners, hit, named, evidence) in shared where settled.isDisjoint(with: owners) {
            // "LONDON DRY GIN" fits Gordon's London Dry, not Gordon's Pink, which is just gin.
            let fitting = named.isEmpty ? owners : owners.filter { product in
                named.contains(where: catalog.lineage(of: catalog.products[product].ingredient).contains)
            }
            let usual = fitting.filter(plain.contains)
            if fitting.count == 1 {
                products[fitting[0], default: Reading()].keep(score(of: fitting[0], hit, named), evidence)
            } else if usual.count == 1 {
                products[usual[0], default: Reading()].keep(Self.usualBottle, evidence)
            } else if let category = commonAncestor(of: fitting.map { catalog.products[$0].ingredient }) {
                categories[category, default: Reading()].keep(Self.sharedCategory, evidence)
            }
        }

        var matches = products.map { index, reading in
            LabelMatch(ingredient: catalog.products[index].ingredient, product: catalog.products[index],
                       evidence: reading.evidence, score: reading.score)
        }
        let branded = matches.map(\.ingredient)
        for (id, reading) in categories {
            // Already said by a product ("GIN" under Bombay Sapphire), or the parent of something more specific.
            if branded.contains(where: { related($0, id) }) { continue }
            if categories.keys.contains(where: { $0 != id && catalog.lineage(of: $0).contains(id) }) { continue }
            matches.append(LabelMatch(ingredient: id, product: nil, evidence: reading.evidence, score: reading.score))
        }

        // Best score first, ties in a stable order; then the first (best) reading of each ingredient.
        var seen = Set<IngredientID>()
        return matches
            .sorted { ($1.score, $0.ingredient, $0.product?.id ?? "") < ($0.score, $1.ingredient, $1.product?.id ?? "") }
            .filter { seen.insert($0.ingredient).inserted }
    }

    /// A brand's usual bottle, read from its bare name: likely, but for the user to confirm.
    private static let usualBottle = 0.55
    /// The category of the products sharing a brand word read on its own, as sure as a category heading.
    private static let sharedCategory = 0.5

    // MARK: - Reading a line

    /// What `text` names: the longest readings among brands, and among categories not describing something else.
    private func hits(in text: FoldedText) -> [Hit] {
        var found: [Hit] = []
        let characters = text.characters
        for start in characters.indices.dropLast() {
            let atWord = text.boundaries.contains(start)
            guard atWord || FoldedText.isCJK(characters[start]) else { continue }
            for term in index[String(characters[start...start + 1])] ?? [] {
                let candidate = terms[term]
                guard atWord || !candidate.isLatin, characters[start...].starts(with: candidate.characters) else { continue }
                var end = start + candidate.characters.count
                if candidate.isLatin, !text.boundaries.contains(end) {
                    // "Daniel's" reads as "daniels". Single category words may not take an "s": "GINS" is not gin.
                    guard candidate.takesS, end < characters.count, characters[end] == "s", text.boundaries.contains(end + 1)
                    else { continue }
                    end += 1
                }
                found.append(Hit(term: term, range: start..<end))
            }
        }
        // A long word that read as nothing exactly may be a brand with one letter misread.
        for (word, start) in zip(text.words, text.offsets) where word.count >= Self.forgivingLength - 1 {
            let range = start..<start + word.count
            guard !FoldedText.isCJK(characters[start]), !knownWords.contains(word),
                  !found.contains(where: { $0.range.overlaps(range) }) else { continue }
            let letters = Array(word)
            for term in forgiving where Self.oneEditApart(letters, terms[term].characters) {
                found.append(Hit(term: term, range: range))
            }
        }
        let brands = found.filter { productTargets(of: $0) != nil }
        let categories = found.filter { hit in
            ingredientTarget(of: hit) != nil && !LabelLexicon.describesSomethingElse(hit.range, in: text)
        }
        // "WHITE RUM" also contains "RUM", "绝对伏特加柠檬味" contains "绝对伏特加": keep the longest reading.
        func longest(_ hits: [Hit]) -> [Hit] {
            hits.filter { hit in !hits.contains { $0.range != hit.range && $0.range.covers(hit.range) } }
        }
        return longest(brands) + longest(categories)
    }

    /// Whether `a` becomes `b` by changing, adding or removing exactly one character.
    static func oneEditApart(_ a: [Character], _ b: [Character]) -> Bool {
        guard a != b, abs(a.count - b.count) <= 1 else { return false }
        var i = 0, j = 0, edits = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                i += 1
                j += 1
                continue
            }
            edits += 1
            if edits > 1 { return false }
            if a.count > b.count { i += 1 } else if a.count < b.count { j += 1 } else {
                i += 1
                j += 1
            }
        }
        return edits + (a.count - i) + (b.count - j) == 1
    }

    /// Whether `hit` on line `i` counts: anywhere, as most of its line, or with a related term nearby.
    private func counts(_ hit: Hit, on i: Int, around: [Int], in read: [ReadLine]) -> Bool {
        let supported = {
            around.contains { j in
                read[j].hits.contains { other in
                    other.term != hit.term && (j != i || !other.range.overlaps(hit.range)) && supports(other, hit)
                }
            }
        }
        return switch terms[hit.term].standing {
        case .alone: true
        case .heading: read[i].text.share(of: hit.range) > 0.5 || supported()
        case .supported: supported()
        }
    }

    /// Whether `other` says something about what `hit` names: the same product, or a related category.
    /// A different brand is never evidence for a brand.
    private func supports(_ other: Hit, _ hit: Hit) -> Bool {
        if let owners = productTargets(of: hit) {
            if let others = productTargets(of: other) { return !Set(owners).isDisjoint(with: others) }
            return owners.contains { about(other, product: $0) }
        }
        guard let id = ingredientTarget(of: hit) else { return false }
        if let id2 = ingredientTarget(of: other) { return related(id, id2) }
        return productTargets(of: other)?.contains { about(hit, product: $0) } ?? false
    }

    // MARK: - Scores and relations

    /// A product read by a word of its own: surer the longer the word, and when the label names its category too.
    private func score(of product: Int, _ hit: Hit, _ named: Set<IngredientID>) -> Double {
        let namesIt = named.contains { related($0, catalog.products[product].ingredient) }
        return min(1, 0.6 + 0.3 * specificity(of: hit) + (namesIt ? 0.1 : 0))
    }

    /// 0...1: how long the term read is, a dozen characters counting as fully specific.
    private func specificity(of hit: Hit) -> Double {
        min(1, Double(terms[hit.term].characters.count) / 12)
    }

    /// Whether category `hit` names product `index`'s ingredient at any level of specificity.
    private func about(_ hit: Hit, product index: Int) -> Bool {
        ingredientTarget(of: hit).map { related($0, catalog.products[index].ingredient) } ?? false
    }

    /// Same thing at any level of specificity: `gin` and `london_dry_gin` are related, `gin` and `vodka` are not.
    private func related(_ a: IngredientID, _ b: IngredientID) -> Bool {
        catalog.lineage(of: a).contains(b) || catalog.lineage(of: b).contains(a)
    }

    /// The most specific ingredient all of `ids` are a kind of, if any.
    private func commonAncestor(of ids: [IngredientID]) -> IngredientID? {
        guard let first = ids.first else { return nil }
        return catalog.lineage(of: first).first { ancestor in ids.allSatisfy { catalog.lineage(of: $0).contains(ancestor) } }
    }

    private func ingredientTarget(of hit: Hit) -> IngredientID? {
        if case .ingredient(let id) = terms[hit.term].target { id } else { nil }
    }

    private func productTargets(of hit: Hit) -> [Int]? {
        if case .products(let owners) = terms[hit.term].target { owners } else { nil }
    }

    // MARK: - Vocabulary

    /// Kinds that come in labelled bottles and cans. Fruit, herbs and pantry words ("lemon", "honey", "coffee") are
    /// left out: on a liquor label they describe flavour, not what is in the bottle.
    static let labelledKinds: Set<IngredientKind> = [.spirit, .liqueur, .wine, .bitters, .soda, .juice, .syrup, .tea, .dairy]

    /// Kinds whose names turn up on any label, in recipes, flavours and allergen notes ("cream", "糖浆"): they only
    /// count as a heading or with support.
    private static let looseKinds: Set<IngredientKind> = [.dairy, .syrup]

    /// What it takes for an ingredient's name or alias to count.
    private static func standing(of text: FoldedText, isName: Bool, qualifiers: Set<String>) -> Standing {
        if text.hasCJK { return text.isDistinctive ? .alone : .heading }
        if isName { return .alone }
        if text.words.count > 1 { return text.isDistinctive ? .alone : .supported }
        // A nickname ("Kahlua"), or a style word the catalog writes before names ("Gold", "Rye").
        return text.isDistinctive && !qualifiers.contains(text.words[0]) ? .heading : .supported
    }

    private enum Source {
        case keyword(Int), brand(Int), name(Ingredient), alias(Ingredient)

        var isName: Bool { if case .name = self { true } else { false } }
    }
}

/// What it takes for a term to count.
private enum Standing: Comparable {
    /// A related term nearby: short brand words ("绝对", "J&B") and style words ("Gold", "Rye").
    case supported
    /// That, or being most of its line: everyday-looking names ("糖浆", "雪碧", "Cream", "Whisky").
    case heading
    /// Nothing more: "London Dry Gin", "伏特加", "Bacardi".
    case alone
}

private struct Term {
    enum Target {
        /// The products a brand word names: one, or several sharing it.
        case products([Int])
        case ingredient(IngredientID)
    }

    let characters: [Character]
    let isLatin: Bool
    /// May be read with an extra "s" ("Daniel's" for "Daniel"): brands and multi-word terms.
    let takesS: Bool
    var standing: Standing
    var target: Target
}

/// Terms by their letters run together, so "Fever-Tree", "fever tree" and "fevertree" are one term.
private struct Vocabulary {
    private(set) var terms: [Term] = []
    /// Products sharing each brand word.
    private(set) var owners: [String: [Int]] = [:]
    private var brands: [String: Int] = [:]
    private var categories: [String: Int] = [:]

    mutating func addBrand(_ text: FoldedText, key: String, product: Int) {
        guard let existing = brands[key] else {
            brands[key] = terms.count
            owners[key] = [product]
            terms.append(Term(characters: text.characters, isLatin: !text.hasCJK, takesS: true,
                              standing: text.isDistinctive ? .alone : .supported, target: .products([product])))
            return
        }
        guard owners[key]?.contains(product) == false else { return }
        owners[key, default: []].append(product)
        terms[existing].target = .products(owners[key] ?? [])
    }

    mutating func addCategory(_ text: FoldedText, key: String, ingredient: IngredientID, standing: Standing) {
        let key = key + "\u{0}" + ingredient.rawValue
        if let existing = categories[key] {
            terms[existing].standing = max(terms[existing].standing, standing)
            return
        }
        categories[key] = terms.count
        terms.append(Term(characters: text.characters, isLatin: !text.hasCJK, takesS: text.words.count > 1,
                          standing: standing, target: .ingredient(ingredient)))
    }
}

private struct Hit {
    let term: Int
    /// Span in `FoldedText.characters`.
    let range: Range<Int>
}

/// One line of a photo, folded and searched.
private struct ReadLine {
    let evidence: String
    let text: FoldedText
    /// Brands and categories read, none on a list of ingredients.
    let hits: [Hit]
}

/// The best reading of one thing across the lines of a photo.
private struct Reading {
    private(set) var score = 0.0
    private(set) var evidence = ""

    mutating func keep(_ score: Double, _ evidence: String) {
        guard score > self.score else { return }
        self.score = score
        self.evidence = evidence
    }
}
