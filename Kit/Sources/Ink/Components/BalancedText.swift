import Catalog
import SwiftUI

/// Chinese text set the way a menu sets it: lines of even length that end at punctuation where they can, no character
/// or two left alone on the last line, no punctuation at the start of a line, and no name or "约 20 秒" split in two.
/// `style` sets its font and colour.
///
/// How much it can keep together depends on how many characters fit on a line, which depends on the width and the
/// text size. So it carries a few settings, from whole clauses kept on one line down to only names and punctuation,
/// and shows the first whose widest unbreakable piece fits the width it is given.
public struct BalancedText<Styled: View>: View {
    private let string: String
    private let settings: [ChineseLineBreaks.Setting]
    private let alignment: HorizontalAlignment
    private let evenLines: Bool
    private let style: (Text) -> Styled

    /// `alignment` is `.leading` or `.center`. `keeping` lists words that must stay on one line, such as ingredient names.
    /// Other languages break where the system breaks them; `evenLines` then evens out a short title's lines too.
    public init(_ string: String, alignment: HorizontalAlignment = .leading, keeping words: [String] = [], evenLines: Bool = false,
                @ViewBuilder style: @escaping (Text) -> Styled) {
        self.string = string
        settings = L10n.isChinese ? ChineseLineBreaks(string, keeping: words).settings : []
        self.alignment = alignment
        self.evenLines = evenLines
        self.style = style
    }

    public var body: some View {
        Group {
        if !L10n.isChinese {
            // Native line breaking preserves spaces, Arabic joining and each script's shaping rules.
            let text = style(Text(verbatim: string)).multilineTextAlignment(alignment == .center ? .center : .leading)
            if evenLines {
                // The same breaks at the narrowest width that keeps their number; no line is narrower than the
                // longest word. The text takes only that width, so what sits beside it can line up with its edge.
                let longest = string.components(separatedBy: " ").max { $0.count < $1.count } ?? string
                BalancedLines(alignment: alignment, hugs: true) {
                    text
                    style(Text(verbatim: longest)).hidden()
                }
            } else {
                text.fixedSize(horizontal: false, vertical: true)
            }
        } else {
        ViewThatFits(in: .horizontal) {
            ForEach(settings, id: \.self) { setting in
                BalancedLines(alignment: alignment) {
                    style(Text(setting.text))
                    // Never drawn, only measured: its width is the widest piece the setting can't break.
                    style(Text(setting.widest)).hidden()
                }
            }
        }
        }
        }
        // The word joiners stay out of what VoiceOver reads.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(string))
    }
}

/// Where a run of Chinese may break. Chinese can break between any two characters, so the text is glued with word
/// joiners where it must not: before closing punctuation, after opening punctuation, inside kept words, around spaces
/// (which become no-break spaces, keeping "约 20 秒" whole) and at either end of a clause. Each `Setting` also glues every clause up to a
/// length, longest first, so lines end at punctuation whenever a clause fits on one.
struct ChineseLineBreaks {
    struct Setting: Hashable {
        /// What to show: the string with word joiners and no-break spaces.
        let text: String
        /// The widest pieces it leaves unbreakable, one per line, to measure.
        let widest: String
    }

    let settings: [Setting]

    private static let closing = Set("，。、；：！？）」』》”’…")
    private static let opening = Set("（「『《“‘")
    private static let clauseEnds = Set("，。、；：！？")
    private static let noBreakSpace: Character = "\u{A0}"
    private static let joiner: Character = "\u{2060}"

