import Ink
import SwiftUI

/// How far a film has run: paint drawn along a pencil line, and the wet drop at its end to pull it by. A finger
/// anywhere on the line brings the drop to it.
struct PaintProgress: View {
    let fraction: Double
    let held: Bool
    /// Where a finger has the drop, 0 to 1; nil once it lets go.
    let pull: (Double?) -> Void
    /// Between the drop's middle and the finger that took hold of it, so that it does not jump on being touched.
    @State private var grip: CGFloat?
    @Environment(\.inkTheme) private var theme
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let height: CGFloat = 44
    private static let drop: CGFloat = 24

    var body: some View {
        let accent = theme.accent.resolve(in: EnvironmentValues())
        let paint = RGB(r: Double(accent.red), g: Double(accent.green), b: Double(accent.blue))
        GeometryReader { row in
            let x = Self.drop / 2 + (row.size.width - Self.drop) * min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                HandRule(seed: 907, color: theme.inkFaint)
                // The stroke is painted once, end to end; only as much as has run shows.
                PaintStroke(paint, seed: 5)
                    .frame(height: 12)
                    // It starts under the drop, so none of it shows before the film has run.
                    .padding(.leading, 6)
                    .mask(alignment: .leading) { Rectangle().frame(width: x) }
                PaintDrop(color: paint)
                    .frame(width: Self.drop, height: Self.drop)
                    .scaleEffect(held && !reduceMotion ? 1.18 : 1)
                    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: held)
                    .offset(x: x - Self.drop / 2)
            }
            .frame(width: row.size.width, height: row.size.height, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { touch in
                        let grip = grip ?? (abs(touch.startLocation.x - x) <= 22 ? touch.startLocation.x - x : 0)
                        self.grip = grip
                        pull(Double(min(max((touch.location.x - grip - Self.drop / 2) / max(row.size.width - Self.drop, 1), 0), 1)))
                    }
                    .onEnded { _ in grip = nil; pull(nil) }
            )
        }
        .frame(height: Self.height)
        .environment(\.layoutDirection, .leftToRight)
        .scaleEffect(x: direction == .rightToLeft ? -1 : 1)
    }
}

/// A drop of the same paint: not quite round, a little darker where it gathers at the rim.
private struct PaintDrop: View {
    let color: RGB
    @Environment(\.inkTheme) private var theme

    var body: some View {
        let deep = color.mix(RGB(r: 0, g: 0, b: 0), 0.28).color, paint = color.color, paper = theme.paper
        Canvas { context, size in
            let middle = CGPoint(x: size.width / 2, y: size.height / 2), radius = min(size.width, size.height) / 2 - 2.5
            var shape = Path()
            for step in 0...48 {
                let angle = Double(step) / 48 * 2 * .pi
                let r = radius * (1 + 0.035 * sin(2 * angle + 0.7) + 0.025 * sin(3 * angle + 2.1))
                let point = CGPoint(x: middle.x + r * cos(angle), y: middle.y + r * sin(angle))
                if step == 0 { shape.move(to: point) } else { shape.addLine(to: point) }
            }
            shape.closeSubpath()
            // A sliver of bare paper sets it off from its own stroke.
            context.stroke(shape, with: .color(paper), lineWidth: 4)
            context.fill(shape, with: .color(paint))
            context.drawLayer { pool in
                pool.clip(to: shape)
                pool.stroke(shape, with: .color(deep.opacity(0.45)), lineWidth: 2)
            }
        }
    }
}
