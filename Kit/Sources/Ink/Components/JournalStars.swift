import Catalog
import SwiftUI

/// Read-only hand-drawn star rating. Earned stars are inked solid, the rest stay faint outlines.
public struct JournalStars: View {
    let rating: Int
    let size: CGFloat
    @Environment(\.inkTheme) private var theme

    public init(rating: Int, size: CGFloat = 14) {
        self.rating = min(max(rating, 0), 5)
        self.size = size
    }

    public var body: some View {
        HStack(spacing: size * 0.2) {
            ForEach(1...5, id: \.self) { index in
                HandStar(filled: index <= rating, outline: theme.inkFaint, seed: UInt64(index))
                    .frame(width: size, height: size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(JournalStars.label(for: rating))
    }

    static func label(for rating: Int) -> String { rating == 0 ? L10n.tr("未评分") : L10n.tr("{0} 颗星", rating) }
}

/// Five stars you can tap, like inking them in a notebook. Tapping the highest inked star again clears the rating.
public struct JournalStarPicker: View {
    @Binding var rating: Int
    let size: CGFloat
    @Environment(\.inkTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(rating: Binding<Int>, size: CGFloat = 32) {
        _rating = rating
        self.size = size
    }

    public var body: some View {
        // Stored ratings outside 1–5 (imports, old data) draw as the nearest valid one.
        let rating = min(max(rating, 0), 5)
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { index in
                Button { self.rating = rating == index ? 0 : index } label: {
                    HandStar(filled: index <= rating, outline: theme.inkSoft.opacity(0.75), seed: UInt64(index))
                        .frame(width: size, height: size)
                        .keyframeAnimator(initialValue: CGFloat(1), trigger: index <= rating) { star, scale in
                            star.scaleEffect(reduceMotion ? 1 : scale)
                        } keyframes: { _ in
                            // A short hold staggers the stars so they ink in one after another.
                            LinearKeyframe(1, duration: Double(index - 1) * 0.035)
                            SpringKeyframe(1.22, duration: 0.12)
                            SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                        }
                        .frame(width: max(size + 12, 44), height: max(size + 12, 44))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .sensoryFeedback(.selection, trigger: rating)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("评分"))
        .accessibilityValue(JournalStars.label(for: rating))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: self.rating = min(rating + 1, 5)
            case .decrement: self.rating = max(rating - 1, 0)
            @unknown default: break
            }
        }
    }
}

/// One five-pointed star drawn in a single loose stroke; each seed gives it its own slightly crooked points.
struct HandStar: View {
    let filled: Bool
    let outline: Color
    let seed: UInt64
    @Environment(\.inkTheme) private var theme

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let star = Self.path(in: CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side), seed: seed)
            if filled {
                // Printed slightly off the line, like the drink illustrations.
                let fill = star.applying(CGAffineTransform(translationX: side * 0.03, y: side * 0.025))
                context.fill(fill, with: .color(theme.ink.opacity(0.92)))
                context.grain(in: fill, bounds: CGRect(origin: .zero, size: size), strength: 0.5, night: theme.isNight)
            }
            let pen = Pen(width: max(side * 0.05, 1), wobble: side * 0.012, wavelength: side * 1.4, taper: side * 0.12, overshoot: 0, pressure: 0.2)
            context.ink(star, pen: pen, color: filled ? theme.ink : outline, seed: seed &* 31)
        }
        .accessibilityHidden(true)
    }

    static func path(in rect: CGRect, seed: UInt64) -> Path {
        var random = InkRandom(seed: seed &+ 0x5EED)
        let centre = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
        let outer = rect.width * 0.5
        let tilt = random.value(-0.09...0.09)
        var path = Path()
        for i in 0..<10 {
            let radius = (i.isMultiple(of: 2) ? outer : outer * 0.47) * random.value(0.93...1.04)
            let angle = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5 + tilt
            let point = CGPoint(x: centre.x + cos(angle) * radius, y: centre.y + sin(angle) * radius)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}
