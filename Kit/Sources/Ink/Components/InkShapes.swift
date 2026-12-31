import SwiftUI

/// A hand-drawn stroke that can be revealed progressively, like a pen moving across paper.
///
/// `geometry` describes the ideal line in the view's coordinate space; the ink outline is generated from it.
public struct InkLine: View {
    let geometry: @Sendable (CGRect) -> Path
    let pen: Pen
    let seed: UInt64
    let color: Color?
    var progress: CGFloat

    @Environment(\.inkTheme) private var theme

    public init(pen: Pen = .regular, seed: UInt64 = 1, color: Color? = nil, progress: CGFloat = 1,
                _ geometry: @escaping @Sendable (CGRect) -> Path) {
        self.geometry = geometry
        self.pen = pen
        self.seed = seed
        self.color = color
        self.progress = progress
    }

    public var body: some View {
        InkOutlineShape(geometry: geometry, pen: pen, seed: seed)
            .fill(color ?? theme.ink)
            .mask {
                CenterlineShape(geometry: geometry)
                    .trim(from: 0, to: progress)
                    .stroke(style: StrokeStyle(lineWidth: pen.width * 3 + pen.wobble * 4, lineCap: .round, lineJoin: .round))
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct InkOutlineShape: Shape {
    let geometry: @Sendable (CGRect) -> Path
    let pen: Pen
    let seed: UInt64

    func path(in rect: CGRect) -> Path {
        var result = Path()
        var random = InkRandom(seed: seed)
        for subpath in InkGeometry.polylines(of: geometry(rect)) {
            result.addPath(InkGeometry.stroke(subpath.points, closed: subpath.closed, pen: pen, seed: random.next()))
        }
        return result
    }
}

struct CenterlineShape: Shape {
    let geometry: @Sendable (CGRect) -> Path
    func path(in rect: CGRect) -> Path { geometry(rect) }
}

// MARK: - Ready-made marks

/// A loose pen circle drawn around its content — the app's "selected" mark.
public struct HandCircle: View {
    var progress: CGFloat
    var color: Color?
    var seed: UInt64

    public init(progress: CGFloat = 1, color: Color? = nil, seed: UInt64 = 3) {
        self.progress = progress
        self.color = color
        self.seed = seed
    }

    public var body: some View {
        InkLine(pen: Pen(width: 1.7, wobble: 0.9, wavelength: 40, taper: 8, overshoot: 0, pressure: 0.3), seed: seed, color: color, progress: progress) { rect in
            // Slightly tilted ellipse that over-runs its start, as a quick hand would.
            var path = Path()
            let c = CGPoint(x: rect.midX, y: rect.midY)
            let rx = rect.width / 2, ry = rect.height / 2
            let turns: CGFloat = 1.12
            let steps = 80
            for i in 0...steps {
                let t = CGFloat(i) / CGFloat(steps)
                let a = -2.2 + t * turns * 2 * .pi
                let grow = 1 + 0.06 * t
                let p = CGPoint(x: c.x + cos(a) * rx * grow, y: c.y + sin(a) * ry * grow - t * ry * 0.08)
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            return path
        }
    }
}

/// Hand-drawn tick.
public struct HandCheck: View {
    var color: Color?
    var progress: CGFloat
    public init(color: Color? = nil, progress: CGFloat = 1) {
        self.color = color
        self.progress = progress
    }

    // Not mirrored where the page is: a tick is written the same way in every script.
    public var body: some View {
        InkLine(pen: Pen(width: 1.9, wobble: 0.3, taper: 4, overshoot: 0.6, pressure: 0.2), seed: 11, color: color, progress: progress) { rect in
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.55))
            path.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.maxY - rect.height * 0.08),
                              control: CGPoint(x: rect.minX + rect.width * 0.28, y: rect.minY + rect.height * 0.7))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - rect.width * 0.04, y: rect.minY + rect.height * 0.06),
                              control: CGPoint(x: rect.minX + rect.width * 0.55, y: rect.minY + rect.height * 0.35))
            return path
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// A small open circle: "not yet".
public struct HandRing: View {
    var color: Color?
    public init(color: Color? = nil) { self.color = color }

    public var body: some View {
        InkLine(pen: Pen(width: 1.3, wobble: 0.35, taper: 3, overshoot: 0, pressure: 0.15), seed: 21, color: color) { rect in
            Path(ellipseIn: rect.insetBy(dx: rect.width * 0.12, dy: rect.height * 0.12))
        }
    }
}

/// Wavy hand-drawn rule used between sections.
public struct HandRule: View {
    var seed: UInt64
    var color: Color?
    public init(seed: UInt64 = 5, color: Color? = nil) {
        self.seed = seed
        self.color = color
    }

    public var body: some View {
        InkLine(pen: Pen(width: 1.1, wobble: 0.8, wavelength: 70, taper: 10, overshoot: 0, pressure: 0.25), seed: seed, color: color) { rect in
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
        .frame(height: 6)
    }
}

/// Underline that looks drawn with a quick pen stroke.
public struct HandUnderline: View {
    var color: Color?
    var seed: UInt64
    public init(color: Color? = nil, seed: UInt64 = 8) {
        self.color = color
        self.seed = seed
    }

    public var body: some View {
        InkLine(pen: Pen(width: 2.2, wobble: 0.6, wavelength: 50, taper: 12, overshoot: 0, pressure: 0.3), seed: seed, color: color) { rect in
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY + 1))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY - 1), control: CGPoint(x: rect.midX, y: rect.midY + 2.5))
            return path
        }
        .frame(height: 8)
    }
}

/// Menu-style dotted leader that fills the space between a name and its value.
public struct LeaderDots: View {
    @Environment(\.inkTheme) private var theme
    public init() {}

    public var body: some View {
        Canvas { context, size in
            var x: CGFloat = 2
            var random = InkRandom(seed: 9)
            while x < size.width - 2 {
                let r = random.value(0.7...1.05)
                let rect = CGRect(x: x - r, y: size.height / 2 - r + random.value(-0.3...0.3), width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: rect), with: .color(theme.inkFaint))
                x += 6
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// A sketched rectangle frame with corners that overshoot, for featured cards.
public struct HandFrame: View {
    var seed: UInt64
    var color: Color?
    public init(seed: UInt64 = 13, color: Color? = nil) {
        self.seed = seed
        self.color = color
    }

    public var body: some View {
        InkLine(pen: Pen(width: 1.4, wobble: 0.7, wavelength: 80, taper: 9, overshoot: 3, pressure: 0.2), seed: seed, color: color) { rect in
            let r = rect.insetBy(dx: 2, dy: 2)
            var path = Path()
            path.move(to: CGPoint(x: r.minX + 1, y: r.minY))
            path.addLine(to: CGPoint(x: r.maxX, y: r.minY + 1))
            path.move(to: CGPoint(x: r.maxX, y: r.minY - 1))
            path.addLine(to: CGPoint(x: r.maxX - 1, y: r.maxY))
            path.move(to: CGPoint(x: r.maxX + 1, y: r.maxY))
            path.addLine(to: CGPoint(x: r.minX, y: r.maxY - 1))
            path.move(to: CGPoint(x: r.minX, y: r.maxY + 1))
            path.addLine(to: CGPoint(x: r.minX + 1, y: r.minY))
            return path
        }
    }
}
