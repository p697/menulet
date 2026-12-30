import Catalog
import CoreText
import SwiftUI

/// Lettering for one printed page: a face for Chinese and one for Latin letters, chosen by what the words are written in and
/// not by the language of the app. Any other script keeps the face the app sets names in.
public struct MenuFace: Sendable {
    public struct Cut: Sendable {
        let name: String, scale: CGFloat
        /// `scale` evens out faces that look small or large for their size.
        public init(_ name: String, _ scale: CGFloat = 1) { (self.name, self.scale) = (name, scale) }
    }
    let han: Cut, latin: Cut
    public init(han: Cut, latin: Cut) { (self.han, self.latin) = (han, latin) }

    private func cut(_ text: String) -> Cut {
        if text.unicodeScalars.contains(where: \.properties.isIdeographic) {
            return ["zh-Hant", "ja", "ko"].contains(L10n.language) ? Cut(InkFont.bodyFamily(medium: true, large: false, bold: false)) : han
        }
        if text.unicodeScalars.allSatisfy({ $0.value < 0x250 || (0x2000...0x20CF).contains($0.value) }) { return latin }
        let own = InkFont.bodyFamily(medium: true, large: false, bold: false)
        return Cut(own.hasPrefix("LXGW") || own == InkFont.serif ? "HelveticaNeue-Bold" : own)
    }

    public func font(for text: String, size: CGFloat) -> Font {
        let cut = cut(text)
        return .custom(cut.name, fixedSize: size * cut.scale)
    }

    /// How much room `text` takes at `size`, broken into lines no wider than `width`.
    public func extent(of text: String, size: CGFloat, width: CGFloat = .greatestFiniteMagnitude) -> CGSize {
        let cut = cut(text)
        return InkFont.extent(of: text, face: cut.name, size: size * cut.scale, width: width)
    }

    /// The largest size, between `least` and `most`, at which `text` stays on one line of `width`; at `least` it wraps.
    public func size(fitting text: String, width: CGFloat, most: CGFloat, least: CGFloat) -> CGFloat {
        max(least, min(most, most * width / max(1, extent(of: text, size: most).width)))
    }
}
