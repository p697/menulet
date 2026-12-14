import Catalog
import SwiftUI

/// Reserve real room for stems, fruit and foam. The settled frame is fixed throughout entry,
/// so a growing foam head or dropping garnish never makes the whole glass breathe in size.
enum DrinkFraming {
    static func bounds(_ spec: DrinkSpec) -> CGRect {
        let g = GlassGeometry.make(spec.glass)
        var bounds = CGRect(x: 0, y: 0, width: 100, height: 140)
        let surface = g.liquidBottom - (g.liquidBottom - g.liquidTop) * spec.look.fill
        for (i, garnish) in spec.garnish.enumerated() {
            let anchor = MixingGarnishGeometry.placement(garnish, index: i, garnishes: spec.garnish, sides: spec.look.garnishSides, geometry: g, surface: surface)
            let local = MixingGarnishDish.footprint(garnish, geometry: g, onLeft: anchor.x < g.rim.center.x, progress: 1)
            // A small margin also holds the visible tail of the garnish's entry motion.
            bounds = bounds.union(local.offsetBy(dx: anchor.x, dy: anchor.y).insetBy(dx: -3, dy: -16))
        }
        var settled = spec; settled.pour = 1
        if let crown = DrinkFoam.crown(spec: settled, geometry: g) {
            bounds = bounds.union(crown.body.boundingRect.insetBy(dx: -3, dy: -4))
        }
        if let straw = DrinkStraw.shape(spec: settled, geometry: g) {
            bounds = bounds.union(straw.bounds.insetBy(dx: -3, dy: -10))
        }
        return bounds
    }

    static func transform(_ spec: DrinkSpec) -> CGAffineTransform {
        let bounds = bounds(spec)
        let scale = min(100 / bounds.width, 140 / bounds.height)
        return CGAffineTransform(translationX: 50 - bounds.midX * scale, y: 140 - bounds.maxY * scale)
            .scaledBy(x: scale, y: scale)
    }
}
