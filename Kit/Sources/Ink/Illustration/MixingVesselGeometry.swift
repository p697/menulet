import Catalog
import SwiftUI

/// Visible contour and liquid interior are different paths. As in GlassGeometry, the rim
/// is an ellipse, the floor is a shallow curve, and no closing chord is ever inked across the mouth.
struct MixingVesselGeometry {
    let vessel: PreparationProgram.Vessel
    var mouthY: Double {
        [.saucepan, .bowl].contains(vessel) ? -35 : (vessel == .mixingGlass ? -72 : -85)
    }
    var halfWidth: Double {
        [.saucepan, .bowl].contains(vessel) ? 48 : (vessel == .mixingGlass ? 39 : 35)
    }
    var heelWidth: Double {
        switch vessel {
        case .mixingGlass, .pitcher: 31
        case .saucepan, .bowl: 33
        default: 24
        }
    }
    var heelY: Double { vessel == .blender ? 20 : 48 }
    var bottomY: Double { heelY + 5 }
    var outlet: CGPoint {
        CGPoint(x: -halfWidth, y: mouthY)
    }
    var rim: Ellipse {
        Ellipse(center: CGPoint(x: 0, y: mouthY), rx: halfWidth, ry: vessel == .mixingGlass ? 5.7 : 4.5)
    }
    var frontRim: Path {
        Path { p in
            for i in 0...24 {
                let angle = CGFloat(i) / 24 * .pi
                let point = CGPoint(x: cos(angle) * halfWidth, y: mouthY + sin(angle) * rim.ry)
                if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
        }
    }
    func frontRimBand(height: CGFloat) -> Path {
        var path = frontRim
        for i in (0...24).reversed() {
            let angle = CGFloat(i) / 24 * .pi
            path.addLine(to: CGPoint(x: cos(angle) * (halfWidth - 1), y: mouthY + sin(angle) * rim.ry + height))
        }
        path.closeSubpath()
        return path
    }

    var outline: Path {
        Path { p in
            p.move(to: CGPoint(x: -halfWidth, y: mouthY))
            p.addLine(to: CGPoint(x: -heelWidth, y: heelY))
            p.addQuadCurve(to: CGPoint(x: heelWidth, y: heelY), control: CGPoint(x: 0, y: heelY + 10))
            p.addLine(to: CGPoint(x: halfWidth, y: mouthY))
        }
    }
    var body: Path {
        var p = outline
        p.closeSubpath()
        return p
    }
    var interior: Path {
        Path { p in
            p.move(to: CGPoint(x: -halfWidth + 1.5, y: mouthY))
            p.addLine(to: CGPoint(x: -heelWidth + 1.8, y: heelY - 7))
            p.addQuadCurve(
                to: CGPoint(x: heelWidth - 1.8, y: heelY - 7), control: CGPoint(x: 0, y: heelY + 1))
            p.addLine(to: CGPoint(x: halfWidth - 1.5, y: mouthY))
            p.closeSubpath()
        }
    }
    /// A small analytic polygon follows the inner floor, leaving the glass heel empty.
    var polygon: [CGPoint] {
        let width = heelWidth - 1.8
        return [CGPoint(x: -halfWidth + 1.5, y: mouthY), CGPoint(x: -width, y: heelY - 7)]
            + (1...4).map { i in
                let t = Double(i) / 4
                return CGPoint(x: -width + width * 2 * t, y: heelY - 7 + 16 * t * (1 - t))
            } + [CGPoint(x: halfWidth - 1.5, y: mouthY)]
    }
    /// The upper metal tin continues the lower chamber when the Boston shaker is sealed.
    var sealedPolygon: [CGPoint] {
        polygon + [CGPoint(x: 27, y: -159), CGPoint(x: -27, y: -159)]
    }
}
