import Catalog
import SwiftUI

/// A hand-drawn wall shelf for bottles to stand on: a thin plank seen face-on, with a hint of wood grain.
///
/// The top edge sits at `ShelfPlank.surface` points from the view's top; align bottle bases to it.
public struct ShelfPlank: View {
    var seed: UInt64
    @Environment(\.inkTheme) private var theme

    /// Distance from the top of the view to the line bottles stand on.
    public static let surface: CGFloat = 2
    public static let height: CGFloat = 11

    public init(seed: UInt64 = 61) { self.seed = seed }

    public var body: some View {
        Canvas { context, size in
            let top = Self.surface
            let bottom = size.height - 2
            let w = size.width
            var random = InkRandom(seed: seed)

            // Front face: a faint wash so the plank reads as a solid board.
            let face = Path(CGRect(x: 1, y: top, width: w - 2, height: bottom - top))
            context.fill(face, with: .color(theme.ink.opacity(theme.isNight ? 0.07 : 0.045)))

            // Wood grain: a few short, broken strokes inside the face.
            var grain = Path()
            var x = random.value(10...40)
            while x < w - 30 {
                let length = random.value(18...46)
                let y = top + random.value(2.6...(bottom - top - 2.2))
                grain.move(to: CGPoint(x: x, y: y))
                grain.addLine(to: CGPoint(x: min(x + length, w - 8), y: y + random.value(-0.4...0.4)))
                x += length + random.value(26...70)
            }
            context.ink(grain, pen: Pen(width: 0.7, wobble: 0.25, taper: 6, overshoot: 0, pressure: 0.2),
                        color: theme.inkFaint.opacity(0.9), seed: random.next())

            // Bottom edge and the two ends, in a finer pen.
            var edges = Path()
            edges.move(to: CGPoint(x: 1.5, y: top + 0.5))
            edges.addLine(to: CGPoint(x: 2, y: bottom))
            edges.addLine(to: CGPoint(x: w - 2, y: bottom + 0.3))
            edges.addLine(to: CGPoint(x: w - 1.5, y: top + 0.5))
            context.ink(edges, pen: Pen(width: 0.9, wobble: 0.35, wavelength: 80, taper: 5, overshoot: 0.6, pressure: 0.15),
                        color: theme.ink.opacity(0.55), seed: random.next())

            // The surface bottles stand on: the boldest line.
            var surface = Path()
            surface.move(to: CGPoint(x: 0, y: top))
            surface.addLine(to: CGPoint(x: w, y: top))
            context.ink(surface, pen: Pen(width: 1.5, wobble: 0.6, wavelength: 90, taper: 10, overshoot: 1.2, pressure: 0.25),
                        color: theme.ink.opacity(0.85), seed: random.next())
        }
        .frame(height: Self.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension BottleIllustration {
    /// Share of the drawing's height left empty above the vessel: cans, jars and fruit are much shorter than bottles.
    /// Lets layouts trim that air so a row of short things does not float far below its heading.
    public static func headroom(for vessel: VesselShape) -> CGFloat { margins[vessel]?.top ?? 0 }

    /// Share of the drawing's width left empty on each side of the (centred) vessel.
    /// Lets a small drawing line up with the text edge above or beside it instead of sitting indented.
    public static func sideroom(for vessel: VesselShape) -> CGFloat { margins[vessel]?.side ?? 0 }

    /// Measured once per vessel: a lookup would otherwise rebuild the drawing's paths for every bottle on every layout.
    private static let margins: [VesselShape: (top: CGFloat, side: CGFloat)] = Dictionary(uniqueKeysWithValues: VesselShape.allCases.map { vessel in
        let parts = BottleRenderer.parts(for: vessel)
        let box = (parts.fills.map(\.path) + parts.strokes).reduce(CGRect.null) { $0.union($1.boundingRect) }
        // Keep a little room for the pen's wobble and overshoot.
        return (vessel, (top: max(0, box.minY - 3) / 100, side: max(0, box.minX - 2) / 60))
    })
}

/// An empty state in the cabinet's voice: pencil ghosts of bottles on a bare plank, one sentence and one action.
public struct EmptyShelf: View {
    let title: String
    let message: String
    let actionTitle: String
    let action: () -> Void
    @Environment(\.inkTheme) private var theme
    /// About fifteen characters a line, so the message breaks after its first clause at any text size.
    @ScaledMetric(relativeTo: .body) private var measure: CGFloat = 232

    public init(title: String, message: String, actionTitle: String, action: @escaping () -> Void) {
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 0) {
            if CoastArt.available {
                HStack(alignment: .bottom, spacing: -7) {
                    FolioPlate("i3").frame(width: 71, height: 142)
                    FolioPlate("i0").frame(width: 89, height: 174)
                    FolioPlate("i5").frame(width: 78, height: 151)
                    FolioPlate("i14").frame(width: 83, height: 83).padding(.leading, -36)
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            } else {
                HStack(alignment: .bottom, spacing: 20) {
                    BottleIllustration(vessel: .tallBottle, color: "#DCE3E0", seed: 1).frame(height: 92)
                    BottleIllustration(vessel: .squatBottle, color: "#D9CCB8", seed: 2).frame(height: 92)
                    BottleIllustration(vessel: .can, color: "#E2E4E2", seed: 3).frame(height: 92)
                }
                .opacity(theme.isNight ? 0.3 : 0.22)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                ShelfPlank(seed: 64)
                    .padding(.top, -ShelfPlank.surface - 1)
            }
            Text(title)
                .font(InkFont.headline(20))
                .foregroundStyle(theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 30)
            Text(message)
                .font(InkFont.body(15))
                .foregroundStyle(theme.inkSoft)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: measure)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            Button(action: action) {
                Label(actionTitle, systemImage: "plus").labelStyle(InkLabelStyle())
            }
            .buttonStyle(.ink)
            .padding(.top, 22)
        }
        .frame(maxWidth: .infinity)
    }
}
