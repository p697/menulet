import Catalog
import SwiftUI

/// Static drink illustrations share contact points and bounds. Surface toppings, inserted
/// stems and rim fruit must not inherit the same offset: coffee beans belong on the foam.
enum MixingGarnishGeometry {
    static func contact(_ garnish: Garnish, geometry: GlassGeometry, surface: Double) -> CGPoint {
        let rim = geometry.rim
        let surface = geometry.opaqueBody == nil ? surface : rim.center.y
        switch garnish {
        case .coffeeBeans, .nutmeg, .passionFruit: return CGPoint(x: rim.center.x, y: surface)
        case .flower, .jasmine: return CGPoint(x: rim.center.x + rim.rx * 0.2, y: surface - 1)
        case .olive, .berries, .lychee, .onion, .grapes, .candiedGinger: return rim.center
        case .mint, .basil, .coriander: return CGPoint(x: rim.center.x + rim.rx * 0.35, y: rim.center.y + 2)
        case .rosemary: return CGPoint(x: rim.center.x + rim.rx * 0.3, y: rim.center.y + 3)
        case .cinnamon, .celery: return CGPoint(x: rim.center.x + rim.rx * 0.25, y: surface + 6)
        case .umbrella: return CGPoint(x: rim.center.x - rim.rx * 0.38, y: rim.center.y + 5)
        case .saltRim, .sugarRim: return rim.center
        default: return CGPoint(x: rim.center.x + rim.rx * 0.8, y: rim.center.y)
        }
    }
    static func isInserted(_ garnish: Garnish) -> Bool {
        [.umbrella, .passionFruit, .cinnamon, .celery, .rosemary, .mint, .basil, .coriander,
         .coffeeBeans, .nutmeg, .flower, .jasmine].contains(garnish)
    }

    /// The near wall hides inserted stems and the submerged half of floating fruit.
    /// Its top follows the front ellipse, rather than cutting across the mouth's centre.
    static func frontWall(_ geometry: GlassGeometry) -> Path? {
        guard let body = geometry.opaqueBody else { return nil }
        let rim = geometry.rim
        return Path { p in
            p.move(to: CGPoint(x: rim.center.x - rim.rx, y: rim.center.y))
            p.addCurve(to: CGPoint(x: rim.center.x + rim.rx, y: rim.center.y),
                       control1: CGPoint(x: rim.center.x - rim.rx, y: rim.center.y + rim.ry * 1.34),
                       control2: CGPoint(x: rim.center.x + rim.rx, y: rim.center.y + rim.ry * 1.34))
            p.addLine(to: CGPoint(x: rim.center.x + rim.rx, y: body.path.boundingRect.maxY))
            p.addLine(to: CGPoint(x: rim.center.x - rim.rx, y: body.path.boundingRect.maxY));p.closeSubpath()
        }
    }

    static func isPerched(_ garnish: Garnish) -> Bool {
        switch garnish {
        case .lemonWheel, .limeWheel, .orangeWheel, .grapefruitSlice, .lemonWedge,
             .limeWedge, .orangeSlice, .lemonTwist, .limeTwist, .orangeTwist,
             .grapefruitTwist, .cherry, .cucumber, .pineapple, .strawberry, .appleSlice, .chili: true
        default: false
        }
    }

    /// The still illustration and the moving prop share one destination. Surface fruit and
    /// supported picks do not consume the two rim slots reserved for slit fruit/peels.
    static func placement(_ garnish: Garnish, index: Int, garnishes: [Garnish], sides: [String: Int]? = nil,
                          geometry: GlassGeometry, surface: Double) -> CGPoint {
        // Three tapped garnishes need the same rear perch as a hand-set
        // composition, even though no explicit side was saved.
        if garnish.canPlaceByHand && (sides != nil || (garnishes.count == 3 && garnishes.allSatisfy(\.canPlaceByHand))) {
            var left = false, right = false
            var sprig = 0
            for item in garnishes.prefix(min(index, 3)) {
                let seat = item.rimSide(preferred: sides?[item.rawValue] ?? 0, hasLeft: left, hasRight: right)
                if item == .mint { sprig = seat }
                left = left || seat < 0
                right = right || seat > 0
            }
            let rear = left && right
            let preferred = sides?[garnish.rawValue] ?? (rear ? -sprig : 0)
            let side = garnish.rimSide(preferred: preferred, hasLeft: left, hasRight: right)
            let fraction = rear ? 0.23 : (garnish == .mint ? 0.47 : 0.8)
            let rim = geometry.rim
            return CGPoint(x: rim.center.x + rim.rx * fraction * CGFloat(side),
                           y: rim.center.y + (garnish == .mint ? 2 : 0) - (rear ? rim.ry * 0.7 : 0))
        }
        if [.mint, .basil, .coriander].contains(garnish), garnishes.contains(.pineapple) {
            return CGPoint(x: geometry.rim.center.x - geometry.rim.rx * 0.32, y: geometry.rim.center.y + 2)
        }
        guard isPerched(garnish) else { return contact(garnish, geometry: geometry, surface: surface) }
        let ordinal = garnishes.prefix(index).filter(isPerched).count
        let slots = [0.80, -0.80, 0.25, -0.25]
        let x = slots[ordinal % slots.count]
        return CGPoint(x: geometry.rim.center.x + geometry.rim.rx * x,
                       y: geometry.rim.center.y + (ordinal > 1 ? geometry.rim.ry * 0.9 : 0))
    }

    static func paintOrder(_ garnishes: [Garnish]) -> [Int] {
        func depth(_ g: Garnish) -> Int {
            switch g {
            case .saltRim, .sugarRim: 0
            case .umbrella, .rosemary, .celery, .cinnamon: 1
            case .olive, .onion, .berries, .lychee, .grapes, .candiedGinger: 2
            default: 3
            }
        }
        return garnishes.indices.sorted { depth(garnishes[$0]) == depth(garnishes[$1])
            ? $0 < $1 : depth(garnishes[$0]) < depth(garnishes[$1]) }
    }

    static func isTwist(_ garnish: Garnish) -> Bool {
        [.lemonTwist, .limeTwist, .orangeTwist, .grapefruitTwist].contains(garnish)
    }

    static func footprint(_ garnish: Garnish, geometry: GlassGeometry, onLeft: Bool) -> CGRect {
        let rx = geometry.rim.rx, ry = geometry.rim.ry
        let s = min(max(rx * 0.4, 7.2), 12.5)
        let pick = rx * 1.08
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
        if isTwist(garnish) {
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
        return mirrored.cgPath.boundingBoxOfPath
    }

}
