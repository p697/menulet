import Catalog
import Engine
import Foundation
import ImageIO
import Ink
import SwiftUI

// Pieces of the share cards. Cards are fixed-size artwork, so sizes here are absolute.
// A posted card is read by strangers, so its words are never cut off mid-sentence: copy either fits in full
// or the card picks a sparer layout that leaves it out.

/// Single-drink and journal cards are 3:4 portraits. Saved menus use their own complete content height.
/// `renderShareImage(_:theme:)` at 3× gives 1080 × 1440 px for these cards.
public enum ShareCard {
    public static let size = CGSize(width: 360, height: 480)
}

extension View {
    /// Lays out share artwork: paper, a sketched border, fixed type size (it becomes an image),
    /// and a single accessibility element describing the card.
    func shareCard(seed: UInt64, label: String) -> some View {
        modifier(ShareCardStyle(seed: seed, label: label))
    }
}

private struct ShareCardStyle: ViewModifier {
    let seed: UInt64
    let label: String
    @Environment(\.inkTheme) private var theme

    func body(content: Content) -> some View {
        content
            .padding(EdgeInsets(top: 28, leading: 28, bottom: 24, trailing: 28))
            .frame(width: ShareCard.size.width, height: ShareCard.size.height, alignment: .top)
            .background(PaperBackground())
            .overlay { HandFrame(seed: seed, color: theme.ink.opacity(0.75)).padding(12) }
            .clipped()
            .dynamicTypeSize(.large)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
    }
}

/// An editorial sign-off shared by recipe, journal and menu cards.
struct ShareSignature: View {
    @Environment(\.inkTheme) private var theme

    var body: some View {
        VStack(spacing: 10) {
            HandRule(seed: 87, color: theme.inkFaint)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                BrandWordmark(size: 23)
                Spacer(minLength: 8)
                Text(verbatim: "menulet.app")
                    .font(.custom(InkFont.sans, size: 10.5, relativeTo: .caption))
                    .foregroundStyle(theme.inkSoft)
                    .fixedSize()
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }
}

/// The journal-entry header: date in hand, a pen line, the weekday.
struct ShareDateline: View {
    let date: Date
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(ShareDate.numeric(date)).font(InkFont.hand(19))
            HandRule(seed: 91, color: theme.inkFaint)
            Text(ShareDate.weekday(date)).font(InkFont.caption(12.5))
        }
        .foregroundStyle(theme.inkSoft)
    }
}

/// The user's own note, set like a quotation in the margin. Quotation marks are kept for the user's words only.
struct ShareQuote: View {
    let text: String
    /// Shows as many lines as the space offered holds, ending in "…", instead of the whole note.
    var excerpt = false
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\u{201C}")
                .font(.custom(InkFont.serif, size: 40))
                .foregroundStyle(theme.inkFaint)
                .frame(height: 20, alignment: .top)
            Text(text)
                .font(InkFont.body(15))
                .foregroundStyle(theme.ink.opacity(0.9))
                .lineSpacing(4)
                // A note longer than this is excerpted whatever the room: the card is not a place for an essay.
                .lineLimit(8)
                .fixedSize(horizontal: false, vertical: !excerpt)
        }
    }
}

enum ShareName {
    /// A name broken into two even lines, so a wrapped one does not leave a character or a word on a line of its own:
    /// "长岛冰茶加强版" → "长岛冰茶\n加强版", "Long Island Iced Tea" → "Long Island\nIced Tea". A single word in a script
    /// written with spaces stays whole.
    static func balanced(_ name: String) -> String {
        let characters = Array(name)
        let spaces = characters.indices.filter { characters[$0] == " " }
        if spaces.isEmpty {
            // Chinese and Japanese break between any two characters; kana are not ideographs.
            guard name.unicodeScalars.contains(where: { $0.properties.isIdeographic || (0x3040...0x30FF).contains($0.value) })
            else { return name }
            let split = (characters.count + 1) / 2
            return String(characters[..<split]) + "\n" + String(characters[split...])
        }
        let longer = { (space: Int) in max(space, characters.count - space - 1) }
        let split = spaces.min { longer($0) < longer($1) } ?? spaces[0]
        return String(characters[..<split]) + "\n" + String(characters[(split + 1)...])
    }
}

/// One recipe line as printed on a card.
struct ShareIngredient {
    let name: String
    let amount: String
    let optional: Bool

    init(_ item: RecipeItem, catalog: Catalog) {
        name = catalog[item.ingredient]?.name ?? item.ingredient.rawValue
        // "加满" reads better on a card than the approximate millilitres.
        amount = item.amount.unit == .topUp ? L10n.tr("加满") : Serving.text(for: item.amount)
        optional = item.optional
    }
}

/// The recipe as menu lines: name, dotted leader, amount. The whole list steps down a size together when a name
/// is too long, and as a last resort lets that name wrap; it never drops below 12.5 pt or cuts a name short.
struct ShareRecipeList: View {
    let lines: [ShareIngredient]
    /// The most lines to print. A longer recipe prints one fewer and ends with "还有 N 样".
    var limit = Int.max
    @Environment(\.inkTheme) private var theme

