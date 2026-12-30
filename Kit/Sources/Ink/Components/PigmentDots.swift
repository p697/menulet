import CoreGraphics
import Foundation

/// A brush that only ever touches the canvas with its tip. Dots are gathered first, in 1/1080 of the page's width, and set down
/// in one go. Colours are OKLab: lightness, green to red, blue to yellow.
public struct PigmentDots {
    public typealias Tone = SIMD3<Double>
    private struct Dot { let x: Float, y: Float, r: Float, red: Float, green: Float, blue: Float }
    private var dots: [Dot] = []
    public var dice: PigmentDice

    public init(seed: Int) {
        dice = PigmentDice(seed)
        dots.reserveCapacity(120_000)
    }

    public mutating func touch(_ x: Double, _ y: Double, _ r: Double, _ tone: Tone) {
        let c = RGB(lab: tone)
        dots.append(Dot(x: Float(x), y: Float(y), r: Float(r), red: Float(c.r * 255), green: Float(c.g * 255), blue: Float(c.b * 255)))
    }

    /// Spots `gap` apart all over `area`, packed like a honeycomb and shaken a little, so they cover evenly and never line up.
    public mutating func scatter(_ area: CGRect, gap: Double, shake: Double = 0.3, _ place: (inout PigmentDots, Double, Double) -> Void) {
        let down = gap * 0.866
        var y = area.minY + down / 2, odd = false
        while y < area.maxY + down / 2 {
            var x = area.minX + (odd ? gap : gap / 2)
            while x < area.maxX + gap / 2 {
                place(&self, x + (dice.next() - 0.5) * 2 * shake * gap, y + (dice.next() - 0.5) * 2 * shake * gap)
                x += gap
            }
            y += down
            odd.toggle()
        }
    }

    /// One of the unmixed colours that together, seen from a step back, make `tone`: itself, the warm light on it, the cool air
    /// in its shadow, a tint, or a spark of its opposite. `play` is how far they stray, 0–1.
    public mutating func part(of tone: Tone, play: Double) -> Tone {
        let z = dice.next(), drift = (dice.next() - 0.5) * 0.05 * play
        let shift: Tone = z < 0.40 ? [0, tone.y * 0.18, tone.z * 0.18]
            : z < 0.60 ? [0.05, 0.028, 0.062]
            : z < 0.80 ? [-0.075, 0.006, -0.085]
            : z < 0.93 ? [0.10, -tone.y * 0.35, -tone.z * 0.35]
            : [-0.02, -tone.y * 1.2, -tone.z * 1.2]
        return tone + shift * play + [drift, 0, 0]
    }

    /// Sets every dot down on the page, in the order they were made. Paint stands a little proud: each is lit from the top left.
    public func press(on page: inout PigmentEasel.Pixels) {
        let w = page.width, h = page.height, scale = Float(w) / Float(PigmentEasel.across)
        page.bytes.withUnsafeMutableBufferPointer { p in
            for dot in dots {
                let x = dot.x * scale, y = dot.y * scale, r = dot.r * scale, reach = r + 0.5, lit = 3 / max(1, r)
                let left = max(0, Int(x - reach)), right = min(w - 1, Int(x + reach) + 1), top = max(0, Int(y - reach)), foot = min(h - 1, Int(y + reach) + 1)
                guard left <= right, top <= foot else { continue }
                for j in top...foot {
                    let dy = Float(j) + 0.5 - y
                    for i in left...right {
                        let dx = Float(i) + 0.5 - x, far = dx * dx + dy * dy
                        guard far < reach * reach else { continue }
                        let cover = min(1, reach - far.squareRoot()), light = -(dx + dy) * lit, k = (j * w + i) * 4
                        p[k] = UInt8(min(255, max(0, Float(p[k]) * (1 - cover) + (dot.red + light) * cover)))
                        p[k + 1] = UInt8(min(255, max(0, Float(p[k + 1]) * (1 - cover) + (dot.green + light) * cover)))
                        p[k + 2] = UInt8(min(255, max(0, Float(p[k + 2]) * (1 - cover) + (dot.blue + light) * cover)))
                    }
                }
            }
        }
    }
}

extension PigmentEasel.Draft {
    /// Between the pixels of a very small draft lies a smooth field. Colour as painted (not premultiplied), 0–1, and how much of
    /// it there is.
    public func soft(_ x: Double, _ y: Double) -> (color: RGB, cover: Double) {
        let u = min(Double(width) - 1.001, max(0, x * scale - 0.5)), v = min(Double(height) - 1.001, max(0, y * scale - 0.5))
        let i = Int(u), j = Int(v), s = u - Double(i), t = v - Double(j)
        func at(_ i: Int, _ j: Int) -> SIMD4<Double> {
            let k = (j * width + i) * 4
            return SIMD4(Double(bytes[k]), Double(bytes[k + 1]), Double(bytes[k + 2]), Double(bytes[k + 3]))
        }
        let top = at(i, j) * (1 - s) + at(i + 1, j) * s, low = at(i, j + 1) * (1 - s) + at(i + 1, j + 1) * s, c = top * (1 - t) + low * t, a = max(1, c.w)
        return (RGB(r: min(1, c.x / a), g: min(1, c.y / a), b: min(1, c.z / a)), c.w / 255)
    }

    /// The glasses filled in: whatever can't be reached from the edge of the page is inside one, however clear it is.
    public func silhouette() -> PigmentSilhouette {
        var open = [Bool](repeating: false, count: width * height), next = [0]
        open[0] = true
        while let i = next.popLast() {
            let x = i % width
            for j in [x > 0 ? i - 1 : -1, x < width - 1 ? i + 1 : -1, i - width, i + width] where j >= 0 && j < open.count && !open[j] && mask[j] <= 45 {
                open[j] = true
                next.append(j)
            }
        }
        return PigmentSilhouette(width: width, height: height, scale: scale, open: open)
    }
}

public struct PigmentSilhouette {
    let width: Int, height: Int, scale: Double, open: [Bool]

    public func holds(_ x: Double, _ y: Double) -> Bool {
        !open[min(height - 1, max(0, Int(y * scale))) * width + min(width - 1, max(0, Int(x * scale)))]
    }

    /// Spots along the outline, no two nearer than `gap`, like beads on a string.
    public func beads(gap: Double) -> [CGPoint] {
        guard width > 2, height > 2 else { return [] }
        let near = gap * scale, cell = near / 2.squareRoot(), across = Int(Double(width) / cell) + 5
        var taken = [CGPoint?](repeating: nil, count: across * (Int(Double(height) / cell) + 5)), beads: [CGPoint] = []
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let i = y * width + x
                guard !open[i], open[i - 1] || open[i + 1] || open[i - width] || open[i + width] else { continue }
                let spot = CGPoint(x: x, y: y), at = (Int(Double(y) / cell) + 2) * across + Int(Double(x) / cell) + 2
                let crowded = (-2...2).contains { v in (-2...2).contains { u in taken[at + v * across + u].map { hypot($0.x - spot.x, $0.y - spot.y) < near } ?? false } }
                guard !crowded else { continue }
                taken[at] = spot
                beads.append(CGPoint(x: (Double(x) + 0.5) / scale, y: (Double(y) + 0.5) / scale))
            }
        }
        return beads
    }
}
