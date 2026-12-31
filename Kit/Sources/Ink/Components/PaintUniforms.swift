import Catalog
import CoreGraphics
import simd

/// What `Paint.metal` is told about one frame. The order is written once here and once there.
enum PaintUniforms {
    static let count = 680

    @MainActor static func make(_ glass: PourGlass, _ pose: PaintStage.Pose, size: CGSize, center: CGPoint, side: CGFloat, fade: CGFloat, scale: CGFloat) -> [Float] {
        let drink = glass.drink, cut = drink.cut, rest = drink.rest, light = pose.light, poured = glass.poured
        let level = glass.level, row = level * 100, end = cut.profile[cut.profile.count - 1]
        var a = [Float](repeating: 0, count: count)
        func put(_ at: Int, _ values: Double...) { for (n, value) in values.enumerated() { a[at + n] = Float(value) } }
        func put(_ at: Int, _ c: RGB) { a[at] = Float(c.r); a[at + 1] = Float(c.g); a[at + 2] = Float(c.b) }
        put(0, size.width, size.height, center.x - side / 2 + pose.x * size.width, center.y - side / 2, side, max(size.width, size.height / 2.164), fade, pose.time)
        put(8, level, cut.halfWidth(at: row) / 100, cut.roundness(at: row), cut.cx / 100, cut.foot / 100 - 0.012, poured, bloom(glass.gate), pose.tilt, scale)
        put(17, light.sun, light.reach, light.night, light.noon)
        put(21, light.sky)
        put(24, RGB(r: 1, g: 1, b: 1).mix(drink.mixture(max(poured, 0.01)).mix(drink.signature, glass.finish), min(1, poured * 3)))
        put(27, pose.flood)
        put(28, drink.drop)
        // Paint still on the move blurs the likeness.
        let swirl = min(1, glass.water.energy * 2.2)
        put(31, cut.middle(at: row) / 100, glass.finish * (1 - 0.12 * swirl) * (0.94 + 0.06 * glass.gate), (cut.profile.first?[0] ?? 20) / 100, glass.stirred)
        put(35, glass.foam, glass.fizz, glass.wash, glass.damp, min(1, poured / 0.006))
        put(40, rest.rim[0], rest.rim[1], rest.rim[2], rest.rim[3], rest.isOpaque ? 1 : 0, rest.hasCrust ? 1 : 0)
        let last = glass.fruit.last
        put(46, last?.middle ?? glass.stream.x, min(last?.low ?? level, level))
        put(48, end[2] / 100, end[0] / 100, end[1] / 100, end[1] / 100 * end[3])
        let lumps = glass.ice.filter { $0.isIn && $0.shown > 0 && (glass.gate < 1 || glass.loose > 0) }.sorted { $0.at.z - $0.at.y * rest.tilt < $1.at.z - $1.at.y * rest.tilt }.suffix(16)
        put(52, Double(min(12, drink.washes.count)), Double(lumps.count), Double(min(4, glass.fruit.count)), Double(min(16, glass.drops.count)), rest.tilt, (cut.profile.map { $0[1] }.max() ?? 20) / 100)
        let stream = glass.stream
        put(58, stream.x, stream.top, stream.head, stream.isOn ? 0.42 + 0.58 * stream.open : 0, stream.flow.width, stream.flow.thick)
        if let off = stream.side { put(64, off.x, stream.head - 0.002, off.y1 + 0.004, 1) }
        put(68, stream.color)
        let water = glass.water
        put(72, water.x0, water.y0, water.cell * Double(water.across), water.cell * Double(water.down), Double(water.wide), Double(water.tall))
        // How far its colour has climbed a cup nobody can see into, and whether that is the cold.
        put(78, rest.isOpaque ? poured : 0, drink.isCold ? 1 : 0)
        for (n, colour) in rest.colours.prefix(16).enumerated() { put(80 + n * 3, colour) }
        put(128, rest.surface)
        // Where the wall stands at the height of the full drink, as drawn: a little outside the room in it.
        let shoulder = cut.profile.first?[0] ?? 20
        put(71, cut.halfWidth(at: shoulder) / 100 + 0.010)
        put(131, cut.middle(at: shoulder) / 100)
        for n in 0..<64 { a[132 + n] = Float(glass.wave[n]) }
        for (n, wash) in drink.washes.prefix(12).enumerated() { put(196 + n * 5, wash.mark, wash.color.r, wash.color.g, wash.color.b, wash.strength) }
        for (n, drop) in glass.drops.prefix(16).enumerated() { put(256 + n * 7, drop.x, drop.y, drop.r, 1 / (1 + min(1.6, abs(drop.vy) * 0.7)), drop.color.r, drop.color.g, drop.color.b) }
        for (n, piece) in glass.fruit.prefix(4).enumerated() {
            let far = glass.height(of: piece)
            put(368 + n * 8, piece.box[0], piece.box[1], piece.box[2], piece.box[3], piece.across * far, piece.up, glass.angle(of: piece), piece.there)
        }
        let sa = rest.tilt, ca = (1 - sa * sa).squareRoot()
        for (n, lump) in lumps.enumerated() {
            put(400 + n * 17, lump.at.x, lump.at.y + lump.at.z * sa, lump.at.y, lump.half, lump.round, lump.seed, lump.rough, lump.shown)
            for (k, axis) in [SIMD3(1.0, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)].enumerated() {
                let v = lump.turn.act(axis)
                put(408 + n * 17 + k * 3, v.x, v.y * ca + v.z * sa, v.z * ca - v.y * sa)
            }
        }
        // Ice of the picture's own would stand double beside what still lies in the glass, crushed ice is all of it the picture's.
        let sharp = drink.hasIce && drink.iceKind != .crushed ? 0.30 : 0.75
        put(672, max(0, (rest.apart == nil ? glass.finish : 0.5 + 0.5 * poured) - 0.35) / 0.65 * sharp)
        put(673, drink.lidded(poured), drink.met(poured) ?? -1)
        if let two = rest.apart {
            let levels = drink.sides(max(poured, 0.0001))
            put(8, levels.0)
            put(675, levels.1, two[0], two[1], two[2], two[3])
        }
        return a
    }

    /// The colour takes from the moment the last piece lands, slower as it dries.
    private static func bloom(_ gate: Double) -> Double { 1 - pow(1 - gate, 1.9) }
}
