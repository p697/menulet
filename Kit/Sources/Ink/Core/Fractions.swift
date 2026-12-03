import SwiftUI

extension Text {
    /// Text that may hold amounts ("1⅓ oz", "糖浆减到 ⅔ oz"). 霞鹜文楷 draws ¼ ½ ¾ but not ⅓ ⅔ ⅛, and Instrument Sans
    /// none of them, which the system would fill in from a thin face of its own. With those, every fraction is set in
    /// the hand the app writes figures in (Caveat), as 跟着调's amounts already are, so "1½" and "1⅔" in one list look
    /// alike. `size` is the text's own. Every other body face has the glyphs and is left alone.
    public init(amounts text: String, size: CGFloat, artwork: Bool = false) {
        let face = InkFont.bodyFace
        guard face.hasPrefix("LXGWWenKai") || face.hasPrefix("InstrumentSans"), text.contains(where: Self.fractions.contains) else {
            self.init(verbatim: text)
            return
        }
        var result = AttributedString(), run = ""
        func flush() {
            guard !run.isEmpty else { return }
            result += AttributedString(run)
            run = ""
        }
        for character in text {
            guard Self.fractions.contains(character) else { run.append(character); continue }
            flush()
            var fraction = AttributedString(String(character))
            // Caveat's figures are small for their size: scaled up, the fraction stands as tall as the digits beside it.
            fraction.font = artwork ? .custom(InkFont.hand, fixedSize: size * 1.2) : InkFont.hand(size * 1.2)
            result += fraction
        }
        flush()
        self.init(result)
    }

    /// The vulgar fractions amounts are written with (`Serving`).
    static let fractions: Set<Character> = ["¼", "½", "¾", "⅓", "⅔", "⅛"]
}
