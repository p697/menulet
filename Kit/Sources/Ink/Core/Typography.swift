import Catalog
import CoreText
import Observation
import SwiftUI
import Synchronization

/// Type roles. 霞鹜文楷 carries the hand-written menu voice in Chinese; in the Latin languages Instrument Serif sets the
/// names and titles and Instrument Sans the running text. Instrument Serif italic carries the English names, Caveat the
/// scribbled numbers. Everything scales with Dynamic Type.
public enum InkFont {
    public static let kaiMedium = "LXGWWenKaiGB-Medium"
    public static let kaiRegular = "LXGWWenKaiGB-Regular"
    public static let serifItalic = "InstrumentSerif-Italic"
    public static let serif = "InstrumentSerif-Regular"
    public static let sans = "InstrumentSans-Regular"
    static let sansBold = "InstrumentSans-Bold"
    public static let hand = "Caveat-Regular"

    /// Whether the interface is set in Instrument: the languages written in the Latin letters it draws. Vietnamese,
    /// Russian and Ukrainian need letters it lacks and keep a system face.
    public static var isLatin: Bool { latinLanguages.contains(L10n.language) }
    private static let latinLanguages: Set<String> = ["en", "de", "es", "es-419", "fr-FR", "it-IT", "pt-BR", "pt-PT", "tr"]

    /// Instrument Serif is small on its body, so names and titles set in it are drawn this much larger: the size each
    /// role asks for stays the size it looks. The hierarchy comes from size alone, as it has one weight.
    static let serifScale: CGFloat = 1.15

    /// The faces running text, and names and titles, are set in.
    public static var bodyFace: String { bodyFamily(medium: false) }
    public static var nameFace: String { bodyFamily(medium: true) }

    /// Whether the reader has text at an accessibility size. There a full-width "，" leaves most of a square empty in
    /// lines only a few characters long, so 霞鹜文楷 sets its punctuation half wide: its "Compact" faces, which carry the
    /// font's own `halt` widths (see scripts/compact-punctuation.py). Set by the app from its environment; every font
    /// reads it, so the views using them are redrawn when it changes. Sizes still follow the environment as before.
    /// The app keeps it in step with the system text size from launch; widgets leave it off.
    public static var largeText: Bool {
        get { TextSettings.shared.isLarge }
        set { TextSettings.shared.isLarge = newValue }
    }

    /// Whether the reader has turned on Bold Text, which custom faces don't follow by themselves. Every role then takes
    /// the next heavier face its script has: running text the face names use, names a bolder one where there is one.
    /// Instrument Serif has a single weight and stays; Caveat draws its figures bold. Set by the app from
    /// `legibilityWeight`, like `largeText`; widgets leave it off.
    public static var boldText: Bool {
        get { TextSettings.shared.isBold }
        set { TextSettings.shared.isBold = newValue }
    }

    /// Set while drawing artwork that has its own fixed type (share cards): it keeps full-width punctuation.
    @TaskLocal public static var artwork = false

    private static func bodyFamily(medium: Bool) -> String {
        bodyFamily(medium: medium, large: largeText && !artwork, bold: boldText && !artwork)
    }

    static func bodyFamily(medium: Bool, large: Bool, bold: Bool) -> String {
        let language = L10n.language
        if latinLanguages.contains(language) { return medium ? serif : bold ? sansBold : sans }
        // Lightest first: running text, then names and titles, then one heavier for Bold Text where the script has it.
        let faces: [String] = switch language {
        // 霞鹜文楷 GB ships no bold.
        case "zh-Hans": [kaiRegular, kaiMedium].map { $0 + (large ? "Compact" : "") }
        // The bundled GB font omits common traditional glyphs; keep one consistent native face.
        case "zh-Hant": ["PingFangTC-Regular", "PingFangTC-Semibold"]
        case "ja": ["HiraginoSans-W3", "HiraginoSans-W6", "HiraginoSans-W7"]
        case "ko": ["AppleSDGothicNeo-Regular", "AppleSDGothicNeo-SemiBold", "AppleSDGothicNeo-Bold"]
        case "th-TH": ["Thonburi", "Thonburi-Bold"]
        case "hi-IN": ["KohinoorDevanagari-Regular", "KohinoorDevanagari-Semibold"]
        case "ar": ["GeezaPro", "GeezaPro-Bold"]
        default: ["HelveticaNeue", "HelveticaNeue-Medium", "HelveticaNeue-Bold"]
        }
        return faces[min((medium ? 1 : 0) + (bold ? 1 : 0), faces.count - 1)]
    }

