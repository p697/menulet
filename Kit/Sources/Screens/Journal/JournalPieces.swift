import Catalog
import CoreText
import ImageIO
import Ink
import SwiftUI

// MARK: - Dates

/// Dates the way the journal writes them: Gregorian, in the user's time zone. Where the week starts is not its business:
/// the calendar page takes that from the environment (see `StickerCalendar`).
enum JournalDate {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }()

    /// One-letter day names for a week starting on `first`, counted from 1 for Sunday like `Calendar.firstWeekday`.
    static func weekdays(startingOn first: Int) -> [String] {
        let formatter = DateFormatter()
        formatter.locale = L10n.locale
        let symbols = formatter.veryShortStandaloneWeekdaySymbols!
        return Array(symbols[(first - 1)...] + symbols[..<(first - 1)])
    }

    static func monthStart(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    static func addingMonths(_ months: Int, to date: Date) -> Date {
        calendar.date(byAdding: .month, value: months, to: monthStart(date)) ?? date
    }

    static func dayStart(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    static func month(_ date: Date) -> Int { calendar.component(.month, from: date) }
    static func year(_ date: Date) -> Int { calendar.component(.year, from: date) }
    static func day(_ date: Date) -> Int { calendar.component(.day, from: date) }

    /// "五", for "星期五" / "周五".
    static func weekday(_ date: Date) -> String { L10n.date(date, template: "EEE") }

    /// "21:40"
    static func time(_ date: Date) -> String { L10n.date(date, template: "jm") }

    /// "12月24日 20:15", with the year once it is another one.
    static func moment(_ date: Date, today: Date) -> String {
        L10n.date(date, template: year(date) == year(today) ? "MMMdjm" : "yMMMdjm")
    }

    /// "10月9日 · 星期五"
    static func dayLine(_ date: Date) -> String { L10n.date(date, template: "MMMEd") }

    /// "今天" or "昨天" when the date is that close to `today`, otherwise nil.
    static func relativeDay(_ date: Date, today: Date) -> String? {
        switch calendar.dateComponents([.day], from: dayStart(date), to: dayStart(today)).day {
        case 0: L10n.tr("今天")
        case 1: L10n.tr("昨天")
        default: nil
        }
    }

    /// "October", or "October 2025" outside the current year.
    static func englishMonth(_ date: Date, today: Date) -> String {
        L10n.date(date, template: year(date) == year(today) ? "MMMM" : "yMMMM")
    }

}

// MARK: - Drawings

extension DrinkSpec {
    /// The drawing for a logged drink: its recipe, or one neutral glass for every drink the user named.
    static func journal(_ recipe: Recipe?) -> DrinkSpec { recipe.map(DrinkSpec.init) ?? .ownDrink }

    /// A drink outside the catalog. Always the same amber old fashioned, so the drawing never guesses what was in the glass.
    static let ownDrink = DrinkSpec(glass: .rocks, look: DrinkLook(colors: ["#E3B866"], opacity: 0.7, fill: 0.66),
                                    ice: .cubes, garnish: [], seed: 7)

    /// The sticker's colour: the drink's own hue, lifted to a clear pastel so pale or very dark liquids
    /// do not print as grey.
    var washHex: String {
        let rgb = RGB(hex: look.colors.last ?? "#E8D5A8")
        let high = max(rgb.r, rgb.g, rgb.b), low = min(rgb.r, rgb.g, rgb.b), chroma = high - low
        var hue = 0.0
        if chroma > 0.0001 {
            hue = switch high {
            case rgb.r: (rgb.g - rgb.b) / chroma
            case rgb.g: (rgb.b - rgb.r) / chroma + 2
            default: (rgb.r - rgb.g) / chroma + 4
            }
            hue = (hue / 6).truncatingRemainder(dividingBy: 1)
            if hue < 0 { hue += 1 }
        } else {
            hue = 0.1
        }
        let saturation = min(max(high > 0 ? chroma / high : 0, 0.55), 0.8)
        let value = 0.9
        let sector = hue * 6, f = sector - floor(sector)
        let p = value * (1 - saturation), q = value * (1 - saturation * f), t = value * (1 - saturation * (1 - f))
        let (r, g, b) = switch Int(sector) % 6 {
        case 0: (value, t, p)
        case 1: (q, value, p)
        case 2: (p, value, t)
        case 3: (p, q, value)
        case 4: (t, p, value)
        default: (value, p, q)
        }
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

/// A miniature from the album, or a custom glass over its own colour.
struct DrinkSticker: View {
    /// Nil draws an empty glass on a blank sticker: nothing has been named yet.
    let spec: DrinkSpec?
    var portrait: String?
    var tilt: Double = 0
    /// A paper edge around the colour, for stickers pressed onto a photo rather than the page.
    var backed = false
    @Environment(\.inkTheme) private var theme

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                if backed {
                    // Paper shade with a hairline edge, so at night it sits on the photo instead of punching a hole in it.
                    Circle()
                        .fill(theme.paperShade)
                        .overlay { Circle().strokeBorder(theme.inkFaint, lineWidth: 0.75) }
                        .frame(width: side + 8, height: side + 8)
                }
                if let portrait {
                    FolioPlate(portrait).frame(width: side * 1.08, height: side * 1.08)
                } else {
                    PortraitLight(hex: spec?.washHex ?? "#CFC6B8")
                        .frame(width: side, height: side)
                    Group {
                        if let spec { DrinkIllustration(spec) } else { JournalEmptyGlass() }
                    }
                    .frame(height: side * 0.94)
                    .offset(y: -side * 0.02)
                }
            }
            .rotationEffect(.degrees(tilt))
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityHidden(true)
    }
}

/// The user's own photo, decoded off the main thread at the size it is shown. Paper shade stands in until it is ready.
struct JournalPhoto: View {
    let data: Data
    /// Stable identity for the cache, such as the entry's id.
    let id: String
    /// Longest side to decode, in points.
    let side: CGFloat
    var contentMode: ContentMode = .fill
    @State private var loaded: CGImage?
    @Environment(\.displayScale) private var displayScale
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let pixels = Int((side * displayScale).rounded(.up))
        let key = JournalPhotos.key(id: id, data: data, pixels: pixels)
        // ImageRenderer cannot wait for a task, so static renders decode in place.
        let image = JournalPhotos.cached(key) ?? (isStatic ? JournalPhotos.decode(data, key: key, maxPixels: pixels) : loaded)
        ZStack {
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if contentMode == .fill {
                theme.paperShade
            }
        }
        .task(id: key) {
            guard !isStatic, JournalPhotos.cached(key) == nil else { return }
            loaded = await JournalPhotos.load(data, key: key, maxPixels: pixels)
        }
    }
}