    init(_ string: String, keeping words: [String]) {
        let characters = string.map { $0 == " " ? Self.noBreakSpace : $0 }
        let count = characters.count
        // glued[i]: no break between characters i and i + 1.
        var glued = (0..<max(count - 1, 0)).map { i in
            let a = characters[i], b = characters[i + 1]
            return Self.closing.contains(b) || Self.opening.contains(a) || a == Self.noBreakSpace || b == Self.noBreakSpace
                || (Self.isNarrow(a) && Self.isNarrow(b))
        }
        var clauses: [Range<Int>] = []
        var begin = 0
        for (i, character) in characters.enumerated() where Self.clauseEnds.contains(character) {
            clauses.append(begin..<i + 1)
            begin = i + 1
        }
        if begin < count { clauses.append(begin..<count) }
        // No clause leaves one of its characters alone at the end or the start of a line.
        for clause in clauses {
            let end = Self.clauseEnds.contains(characters[clause.upperBound - 1]) ? clause.upperBound - 1 : clause.upperBound
            guard end - clause.lowerBound >= 4 else { continue }
            glued[clause.lowerBound] = true
            glued[end - 2] = true
        }
        for word in Set(words) where word.count > 1 {
            let word = Array(word)
            var start = 0
            while start + word.count <= count {
                if characters[start..<start + word.count].elementsEqual(word) {
                    for i in start..<start + word.count - 1 { glued[i] = true }
                    start += word.count
                } else {
                    start += 1
                }
            }
        }
        let widths = clauses.map { Self.width(characters[$0]) }
        var settings: [Setting] = []
        for limit in Set(widths).sorted(by: >) + [0] {
            var kept = glued
            for (clause, width) in zip(clauses, widths) where width <= limit {
                for i in clause.dropLast() { kept[i] = true }
            }
            let setting = Self.setting(characters, glued: kept)
            if !settings.contains(setting) { settings.append(setting) }
        }
        self.settings = settings
    }

    private static func setting(_ characters: [Character], glued: [Bool]) -> Setting {
        var text = "", piece: [Character] = [], pieces: [[Character]] = []
        for (i, character) in characters.enumerated() {
            text.append(character)
            piece.append(character)
            guard i < glued.count else { continue }
            if !glued[i] {
                pieces.append(piece)
                piece = []
            } else if character != noBreakSpace, characters[i + 1] != noBreakSpace,
                      !(isNarrow(character) && isNarrow(characters[i + 1])) {
                text.append(joiner)
            }
        }
        pieces.append(piece)
        let widest = pieces.sorted { width($0) > width($1) }.prefix(2).map { String($0) }
        return Setting(text: text, widest: widest.joined(separator: "\n"))
    }

    /// Latin letters, figures and spaces: about half as wide as a Chinese character, and never broken inside a run.
    private static func isNarrow(_ character: Character) -> Bool { character.isASCII || character == noBreakSpace }

    /// Width in Chinese characters, near enough to compare pieces.
    private static func width(_ characters: some Collection<Character>) -> CGFloat {
        characters.reduce(0) { $0 + (isNarrow($1) ? 0.55 : 1) }
    }
}

/// Lays out its first subview at the narrowest width that keeps the line count the full width gives (CSS
/// `text-wrap: balance`), and never narrower than its second subview, the widest piece that can't break. Asked for its
/// ideal size, as `ViewThatFits` does, it needs only that widest piece.
struct BalancedLines: Layout {
    var alignment: HorizontalAlignment
    /// Takes only the balanced width instead of all it is offered.
    var hugs = false

    struct Cache {
        var key: CGSize?
        var width: CGFloat = 0
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let text = subviews[0], floor = subviews[1].sizeThatFits(.unspecified).width
        guard let width = proposal.width, width.isFinite else {
            return CGSize(width: floor, height: text.sizeThatFits(ProposedViewSize(width: floor, height: nil)).height)
        }
        let balanced = balancedWidth(text, within: width, floor: floor, cache: &cache)
        return CGSize(width: hugs ? balanced : width, height: text.sizeThatFits(ProposedViewSize(width: balanced, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        guard subviews.count == 2 else { return }
        let text = subviews[0], floor = subviews[1].sizeThatFits(.unspecified).width
        let width = balancedWidth(text, within: bounds.width, floor: floor, cache: &cache)
        // The balanced width is only what the lines may take. A short title is narrower, so it is centred by its own size.
        let centred = alignment == .center
        text.place(at: CGPoint(x: centred ? bounds.midX : bounds.minX, y: bounds.minY), anchor: centred ? .top : .topLeading,
                   proposal: ProposedViewSize(width: width, height: nil))
        subviews[1].place(at: bounds.origin, proposal: .unspecified)
    }

    /// Binary search to within a point: about eight measurements, remembered per width and text height.
    private func balancedWidth(_ text: LayoutSubview, within width: CGFloat, floor: CGFloat, cache: inout Cache) -> CGFloat {
        func height(_ width: CGFloat) -> CGFloat { text.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        let target = height(width)
        let key = CGSize(width: width, height: target)
        if cache.key == key { return cache.width }
        var low = max(width / 2, min(floor + 2, width)), high = width
        while high - low > 1 {
            let mid = (low + high) / 2
            if height(mid) <= target + 0.5 { high = mid } else { low = mid }
        }
        cache = Cache(key: key, width: high)
        return high
    }
}
