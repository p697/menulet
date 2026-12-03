import Catalog
import SwiftUI

/// Up to three drinks standing together like a little still life: the first in front, two behind.
/// Lines hidden by the front glass are knocked out, so the group reads as one drawing rather than overlapping stickers.
public struct MenuDrinkStack: View {
    let specs: [DrinkSpec]
    let flushLeading: Bool
    @Environment(\.inkTheme) private var theme

    /// `flushLeading` moves the group left until the outermost glass outline touches the frame's leading edge,
    /// so a drawing set in a column starts on the same line as the text under it, whichever glasses it holds.
    public init(_ specs: [DrinkSpec], flushLeading: Bool = false) {
        self.specs = Array(specs.prefix(Self.slots.count))
        self.flushLeading = flushLeading
    }

    public init(_ recipes: [Recipe], flushLeading: Bool = false) {
        self.init(recipes.map(DrinkSpec.init), flushLeading: flushLeading)
    }

    public var body: some View {
        Canvas { context, size in
            var placed = zip(specs, Self.slots).map { StackPlacement(spec: $0, slot: $1, canvas: size) }
            if flushLeading, let left = placed.map(\.outlineMinX).min() {
                // Half a pen width in, so the stroke itself isn't clipped.
                placed = placed.map { $0.shifted(by: 1 - left) }
            }
            guard let front = placed.first else { return }
            context.drawLayer { back in
                for item in placed.dropFirst() { item.draw(in: back, theme: theme) }
                back.blendMode = .destinationOut
                front.knockOut(in: back)
            }
            front.draw(in: context, theme: theme)
        }
        .accessibilityHidden(true)
    }

    /// Front, back-left, back-right. `x` is the centre as a fraction of the width; `height` and `lift` are fractions of the height.
    static let slots: [StackSlot] = [
        StackSlot(x: 0.5, height: 0.94, lift: 0),
        StackSlot(x: 0.29, height: 0.76, lift: 0.07),
        StackSlot(x: 0.71, height: 0.76, lift: 0.07),
    ]
}

struct StackSlot {
    let x: CGFloat
    let height: CGFloat
    let lift: CGFloat
}

private struct StackPlacement {
    let spec: DrinkSpec
    let geometry: GlassGeometry
    var frame: CGRect

    init(spec: DrinkSpec, slot: StackSlot, canvas: CGSize) {
        self.spec = spec
        geometry = GlassGeometry.make(spec.glass)
        let height = canvas.height * slot.height
        let width = height * 100 / 140
        frame = CGRect(x: canvas.width * slot.x - width / 2, y: canvas.height * (1 - slot.lift) - height, width: width, height: height)
    }

    /// Glass design space (100 × 140) → this placement's frame.
    private var toView: CGAffineTransform {
        CGAffineTransform(translationX: frame.minX, y: frame.minY).scaledBy(x: frame.width / 100, y: frame.height / 140)
    }

    /// Left edge of the glass's ink outline, in canvas coordinates.
    var outlineMinX: CGFloat {
        geometry.strokes.map { $0.applying(toView).boundingRect.minX }.min() ?? frame.minX
    }

    func shifted(by dx: CGFloat) -> StackPlacement {
        var moved = self
        moved.frame = frame.offsetBy(dx: dx, dy: 0)
        return moved
    }

    func draw(in context: GraphicsContext, theme: InkTheme) {
        var layer = context
        layer.translateBy(x: frame.minX, y: frame.minY)
        DrinkRenderer(spec: spec, theme: theme).draw(in: &layer, size: frame.size)
    }

    /// Erases everything the front glass would hide: its outline, bowl and any opaque body.
    func knockOut(in context: GraphicsContext) {
        var silhouette = geometry.bowl
        silhouette.addPath(geometry.rim.path)
        if let body = geometry.opaqueBody { silhouette.addPath(body.path) }
        context.fill(silhouette.applying(toView), with: .color(.black))
        let edge = StrokeStyle(lineWidth: max(frame.width / 100 * 5, 3), lineCap: .round, lineJoin: .round)
        for stroke in geometry.strokes + [geometry.rim.path] {
            context.stroke(stroke.applying(toView), with: .color(.black), style: edge)
        }
    }
}