/// Decoded photos, kept in memory for scrolling back and for theme changes that redraw every row.
enum JournalPhotos {
    private final class Box {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    nonisolated(unsafe) private static let images: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.totalCostLimit = 48 << 20
        return cache
    }()

    nonisolated(unsafe) private static let ratios = NSCache<NSString, NSNumber>()

    /// The byte count stands in for the content, so a replaced photo gets a new key without hashing megabytes.
    static func key(id: String, data: Data, pixels: Int) -> String { "\(id)|\(data.count)|\(pixels)" }

    static func cached(_ key: String) -> CGImage? { images.object(forKey: key as NSString)?.image }

    @concurrent static func load(_ data: Data, key: String, maxPixels: Int) async -> CGImage? {
        decode(data, key: key, maxPixels: maxPixels)
    }

    /// Downsampled decode: a 12-megapixel photo never gets inflated just to fill a thumbnail.
    static func decode(_ data: Data, key: String, maxPixels: Int) -> CGImage? {
        if let hit = cached(key) { return hit }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        images.setObject(Box(image), forKey: key as NSString, cost: image.bytesPerRow * image.height)
        return image
    }

    /// Whether the photo is wider than tall once its orientation is applied. Reads the header only.
    static func isLandscape(_ data: Data, id: String) -> Bool {
        let key = "\(id)|\(data.count)" as NSString
        if let hit = ratios.object(forKey: key) { return hit.doubleValue > 1 }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0 else { return false }
        // EXIF orientations 5–8 are rotated a quarter turn.
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let ratio = orientation >= 5 ? height / width : width / height
        ratios.setObject(NSNumber(value: ratio), forKey: key)
        return ratio > 1
    }
}

