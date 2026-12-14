import Catalog
import SwiftUI

/// A shallow ceramic dish. Resting food is supported by its well, not by the glass-rim anchor
/// used at the other end of the animation. All dimensions are in the stage's design space.
enum MixingGarnishDish {
    static let center = CGPoint(x: 75, y: MixingStage.counter - 8)
    static let rim = CGRect(x: center.x - 27, y: center.y - 7, width: 54, height: 14)
    static let well = CGRect(x: center.x - 22, y: center.y - 4, width: 44, height: 8)

    static func holds(_ garnish: Garnish) -> Bool { garnish != .saltRim && garnish != .sugarRim }

    static func pickHalfWidth(_ geometry: GlassGeometry, progress: Double) -> Double {
        let full = geometry.rim.rx * 1.08, resting = min(full, 21)
        return resting + (full - resting) * lift(progress)
    }

    static func lift(_ progress: Double) -> Double {
        MixingStoryboard.ease(MixingStoryboard.unit(progress, from: 0, to: 0.35))
    }

    /// Long stems lie along the plate; cut fruit shows its face at the plate's viewing angle.
    /// Round fruit on a pick keeps its volume. Unfold the same drawing smoothly during pickup.
    static func presentation(_ garnish: Garnish, progress: Double) -> CGAffineTransform {
        let remaining = 1 - lift(progress)
        let angle: Double = switch garnish {
        case .rosemary, .cinnamon, .celery, .chili, .umbrella: 75
        case .lemonTwist, .limeTwist, .orangeTwist, .grapefruitTwist: -70
        default: 0
        }
        let depth: Double = switch garnish {
        case .olive, .onion, .berries, .lychee, .grapes, .candiedGinger, .cherry, .passionFruit: 1
        default: 0.6
        }
        return CGAffineTransform(scaleX: 1, y: 1 - (1 - depth) * remaining)
            .rotated(by: angle * remaining * .pi / 180)
    }

