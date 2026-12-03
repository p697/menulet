import Foundation

/// Label text reduced to what matters for matching.
///
/// Full-width forms are narrowed (NFKC), case and accents folded, apostrophes dropped ("Daniel's" → "daniels"), and
/// anything that is not a letter or digit becomes a gap. Latin words and runs of CJK characters end up as separate
/// `words`, so "孟买BOMBAY" splits cleanly. `characters` runs the words together: terms are matched against it, so
/// spacing and punctuation never decide a match ("JACKDANIELS", "Jiang Xiao Bai", "X.O").
struct FoldedText {
    let words: [String]
    /// Where each word starts in `characters`.
    let offsets: [Int]
    let characters: [Character]
    /// Offsets where a Latin term may start or end: between words, but not inside a run of single letters, which spell
    /// one abbreviation ("V.S.O.P" does not end "Hennessy V.S").
    let boundaries: Set<Int>
    let hasCJK: Bool

    /// `raw` folded as written. `fold(_:)` also reads Traditional Han characters as Simplified.
    init(_ raw: String) {
        let folded = raw.precomposedStringWithCompatibilityMapping
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        var words: [String] = []
        var word = ""
        var wordIsCJK = false
        for character in folded where !Self.apostrophes.contains(character) {
            guard character.isLetter || character.isNumber else {
                if !word.isEmpty { words.append(word) }
                word = ""
                continue
            }
            let isCJK = Self.isCJK(character)
            if isCJK != wordIsCJK, !word.isEmpty {
                words.append(word)
                word = ""
            }
            wordIsCJK = isCJK
            word.append(character)
        }
        if !word.isEmpty { words.append(word) }

        var offsets: [Int] = []
        var characters: [Character] = []
        for word in words {
            offsets.append(characters.count)
            characters.append(contentsOf: word)
        }
        self.words = words
        self.offsets = offsets
        self.characters = characters
        func isSingleLetter(_ word: String) -> Bool { word.count == 1 && !Self.isCJK(word.first ?? " ") }
        boundaries = Set(offsets.indices.filter { $0 == 0 || !(isSingleLetter(words[$0 - 1]) && isSingleLetter(words[$0])) }
            .map { offsets[$0] } + [characters.count])
        hasCJK = characters.contains(where: Self.isCJK)
    }

    /// Folds `raws`, reading Traditional Han characters as Simplified ("龍舌蘭" → "龙舌兰"). The ICU transform is set up
    /// afresh on every call, which costs more than converting a few words, so it runs once for the lot.
    static func fold(_ raws: [String]) -> [FoldedText] {
        var texts = raws.map { $0.split(whereSeparator: \.isNewline).joined(separator: " ") }
        let han = texts.indices.filter { texts[$0].contains(where: isCJK) }
        if !han.isEmpty,
           let simplified = han.map({ texts[$0] }).joined(separator: "\n")
               .applyingTransform(StringTransform("Hant-Hans"), reverse: false)?
               .split(separator: "\n", omittingEmptySubsequences: false),
           simplified.count == han.count {
            for (index, text) in zip(han, simplified) { texts[index] = String(text) }
        }
        return texts.map(FoldedText.init)
    }

    var length: Int { characters.count }

    /// Long enough to identify something on its own: three Han characters, or four letters.
    /// "绝对", "孟买", "J&B" and "1573" are everyday words or numbers; "百加得" and "bacardi" are not.
    var isDistinctive: Bool {
        hasCJK ? length >= 3 : characters.count(where: \.isLetter) >= 4
    }

    /// How much text `range` holds, counting each Latin word and each CJK character as one: in "HENDRICK'S GIN",
    /// "gin" is half the line, while in "Serve with tonic water and a slice of cucumber", "tonic water" is two ninths.
    func units(in range: Range<Int>) -> Int {
        zip(words, offsets).reduce(0) { count, entry in
            let (word, start) = entry
            let overlap = (start..<start + word.count).clamped(to: range)
            guard !overlap.isEmpty else { return count }
            return count + (Self.isCJK(word.first ?? " ") ? overlap.count : 1)
        }
    }

    /// How much of the text `range` fills, in 0...1.
    func share(of range: Range<Int>) -> Double { Double(units(in: range)) / Double(max(units(in: 0..<length), 1)) }

    /// Where `phrase` occurs. A Latin phrase only matches whole words; a CJK phrase matches anywhere.
    func ranges(of phrase: FoldedText) -> [Range<Int>] {
        let needle = phrase.characters
        guard !needle.isEmpty, needle.count <= length else { return [] }
        return (0...length - needle.count).compactMap { start in
            let end = start + needle.count
            guard phrase.hasCJK || (boundaries.contains(start) && boundaries.contains(end)) else { return nil }
            return characters[start..<end].elementsEqual(needle) ? start..<end : nil
        }
    }

    /// Han, kana and Hangul: scripts written without spaces between words.
    static func isCJK(_ character: Character) -> Bool {
        character.isLetter && (character.unicodeScalars.first?.value ?? 0) >= 0x2E80
    }

    private static let apostrophes: Set<Character> = ["'", "\u{2019}", "\u{2018}", "\u{02BC}", "`"]
}

extension Range<Int> {
    func covers(_ other: Range<Int>) -> Bool { lowerBound <= other.lowerBound && other.upperBound <= upperBound }
}
