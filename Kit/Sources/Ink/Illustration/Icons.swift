import SwiftUI

/// Hand-drawn glyphs for tab bars and small UI, drawn in a 24 × 24 design space.
public enum InkGlyph: String, CaseIterable, Sendable {
    case tonight, cabinet, menus, journal

    func paths() -> [Path] {
        switch self {
        case .tonight:
            // A coupe, for the menu tab.
            var rim = Path()
            rim.addEllipse(in: CGRect(x: 3, y: 4, width: 18, height: 3))
            var bowl = Path()
            bowl.move(to: CGPoint(x: 3.1, y: 5.5))
            bowl.addCurve(to: CGPoint(x: 12, y: 13.2), control1: CGPoint(x: 3.7, y: 10.9), control2: CGPoint(x: 7.9, y: 13.2))
            bowl.addCurve(to: CGPoint(x: 20.9, y: 5.5), control1: CGPoint(x: 16.1, y: 13.2), control2: CGPoint(x: 20.3, y: 10.9))
            var stem = Path()
            stem.move(to: CGPoint(x: 12, y: 13.2))
            stem.addLine(to: CGPoint(x: 12, y: 20.5))
            var foot = Path()
            foot.move(to: CGPoint(x: 7.6, y: 21))
            foot.addQuadCurve(to: CGPoint(x: 16.4, y: 21), control: CGPoint(x: 12, y: 19.9))
            return [rim, bowl, stem, foot]
        case .cabinet:
            var tall = Path()
            tall.move(to: CGPoint(x: 7.6, y: 2.4))
            tall.addLine(to: CGPoint(x: 7.6, y: 7.2))
            tall.addQuadCurve(to: CGPoint(x: 4.6, y: 11.4), control: CGPoint(x: 4.6, y: 8.2))
            tall.addLine(to: CGPoint(x: 4.6, y: 21))
            tall.addLine(to: CGPoint(x: 13.2, y: 21))
            tall.addLine(to: CGPoint(x: 13.2, y: 11.4))
            tall.addQuadCurve(to: CGPoint(x: 10.2, y: 7.2), control: CGPoint(x: 13.2, y: 8.2))
            tall.addLine(to: CGPoint(x: 10.2, y: 2.4))
            tall.closeSubpath()
            var label = Path()
            label.addRect(CGRect(x: 6.2, y: 13.4, width: 5.4, height: 4.4))
            var small = Path()
            small.move(to: CGPoint(x: 16.6, y: 9.4))
            small.addLine(to: CGPoint(x: 16.6, y: 12))
            small.addQuadCurve(to: CGPoint(x: 15, y: 14.6), control: CGPoint(x: 15, y: 12.6))
            small.addLine(to: CGPoint(x: 15, y: 21))
            small.addLine(to: CGPoint(x: 20.4, y: 21))
            small.addLine(to: CGPoint(x: 20.4, y: 14.6))
            small.addQuadCurve(to: CGPoint(x: 18.8, y: 12), control: CGPoint(x: 20.4, y: 12.6))
            small.addLine(to: CGPoint(x: 18.8, y: 9.4))
            small.closeSubpath()
            return [tall, label, small]
        case .menus:
            var left = Path()
            left.move(to: CGPoint(x: 3, y: 5)); left.addLine(to: CGPoint(x: 12, y: 3))
            left.addLine(to: CGPoint(x: 12, y: 21)); left.addLine(to: CGPoint(x: 3, y: 19)); left.closeSubpath()
            var right = Path()
            right.move(to: CGPoint(x: 12, y: 3)); right.addLine(to: CGPoint(x: 21, y: 5))
            right.addLine(to: CGPoint(x: 21, y: 19)); right.addLine(to: CGPoint(x: 12, y: 21))
            var lines = Path()
            for y in [8.5, 12.0, 15.5] {
                lines.move(to: CGPoint(x: 5.5, y: y)); lines.addLine(to: CGPoint(x: 9.5, y: y - 0.8))
                lines.move(to: CGPoint(x: 14.5, y: y - 0.8)); lines.addLine(to: CGPoint(x: 18.5, y: y))
            }
            return [left, right, lines]
        case .journal:
            var book = Path()
            book.addRoundedRect(in: CGRect(x: 4.4, y: 2.8, width: 15.2, height: 18.6), cornerSize: CGSize(width: 1.6, height: 1.6))
            var spine = Path()
            spine.move(to: CGPoint(x: 7.8, y: 3))
            spine.addLine(to: CGPoint(x: 7.8, y: 21.2))
            var line1 = Path()
            line1.move(to: CGPoint(x: 10.4, y: 8))
            line1.addLine(to: CGPoint(x: 16.6, y: 8))
            var line2 = Path()
            line2.move(to: CGPoint(x: 10.4, y: 11.6))
            line2.addLine(to: CGPoint(x: 15, y: 11.6))
            return [book, spine, line1, line2]
        }
    }
}

/// Draws a glyph with the hand pen, scaled to `size`.
public struct InkGlyphView: View {
    let glyph: InkGlyph
    var lineWidth: CGFloat
    @Environment(\.inkTheme) private var theme

    public init(_ glyph: InkGlyph, lineWidth: CGFloat = 1.7) {
        self.glyph = glyph
        self.lineWidth = lineWidth
    }

    public var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 24
            let transform = CGAffineTransform(scaleX: scale, y: scale)
            var random = InkRandom(seed: InkRandom.hash(glyph.rawValue))
            let pen = Pen(width: lineWidth * scale, wobble: 0.18 * scale, wavelength: 18 * scale, taper: 2 * scale, overshoot: 0.4 * scale, pressure: 0.15)
            for path in glyph.paths() {
                context.ink(path.applying(transform), pen: pen, color: theme.ink, seed: random.next())
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
