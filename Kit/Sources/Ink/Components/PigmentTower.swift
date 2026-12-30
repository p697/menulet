import CoreGraphics
import Foundation

/// What has to be known of a glass before another one can stand on it. Measured from its own picture in shares of the painted
/// height: across from the middle of its foot, and up from the ground.
public struct TowerGlass: Sendable {
    /// Its outline from the top down, one stretch for each row; nothing where a row is empty.
    public let rows: [ClosedRange<Double>?]
    /// How high the rim is, and half its width and that of the foot. What hangs on the rim is left out.
    public let rim: Double, mouth: Double, foot: Double
    /// The glass without what stands above it, by which all glasses are brought to one scale.
    public let body: Double
    /// Where the middle of the foot is, in shares of the painted width.
    public let axis: Double
    /// Whether most of what hangs on the glass hangs over its right side.
    public let dressedRight: Bool

    public init(_ cup: CupCutout, rows count: Int = 32) {
        let w = 160, h = max(1, cup.image.height * w / max(1, cup.image.width)), box = cup.bounds, stance = MemphisBrush.stance(cup)
        var rows = [ClosedRange<Double>?](repeating: nil, count: count)
        if let film = PigmentEasel.canvas(w, h, scale: 1) {
            PigmentEasel.put(cup.image, in: CGRect(x: 0, y: 0, width: w, height: h), on: film)
            let across = cup.aspect / (box.width * Double(w)), start = (box.minX + stance.middle * box.width) * Double(w)
            if let pixels = PigmentEasel.pixels(film) {
                for y in 0..<h {
                    let share: Double = ((Double(y) + 0.5) / Double(h) - box.minY) / box.height, row = Int(share * Double(count))
                    guard rows.indices.contains(row) else { continue }
                    var (left, right) = (w, -1)
                    for x in 0..<w where pixels.bytes[(y * w + x) * 4 + 3] > 60 { (left, right) = (min(left, x), max(right, x)) }
                    guard right > left else { continue }
                    let found = (Double(left) - start) * across...(Double(right + 1) - start) * across
                    rows[row] = rows[row].map { min($0.lowerBound, found.lowerBound)...max($0.upperBound, found.upperBound) } ?? found
                }
            }
        }
        (self.rows, axis, foot, body) = (rows, stance.middle, stance.width * cup.aspect / 2, cup.body)
        // A glass is as wide to one side as to the other; whatever goes beyond that is a slice of orange or a handle. Its rim is
        // where it first is nearly as wide as below, whatever is heaped up inside.
        let wide = rows.map { row in row.map { max(0, min(-$0.lowerBound, $0.upperBound)) } ?? 0 }, most = wide.prefix(count * 6 / 10).max() ?? 0
        let first = wide.firstIndex { $0 > most * 0.75 } ?? 0
        mouth = wide[first..<min(count, first + 3)].max() ?? most
        rim = most > 0 ? 1 - Double(first) / Double(count) : cup.body
        dressedRight = rows.reduce(0.0) { sum, row in sum + (row.map { $0.lowerBound + $0.upperBound } ?? 0) } >= 0
    }
}

extension PigmentEasel {
    /// A pale moon printed in one colour on the flat `sky`, its seas and its far side dusted with a second, warmer one. It ends at
    /// `horizon`; below that the page is as flat as the sky.
    public func moon(_ middle: CGPoint, radius: Double, horizon: Double, sky: RGB, pale: RGB, dust: RGB, mirrored: Bool) {
        page.ink(sky)
        page.fill(CGRect(x: 0, y: 0, width: Self.across, height: tall))
        var pixels = Pixels(width: width, height: min(height, Int(horizon * scale)), bytes: [])
        func bytes(_ color: RGB) -> [UInt8] { [UInt8(color.r * 255), UInt8(color.g * 255), UInt8(color.b * 255)] }
        let light = bytes(pale), warm = bytes(dust), wide = pixels.width, high = pixels.height
        pixels.bytes = [UInt8](unsafeUninitializedCapacity: wide * high * 4) { out, count in
            for row in 0..<high {
                let y = (Double(row) + 0.5) / scale, dy = (y - middle.y) / radius
                for column in 0..<wide {
                    let across = (Double(column) + 0.5) / scale, x = mirrored ? Self.across - across : across, dx = (x - middle.x) / radius
                    let off = (dx * dx + dy * dy).squareRoot(), at = (row * wide + column) * 4
                    // Seas, and shade that gathers towards the lower far edge.
                    // Laid askew and bent, or the noise shows the squares it is made of.
                    let u = x * 0.83 + y * 0.56, v = y * 0.83 - x * 0.56, bend = Self.grain(v / 130 + 4.1, u / 130 + 8.6) * 120
                    let wash = Self.grain((u + bend) / 210 + 7.3, (v - bend) / 210 + 2.1), wisp = Self.grain((v + bend) / 82 + 1.7, u / 82 + 9.4)
                    let sea = Self.smooth(0.5, 0.74, wash * 0.7 + wisp * 0.3)
                    let depth: Double = off * 0.55 + dx * 0.375 + dy * 0.6
                    let shade = Self.smooth(0.2, 1.25, depth), dense: Double = 0.16 + sea * 0.2 + shade * 0.34
                    let speck = sea + shade > 0.02 && Self.grain(u / 1.7 + 31, v / 1.7 + 57) < dense
                    let color = speck ? warm : light
                    for k in 0..<3 { out[at + k] = color[k] }
                    let edge: Double = (1 - off) * radius * scale + 0.5
                    out[at + 3] = UInt8(max(0, min(1, edge)) * 255)
                }
            }
            count = out.count
        }
        guard let image = Self.image(pixels) else { return }
        Self.put(image, in: CGRect(x: 0, y: 0, width: Self.across, height: Double(pixels.height) / scale), on: page)
    }

    /// A glass standing with the middle of its foot on `foot`, leaning by `degrees`, turned the other way round when `flipped`.
    public func stand(_ cup: CupCutout, axis: Double, tall: Double, on foot: CGPoint, degrees: Double, flipped: Bool) {
        let w = tall * cup.aspect / cup.bounds.width, h = tall / cup.bounds.height
        page.saveGState()
        page.translateBy(x: foot.x, y: foot.y)
        page.rotate(by: degrees * .pi / 180)
        if flipped { page.scaleBy(x: -1, y: 1) }
        Self.put(cup.image, in: CGRect(x: -(cup.bounds.minX + axis * cup.bounds.width) * w, y: -cup.bounds.maxY * h, width: w, height: h), on: page)
        page.restoreGState()
    }
}