    /// Large page title, e.g. "今晚能调 12 杯".
    public static func display(_ size: CGFloat = 34) -> Font { name(size, relativeTo: .largeTitle) }
    /// Drink name on detail pages.
    public static func title(_ size: CGFloat = 28) -> Font { name(size, relativeTo: .title) }
    /// Section heading.
    public static func headline(_ size: CGFloat = 20) -> Font { name(size, relativeTo: .headline) }
    /// Menu item name.
    public static func item(_ size: CGFloat = 19) -> Font { name(size, relativeTo: .body) }
    public static func body(_ size: CGFloat = 16) -> Font { .custom(bodyFamily(medium: false), size: size, relativeTo: .body) }
    public static func caption(_ size: CGFloat = 13.5) -> Font { .custom(bodyFamily(medium: false), size: size, relativeTo: .caption) }
    /// English cocktail names and small serif labels.
    public static func english(_ size: CGFloat = 16) -> Font { .custom(serifItalic, size: size, relativeTo: .body) }
    /// Hand-written numbers and notes (Latin only).
    public static func hand(_ size: CGFloat = 20) -> Font {
        let font = Font.custom(hand, size: size, relativeTo: .body)
        // Caveat is a variable font: bold is its own heavier drawing, not a smeared regular.
        return boldText && !artwork ? font.weight(.bold) : font
    }
    /// A big serif figure used as a marker, e.g. the step number in 跟着调. Deliberately fixed: it doesn't grow with
    /// Dynamic Type, so the text beside it gets the room instead.
    public static func numeral(_ size: CGFloat = 76) -> Font { .custom(serif, fixedSize: size) }

    /// Names and titles: the script's medium face, or Instrument Serif drawn larger.
    private static func name(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        let face = bodyFamily(medium: true)
        return .custom(face, size: face == serif ? size * serifScale : size, relativeTo: style)
    }

    /// How much room `text` takes set in `face` at `size`, its lines as broken. For artwork laid out before it is
    /// drawn, where the text must fit whole.
    public static func extent(of text: String, face: String, size: CGFloat, width: CGFloat = .greatestFiniteMagnitude) -> CGSize {
        let font = CTFontCreateWithName(face as CFString, size, nil)
        let attributed = NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let setter = CTFramesetterCreateWithAttributedString(attributed)
        let fit = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(location: 0, length: 0), nil,
                                                              CGSize(width: width, height: .greatestFiniteMagnitude), nil)
        return CGSize(width: ceil(fit.width), height: ceil(fit.height))
    }
}

/// `InkFont.largeText` and `boldText`, observable so the views that read a font follow them, and safe to read from any
/// thread.
final class TextSettings: Observable, Sendable {
    static let shared = TextSettings()
    private let registrar = ObservationRegistrar()
    private let large = Mutex(false)
    private let bold = Mutex(false)

    var isLarge: Bool {
        get { read(\.isLarge, large) }
        set { write(\.isLarge, large, newValue) }
    }

    var isBold: Bool {
        get { read(\.isBold, bold) }
        set { write(\.isBold, bold, newValue) }
    }

    private func read(_ keyPath: KeyPath<TextSettings, Bool>, _ storage: borrowing Mutex<Bool>) -> Bool {
        registrar.access(self, keyPath: keyPath)
        return storage.withLock { $0 }
    }

    private func write(_ keyPath: KeyPath<TextSettings, Bool>, _ storage: borrowing Mutex<Bool>, _ value: Bool) {
        guard value != storage.withLock({ $0 }) else { return }
        registrar.withMutation(of: self, keyPath: keyPath) { storage.withLock { $0 = value } }
    }
}

extension Text {
    /// Keeps "，" "：" "、" to their own square. SwiftUI sets a string literal as Chinese (it is a localization key in a
    /// zh-Hans app, and that beats any environment setting), and Chinese typesetting gives 霞鹜文楷's punctuation half a
    /// square of extra space after it: a visible hole in the line. Plain strings are set without it, so write copy that
    /// has punctuation inside as `Text(verbatim:)`; use this only on a literal that interpolates other `Text`.
    public func tightPunctuation() -> Text { typesettingLanguage(.init(languageCode: L10n.isChinese ? .english : (L10n.locale.language.languageCode ?? .english))) }
}

public extension InkFont {
    static func menuBody(_ size: CGFloat) -> Font { .custom(bodyFamily(medium: false, large: false, bold: false), fixedSize: size) }
    /// Lettering cut for a sign, read from across a room: 思源宋体 in Chinese, elsewhere the face names are set in.
    private static var signFace: (name: String, scale: CGFloat) {
        let face = L10n.language == "zh-Hans" ? "NotoSerifSC-Bold" : bodyFamily(medium: true, large: false, bold: false)
        return (face, face == serif ? serifScale : 1)
    }
    static func sign(_ size: CGFloat) -> Font { .custom(signFace.name, fixedSize: size * signFace.scale) }
    /// The space a face keeps above and below its letters beyond a tight line. A plate fits the letters, not that space.
    static func signSlack(_ size: CGFloat) -> CGFloat {
        let font = CTFontCreateWithName(signFace.name as CFString, size * signFace.scale, nil)
        return max(0, CTFontGetAscent(font) + CTFontGetDescent(font) + CTFontGetLeading(font) - size * 1.14)
    }
    static func signExtent(of text: String, size: CGFloat, width: CGFloat = .greatestFiniteMagnitude) -> CGSize {
        extent(of: text, face: signFace.name, size: size * signFace.scale, width: width)
    }
    static func menuTitle(_ size: CGFloat) -> Font { .custom(bodyFamily(medium: true, large: false, bold: false), fixedSize: size) }
}
