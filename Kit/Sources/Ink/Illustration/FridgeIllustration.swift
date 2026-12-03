import SwiftUI

/// A hand-drawn fridge with its lower door swung open: a lemon, a carton and a bottle on the shelves inside.
/// The way into 翻翻冰箱. Drawn in the bottles' 60 × 100 design space and standing on the same ground, so it sits beside
/// them at their size.
public struct FridgeIllustration: View {
    @Environment(\.inkTheme) private var theme

    public init() {}

    public var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 60, size.height / 100)
            let origin = CGPoint(x: (size.width - 60 * scale) / 2, y: size.height - 100 * scale)
            let toView = CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: scale, y: scale)
            let pen = Pen.regular.scaled(scale * 0.9, minimumWidth: 0.8)
            let fine = Pen.fine.scaled(scale, minimumWidth: 0.55)
            let paper = theme.illustrationPaper
            let bounds = CGRect(origin: .zero, size: size)
            var random = InkRandom(seed: 47)

            func fill(_ path: Path, _ hex: String, _ amount: Double) {
                let path = path.applying(toView)
                context.fill(path, with: .color(paper.mix(RGB(hex: hex), amount).color))
                context.grain(in: path, bounds: bounds, strength: 0.5, night: theme.isNight)
            }

            let cabinet = Path(roundedRect: CGRect(x: 5, y: 4, width: 36, height: 94), cornerRadius: 4)
            let inside = Path(CGRect(x: 8, y: 37, width: 30, height: 58))
            var door = Path()
            door.addLines([CGPoint(x: 41, y: 36), CGPoint(x: 56, y: 40), CGPoint(x: 56, y: 95), CGPoint(x: 41, y: 98)])
            door.closeSubpath()
            fill(cabinet, "#E8EEF0", 0.9)
            fill(inside, "#C4D3D8", 0.75)
            fill(door, "#E8EEF0", 0.9)
            // What is inside: a lemon, a carton of juice, a small bottle.
            fill(Path(ellipseIn: CGRect(x: 12, y: 50.5, width: 10, height: 7)), "#F2D44E", 0.95)
            fill(Path(CGRect(x: 25, y: 66, width: 7, height: 11)), "#F2A65A", 0.9)
            var bottle = Path()
            bottle.addRoundedRect(in: CGRect(x: 12, y: 85, width: 6, height: 10), cornerSize: CGSize(width: 1.5, height: 1.5))
            bottle.addRect(CGRect(x: 14, y: 81, width: 2, height: 4))
            fill(bottle, "#9BC27A", 0.9)

            var details = Path()
            // The shelves inside, and the freezer's handle.
            details.move(to: CGPoint(x: 8, y: 58)); details.addLine(to: CGPoint(x: 38, y: 58))
            details.move(to: CGPoint(x: 8, y: 77.5)); details.addLine(to: CGPoint(x: 38, y: 77.5))
            details.move(to: CGPoint(x: 35, y: 13)); details.addLine(to: CGPoint(x: 35, y: 25))
            details.addEllipse(in: CGRect(x: 12, y: 50.5, width: 10, height: 7))
            details.addRect(CGRect(x: 25, y: 66, width: 7, height: 11))
            details.addPath(bottle)
            context.ink(details.applying(toView), pen: fine, color: theme.ink.opacity(0.6), seed: random.next())

            var strokes = Path()
            strokes.addPath(cabinet)
            strokes.move(to: CGPoint(x: 5, y: 34)); strokes.addLine(to: CGPoint(x: 41, y: 34))
            strokes.addPath(inside)
            strokes.addPath(door)
            // The door's handle, on the inside face as it swings open.
            strokes.move(to: CGPoint(x: 52, y: 50)); strokes.addLine(to: CGPoint(x: 52, y: 64))
            context.ink(strokes.applying(toView), pen: pen, color: theme.ink, seed: random.next())
        }
        .aspectRatio(60 / 100, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