    private var shown: ArraySlice<ShareIngredient> { lines.count > limit ? lines.prefix(limit - 1) : lines[...] }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            list(size: 14, wraps: false)
            list(size: 12.5, wraps: false)
            list(size: 12.5, wraps: true)
        }
    }

    private func list(size: CGFloat, wraps: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown.indices, id: \.self) { index in
                row(shown[index], size: size, wraps: wraps)
                    // Short recipes breathe a little more so the list stands as tall as the drawing beside it.
                    .padding(.vertical, lines.count <= 3 ? 6 : 3.5)
            }
            if shown.count < lines.count {
                Text(L10n.tr("还有 {0} 样", lines.count - shown.count))
                    .font(InkFont.caption(size - 1))
                    .foregroundStyle(theme.inkSoft)
                    .padding(.vertical, 3.5)
            }
        }
    }

    private func row(_ line: ShareIngredient, size: CGFloat, wraps: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            // "Optional" runs on from the name, so a wrapping line breaks between words, never inside a short name.
            name(line, size: size)
                .font(InkFont.item(size))
                .foregroundStyle(line.optional ? theme.inkSoft : theme.ink)
                .lineLimit(wraps ? 2 : 1)
                .fixedSize(horizontal: false, vertical: wraps)
                .layoutPriority(1)
            // Only the leader gives way; words keep their full width.
            LeaderDots()
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 2 }
                .frame(minWidth: 8)
                .layoutPriority(-1)
            Text(amounts: line.amount, size: size - 0.5)
                .font(InkFont.body(size - 0.5))
                .foregroundStyle(theme.ink)
                .monospacedDigit()
                .fixedSize()
        }
    }

    private func name(_ line: ShareIngredient, size: CGFloat) -> Text {
        guard line.optional else { return Text(line.name) }
        return Text("\(Text(line.name))  \(Text(L10n.tr("可省略")).font(InkFont.caption(max(11, size - 3))))")
    }
}

/// Five hand-drawn stars. Earned ones are inked solid and printed slightly off the line, like the drinks;
/// the signature and supporting text stay in ink.
struct RatingStars: View {
    let rating: Int
    var size: CGFloat = 14
    @Environment(\.inkTheme) private var theme

    var body: some View {
        HStack(spacing: size * 0.32) {
            ForEach(1...5, id: \.self) { index in
                let filled = index <= rating
                ZStack {
                    if filled {
                        StarShape().fill(theme.ink.opacity(0.85)).offset(x: size * 0.05, y: size * 0.05)
                    }
                    InkLine(pen: Pen(width: 1.1, wobble: 0.25, wavelength: 20, taper: 2, overshoot: 0, pressure: 0.2),
                            seed: UInt64(index), color: filled ? theme.ink : theme.inkFaint) { rect in StarShape().path(in: rect) }
                }
                .frame(width: size, height: size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("{0} 星", rating))
    }
}

struct StarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
        let outer = min(rect.width, rect.height) / 2
        var path = Path()
        for i in 0..<10 {
            let r = i.isMultiple(of: 2) ? outer : outer * 0.45
            let a = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// The user's photo as an instant print, taped to the page. The print and its tape are the same in either theme,
/// so everything on them uses day colours even on the chalkboard.
struct Polaroid: View {
    let image: CGImage
    /// The photo's side; the white border scales with it.
    let side: CGFloat
    /// Written on the print's margin, e.g. "21:40".
    let caption: String
    /// Sketched small in the margin for a catalog drink. A free-form entry's photo speaks for itself,
    /// and a stand-in drawing might not match it.
    let drawing: DrinkSpec?
    let portrait: String?

    @Environment(\.inkTheme) private var theme
    private static let day = InkTheme.day
    private var drawingTheme: InkTheme {
        var value = Self.day; value.artStyle = theme.artStyle; return value
    }

    var body: some View {
        VStack(spacing: 0) {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: side)
                .clipped()
            HStack(alignment: .center) {
                Text(caption).font(InkFont.hand(side * 0.13)).foregroundStyle(Self.day.ink.opacity(0.8))
                Spacer(minLength: 0)
                if let portrait, theme.artStyle == .riso {
                    FolioPlate(portrait)
                        .frame(width: side * 0.26, height: side * 0.26)
                        .environment(\.inkTheme, drawingTheme)
                } else if let drawing {
                    DrinkIllustration(drawing)
                        .frame(width: side / 6, height: side * 0.24)
                        .environment(\.inkTheme, drawingTheme)
                }
            }
            .padding(.horizontal, 2)
            .frame(width: side, height: side * 0.28)
        }
        .padding([.top, .horizontal], 8)
        .background(Self.day.shine)
        .overlay {
            InkLine(pen: .fine, seed: 61, color: Self.day.inkFaint) { rect in Path(rect.insetBy(dx: 0.5, dy: 0.5)) }
        }
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Self.day.inkFaint.opacity(0.35))
                .frame(width: side * 0.4, height: 17)
                .rotationEffect(.degrees(-5))
                .offset(y: -8)
        }
        .rotationEffect(.degrees(2.5))
    }
}

public enum SharePhoto {
    /// Decodes the user's JPEG, upright and no larger than a card needs at 3×. It is slow for a camera photo,
    /// so call it once, off the main thread, and keep the result.
    public static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 900,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

enum ShareDate {
    static func numeric(_ date: Date) -> String { L10n.date(date, template: "yMd") }
    static func time(_ date: Date) -> String { L10n.date(date, template: "jm") }
    static func weekday(_ date: Date) -> String { L10n.date(date, template: "EEEE") }
    static func spoken(_ date: Date) -> String { L10n.date(date, template: "MMMMEEEEd") }
}