    /// Material extents relative to GarnishPainter's contact point, at a rim-level surface.
    /// Stems may overhang their food; the lower edge of the food is the plate contact.
    static func footprint(_ garnish: Garnish, geometry: GlassGeometry, onLeft: Bool, progress: Double = 0) -> CGRect {
        let rx = geometry.rim.rx, ry = geometry.rim.ry
        let s = min(max(rx * 0.4, 7.2), 12.5)
        let pick = pickHalfWidth(geometry, progress: progress)
        let raw: CGRect = switch garnish {
        case .lemonWheel, .limeWheel, .orangeWheel, .grapefruitSlice:
            CGRect(x: 1 - s * 0.83, y: -s * 1.57, width: s * 1.66, height: s * 2)
        case .cucumber: CGRect(x: 1 - s * 0.8, y: -s * 1.6, width: s * 1.6, height: s * 2)
        case .orangeSlice: CGRect(x: -s * 0.945, y: 1 - s * 1.05, width: s * 2.1, height: s * 1.05)
        case .lemonWedge, .limeWedge:
            // The hooked cut edge is tilted 45 degrees; its lowest end supports the slice.
            CGRect(x: -s * 1.13, y: -s * 0.85 + ry * 0.55, width: s * 1.73, height: s * 1.97)
        case .pineapple: CGRect(x: -s * 0.19, y: -s * 1.44 + ry * 0.55, width: s * 1.55, height: s * 1.92)
        case .lemonTwist, .limeTwist, .orangeTwist, .grapefruitTwist:
            CGRect(x: -4, y: -5, width: 16, height: 28)
        case .olive, .onion, .berries, .lychee, .grapes:
            CGRect(x: -pick, y: -5, width: pick * 2, height: 9.5)
        case .candiedGinger: CGRect(x: -pick, y: -4, width: pick * 2, height: 8)
        case .cherry:
            CGRect(x: -s * 0.65, y: -s * 1.75, width: s * 1.2, height: s * 1.98)
        case .mint: CGRect(x: -12, y: -21, width: 26, height: 21)
        case .basil, .coriander: CGRect(x: -5, y: -23, width: 19, height: 23)
        case .rosemary: CGRect(x: -3, y: -25, width: 17, height: 25)
        case .cinnamon: CGRect(x: -2, y: -24, width: 14.5, height: 24)
        case .celery: CGRect(x: -13, y: -31, width: 17, height: 31)
        case .chili: CGRect(x: -1, y: -28, width: 12, height: 32)
        case .umbrella: CGRect(x: -25, y: -36, width: 35, height: 41)
        case .strawberry: CGRect(x: -s * 0.48, y: -s * 1.4, width: s * 1.2, height: s * 1.64)
        case .appleSlice: CGRect(x: -s * 0.75, y: -s * 1.25, width: s * 1.75, height: s * 1.25 + 2)
        case .coffeeBeans: CGRect(x: -9, y: -3, width: 18, height: 6)
        case .nutmeg: CGRect(x: -rx * 0.6 - 0.6, y: -2, width: rx * 1.2 + 1.2, height: 4)
        case .flower: CGRect(x: -s * 0.58, y: -s * 0.36, width: s * 1.16, height: s * 0.72)
        case .jasmine: CGRect(x: -rx * 0.4 - 4.2, y: -2, width: rx * 0.55 + 8.4, height: 6.2)
        case .passionFruit: CGRect(x: -12.5, y: -9.5, width: 25, height: 17)
        case .saltRim, .sugarRim: .zero
        }
        var shape = Path(raw)
        if MixingGarnishGeometry.isTwist(garnish) {
            shape = GarnishPainter.twistOutline(at: .zero)
        } else if garnish == .cinnamon || garnish == .celery {
            let lean = garnish == .cinnamon ? 10.5 : -7.5
            shape = Path { p in
                p.move(to: CGPoint(x: -2, y: 0)); p.addLine(to: CGPoint(x: lean - 2, y: -24))
                p.addLine(to: CGPoint(x: lean + 2, y: -24)); p.addLine(to: CGPoint(x: 2, y: 0)); p.closeSubpath()
                if garnish == .celery { p.addEllipse(in: CGRect(x: -13, y: -31, width: 12, height: 13)) }
            }
        } else if garnish == .rosemary {
            shape = Path { p in
                p.move(to: .zero); p.addLine(to: CGPoint(x: -2, y: -8))
                p.addLine(to: CGPoint(x: 9, y: -25)); p.addLine(to: CGPoint(x: 14, y: -19)); p.closeSubpath()
            }
        }
        let mirrored = onLeft && [.lemonWedge, .limeWedge, .pineapple].contains(garnish)
            ? shape.applying(CGAffineTransform(scaleX: -1, y: 1)) : shape
        return mirrored.applying(presentation(garnish, progress: progress)).cgPath.boundingBoxOfPath
    }

    static func home(_ garnish: Garnish, index: Int, garnishes: [Garnish], sides: [String: Int]? = nil, geometry: GlassGeometry) -> MixingMotion.Pose {
        let contents = garnishes.indices.filter { holds(garnishes[$0]) }
        let count = max(1, contents.count), ordinal = contents.firstIndex(of: index) ?? 0
        let destination = MixingGarnishGeometry.placement(garnish, index: index, garnishes: garnishes, sides: sides,
                                                         geometry: geometry, surface: geometry.rim.center.y)
        let bounds = footprint(garnish, geometry: geometry, onLeft: destination.x < geometry.rim.center.x)
        let slot = well.width / Double(count)
        let scale = min(0.86, (slot - 3) / max(1, bounds.width))
        let x = well.minX + slot * (Double(ordinal) + 0.5)
        // A slightly curved contact line follows the well rather than a floating grid.
        let y = center.y + 1.5 - pow((x - center.x) / (well.width / 2), 2) * 1.8
        return MixingMotion.Pose(x - bounds.midX * scale, y - bounds.maxY * scale, scale: scale)
    }
}
