import Catalog
import CoreGraphics

/// What `Paint.metal` is told about one frame. The order is written once here and once there.
enum PaintUniforms {
    static func make(_ drink: PaintDrink, _ pose: PaintStage.Pose, poured: Double, size: CGSize, center: CGPoint, side: CGFloat,
                     fade: CGFloat, scale: CGFloat) -> [Float] {
        let cut = drink.cut
        let level = drink.level(max(poured, 0.0001)), row = level * 100
        let x = center.x - side / 2 + pose.x * size.width, y = center.y - side / 2
        let unit = max(size.width, size.height / 2.164), fresh = 1 - pose.dry
        let tint = RGB(r: 1, g: 1, b: 1).mix(drink.signature, min(1, poured * 1.2) * fresh)
        let mixed = drink.mixture(poured), light = pose.light
        let last = drink.paints.count - 1
        let share = drink.share(of: last, poured: poured), eased = min(1, share * ((drink.band?.side ?? 0) > 0 ? 4 : 1.4))
        let spout = (cut.cx - (cut.profile.first?[1] ?? 20) * 0.35) / 100
        var a: [Double] = [size.width, size.height, x, y, side, unit, fade, pose.time]
        a += [level, cut.halfWidth(at: row) / 100, cut.roundness(at: row), cut.cx / 100, cut.foot / 100 - 0.012]
        a += [poured, bloom(pose.gate), pose.tilt, pose.ring]
        a += [spout, pose.streamTop, pose.streamHead, pose.stream, drink.band?.row ?? 0, (drink.band?.side ?? 0) * max(0.001, eased * eased * (3 - 2 * eased))]
        a += [light.sun, light.reach, light.night, light.noon, scale]
        for color in [mixed, drink.band?.color ?? mixed, tint, pose.streamColor, light.sky] { a += [color.r, color.g, color.b] }
        var colors: [Double] = []
        for index in 0..<6 {
            guard index < drink.washes.count else { a += [0, 0, 0, 0]; colors += [1, 1, 1]; continue }
            let wash = drink.washes[index], stain = wash.color
            let grown = 1 - pow(1 - drink.share(of: index, poured: poured), 3)
            a += [wash.x, wash.y, wash.radius * grown * (0.80 + 0.20 * pose.gate) * fresh, wash.density]
            colors += [stain.r, stain.g, stain.b]
        }
        a += colors + [pose.flood, drink.drop.r, drink.drop.g, drink.drop.b]
        return (a + [cut.middle(at: row) / 100, drink.finish(poured), (cut.profile.first?[0] ?? 20) / 100]).map(Float.init)
    }

    /// The colour takes from the moment the last drop lands, fast at first and slower as it dries.
    private static func bloom(_ gate: Double) -> Double { gate <= 0 ? 0 : 0.12 + 0.88 * (1 - pow(1 - gate, 1.8)) }
}
