import Catalog
import SwiftUI

/// The same contact point is used by choreography and GarnishPainter. Surface toppings, inserted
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
    static func progress(_ phase: Double, index: Int, count: Int) -> Double {
        let count = Double(max(1, count))
        return MixingStoryboard.unit(
            phase, from: 0.04 + Double(index) * 0.8 / count, to: 0.04 + Double(index) * 0.8 / count + 0.88 / count)
    }
}