/// Four paper corners holding a photo onto the page, as in an old album.
struct PhotoCorners: View {
    var color: Color
    var size: CGFloat = 16
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Canvas { context, canvas in
            let corners: [(CGPoint, CGFloat, CGFloat)] = [
                (CGPoint(x: 0, y: 0), 1, 1),
                (CGPoint(x: canvas.width, y: 0), -1, 1),
                (CGPoint(x: canvas.width, y: canvas.height), -1, -1),
                (CGPoint(x: 0, y: canvas.height), 1, -1),
            ]
            for (index, (corner, dx, dy)) in corners.enumerated() {
                var mount = Path()
                mount.move(to: CGPoint(x: corner.x - dx * 2, y: corner.y - dy * 2))
                mount.addLine(to: CGPoint(x: corner.x + dx * size, y: corner.y - dy * 2))
                mount.addLine(to: CGPoint(x: corner.x - dx * 2, y: corner.y + dy * size))
                mount.closeSubpath()
                context.fill(mount, with: .color(color))
                context.grain(in: mount, bounds: CGRect(origin: .zero, size: canvas), strength: 0.5, night: theme.isNight)
                context.ink(mount, pen: .fine, color: color, seed: UInt64(index + 1))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Ruled paper

/// Lets text sit on hand-ruled notebook lines. The text gets extra line spacing so every line lands on a rule.
struct RuledPaper: ViewModifier {
    var minLines = 1
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 17
    @Environment(\.inkTheme) private var theme

    /// Matches `InkFont.body(17)`, which scales with the same text style.
    static var font: Font { InkFont.body(17) }

    func body(content: Content) -> some View {
        let font = CTFontCreateWithName(InkFont.bodyFace as CFString, fontSize, nil)
        let ascent = CTFontGetAscent(font)
        let lineHeight = ascent + CTFontGetDescent(font) + CTFontGetLeading(font)
        let pitch = (fontSize * 1.85).rounded()
        // Clear of the strokes that dip below the baseline, in a text field too, which sets its words a touch lower.
        let gap = CTFontGetDescent(font) + 1.5
        // The first rule sits just under the first line's baseline, worked out from the font: a text field doesn't
        // report its baseline, and lining up with what it reports put the rule through the words.
        let firstRule = ascent + gap
        content
            .font(Self.font)
            .lineSpacing(pitch - lineHeight)
            .frame(minHeight: pitch * CGFloat(minLines - 1) + lineHeight, alignment: .topLeading)
            // Room under the last line for its rule.
            .padding(.bottom, max(firstRule + 1 - lineHeight, 0))
            .background(alignment: .topLeading) {
                RuledLines(pitch: pitch, gap: firstRule, color: theme.inkFaint.opacity(theme.isNight ? 0.9 : 0.75))
            }
    }
}

/// Rules start `gap` below the top and repeat every `pitch` while they fit.
struct RuledLines: View {
    let pitch: CGFloat
    let gap: CGFloat
    let color: Color

    var body: some View {
        Canvas { context, size in
            let pen = Pen(width: 0.9, wobble: 0.45, wavelength: 90, taper: 12, overshoot: 0, pressure: 0.2)
            var y = gap
            var seed: UInt64 = 71
            while y < size.height {
                var rule = Path()
                rule.move(to: CGPoint(x: 0, y: y))
                rule.addLine(to: CGPoint(x: size.width, y: y))
                context.ink(rule, pen: pen, color: color, seed: seed)
                y += pitch
                seed &+= 1
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    func ruledPaper(minLines: Int = 1) -> some View { modifier(RuledPaper(minLines: minLines)) }
}

// MARK: - Layout

// MARK: - Controls

/// A bare ink icon with the full 44-point target. Disabled icons fade like pencil.
struct InkIconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 17
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(theme.ink.opacity(isEnabled ? 1 : 0.25))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Lazy in the app; laid out flat for static renders, which cannot draw lazy stacks.
struct JournalStack<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.isStaticRender) private var isStatic

    var body: some View {
        if isStatic {
            VStack(alignment: .leading, spacing: 0) { content }
        } else {
            LazyVStack(alignment: .leading, spacing: 0) { content }
        }
    }
}
