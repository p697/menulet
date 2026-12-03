import SwiftUI

/// The spring compresses to the receiving mouth and extends below its rim. The plate stays just
/// above the opening; the vessel's near rim is drawn over the inserted turns.
struct MixingStrainerGeometry {
    let depth: CGFloat
    let lift: CGFloat
    let plateThickness: CGFloat
    let springHeight: CGFloat
    static let freeSpringRadius: CGFloat = 38
    let radius: CGFloat

    init(openness: Double, mouthRadius: CGFloat, mouthDepth: CGFloat) {
        let seated = 1 - min(1, max(0, openness))
        depth = 1 - (1 - mouthDepth / mouthRadius) * seated
        lift = 2 * seated
        let fittedRadius = min(Self.freeSpringRadius, mouthRadius - 2)
        radius = Self.freeSpringRadius + (fittedRadius - Self.freeSpringRadius) * seated
        plateThickness = 1.8 * seated
        springHeight = 7 * seated
    }

    var faceTransform: CGAffineTransform {
        CGAffineTransform(scaleX: 1, y: depth).concatenating(CGAffineTransform(translationX: 0, y: -lift))
    }
    private var springTop: CGFloat { -lift + plateThickness }

    private func point(radius: CGFloat, angle: CGFloat, top: CGFloat) -> CGPoint {
        CGPoint(x: cos(angle) * radius, y: sin(angle) * radius * depth + top)
    }
    private func frontBand(radius: CGFloat, top: CGFloat, height: CGFloat) -> Path {
        guard height > 0.001 else { return Path() }
        return Path { p in
            for i in 0...24 {
                let q = point(radius: radius, angle: CGFloat(i) / 24 * .pi, top: top)
                if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
            }
            for i in (0...24).reversed() {
                p.addLine(to: point(radius: radius, angle: CGFloat(i) / 24 * .pi, top: top + height))
            }
            p.closeSubpath()
        }
    }

    var plateEdge: Path { frontBand(radius: 32.4, top: -lift, height: plateThickness) }
    var springWall: Path { frontBand(radius: radius, top: springTop, height: springHeight) }

    /// Vertical turns around the near half of the spring, kept out of the perforated plate above.
    var coils: Path {
        guard springHeight > 0.001 else { return Path() }
        return Path { p in
            for i in 1..<18 {
                let angle = CGFloat(i) / 18 * .pi
                let centre = point(radius: radius, angle: angle, top: springTop + springHeight / 2)
                let width = 1.1 + sin(angle) * 2.4
                p.addEllipse(in: CGRect(x: centre.x - width / 2, y: centre.y - springHeight / 2,
                                        width: width, height: springHeight))
            }
        }
    }

    var contactEdge: Path {
        Path { p in
            for i in 0...24 {
                let q = point(radius: radius, angle: CGFloat(i) / 24 * .pi, top: springTop + springHeight)
                if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
            }
        }
    }
}
