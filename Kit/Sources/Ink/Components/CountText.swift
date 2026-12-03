import Catalog
import SwiftUI

/// A sentence with a count in it, such as "一共 8 杯" or "8 drinks logged". It is translated whole, in the plural form
/// for the count, so each language keeps its own word order; list the sentence under `counts` in
/// docs/localization/plurals.json (audit.py checks). The number can take its own face and colour, uses tabular figures, and rolls when
/// it changes (fades, under Reduce Motion).
public struct CountText: View {
    let template: String
    let count: Int
    let arguments: [String]
    let numberFont: Font?
    let numberColor: Color?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `{0}` in `template` is the count; `{1}`… are `arguments`, as with `L10n.count`. Without a font or colour the
    /// number takes the sentence's.
    public init(_ template: String, count: Int, _ arguments: Any..., numberFont: Font? = nil, numberColor: Color? = nil) {
        self.template = template
        self.count = count
        self.arguments = arguments.map { String(describing: $0) }
        self.numberFont = numberFont
        self.numberColor = numberColor
    }

    public var body: some View {
        sentence
            .tightPunctuation()
            // Digits roll to a new count; under Reduce Motion they fade instead.
            .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(count)))
            .animation(.snappy, value: count)
    }

    private var sentence: Text {
        let pieces = L10n.countPieces(template, count, arguments)
        var number = Text(verbatim: String(count))
        if let numberFont {
            // Hand-drawn digits lean out past their right edge: a thin space in their own size keeps the next word clear.
            let spaced = pieces.count > 1 && !pieces[1].isEmpty
            number = Text(verbatim: String(count) + (spaced ? "\u{2009}" : "")).font(numberFont)
        }
        number = number.monospacedDigit()
        if let numberColor { number = number.foregroundStyle(numberColor) }
        return pieces.dropFirst().reduce(Text(verbatim: pieces[0])) { Text("\($0)\(number)\(Text(verbatim: $1))") }
    }
}
