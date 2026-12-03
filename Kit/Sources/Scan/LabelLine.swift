import CoreGraphics
import simd

/// A line of text read from a photo, and where it sits.
public struct LabelLine: Sendable, Hashable {
    public let text: String
    let frame: Frame?

    /// Where a line sits, in one uniformly scaled frame such as image pixels, at any rotation.
    struct Frame: Sendable, Hashable {
        /// Start of the baseline.
        let origin: SIMD2<Double>
        /// From the start of the baseline to its end.
        let along: SIMD2<Double>
        /// From the start of the baseline to the top of the text.
        let up: SIMD2<Double>
    }

    /// A line whose position is unknown. It is never taken to sit next to another line.
    public init(_ text: String) {
        self.text = text
        frame = nil
    }

    /// A line of upright text in `box`, in any uniformly scaled frame (pixels, points; y up or down).
    public init(_ text: String, box: CGRect) {
        self.init(text, bottomLeft: CGPoint(x: box.minX, y: box.minY), bottomRight: CGPoint(x: box.maxX, y: box.minY),
                  topLeft: CGPoint(x: box.minX, y: box.maxY))
    }

    /// A line from the corners of its text as read, which may be rotated.
    init(_ text: String, bottomLeft: CGPoint, bottomRight: CGPoint, topLeft: CGPoint) {
        self.text = text
        func vector(_ point: CGPoint) -> SIMD2<Double> { SIMD2(Double(point.x), Double(point.y)) }
        let origin = vector(bottomLeft)
        frame = Frame(origin: origin, along: vector(bottomRight) - origin, up: vector(topLeft) - origin)
    }

    /// Whether `other` sits right above or below this line on the same label: running the same way, overlapping it
    /// along the baseline, and at most one and a half line heights away. Measured along the text, so it works for
    /// sideways and tilted photos too.
    func isNear(_ other: LabelLine) -> Bool {
        guard let a = frame, let b = other.frame else { return false }
        let length = simd_length(a.along), height = simd_length(a.up), otherLength = simd_length(b.along)
        guard length > 0, height > 0, otherLength > 0 else { return false }
        let x = a.along / length, y = a.up / height
        guard simd_dot(x, b.along) / otherLength > 0.9 else { return false }

        let corners = [b.origin, b.origin + b.along, b.origin + b.up, b.origin + b.along + b.up].map { $0 - a.origin }
        let xs = corners.map { simd_dot($0, x) }, ys = corners.map { simd_dot($0, y) }
        let overlap = min(xs.max() ?? 0, length) - max(xs.min() ?? 0, 0)
        let gap = max((ys.min() ?? 0) - height, -(ys.max() ?? 0))
        return overlap > 0 && gap <= 1.5 * max(height, simd_length(b.up))
    }
}
