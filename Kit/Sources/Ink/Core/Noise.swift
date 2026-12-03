import CoreGraphics
import Foundation

/// Small, fast, deterministic random generator (SplitMix64). Same seed, same drawing, every launch.
public struct InkRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    public init(_ text: String) { self.init(seed: InkRandom.hash(text)) }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform value in `range`.
    public mutating func value(_ range: ClosedRange<CGFloat>) -> CGFloat {
        CGFloat.random(in: range, using: &self)
    }

    /// Stable FNV-1a hash so string seeds do not depend on Swift's per-launch hashing.
    public static func hash(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        return hash
    }
}

/// Seamless square tiles of smooth random values, for textures generated once and tiled.
enum NoiseTile {
    /// White noise softened by `passes` box blurs of `radius`, stretched to fill 0...1.
    static func field(size: Int, passes: Int, radius: Int, random: inout InkRandom) -> [Double] {
        var values = (0..<size * size).map { _ in Double(random.value(0...1)) }
        for _ in 0..<passes { values = boxBlur(values, size: size, radius: radius) }
        let low = values.min() ?? 0, high = values.max() ?? 1
        return values.map { ($0 - low) / max(high - low, 0.0001) }
    }

    /// Wraps at the edges so the tile stays seamless.
    private static func boxBlur(_ values: [Double], size: Int, radius: Int) -> [Double] {
        let taps = Double(2 * radius + 1)
        var rows = values, result = values
        for y in 0..<size {
            for x in 0..<size {
                var sum = 0.0
                for offset in -radius...radius { sum += values[y * size + (x + offset + size) % size] }
                rows[y * size + x] = sum / taps
            }
        }
        for y in 0..<size {
            for x in 0..<size {
                var sum = 0.0
                for offset in -radius...radius { sum += rows[((y + offset + size) % size) * size + x] }
                result[y * size + x] = sum / taps
            }
        }
        return result
    }

    /// An opaque grey tile.
    static func grayImage(_ values: [Double], size: Int) -> CGImage {
        image(bytes: values.map(byte), size: size, bitsPerPixel: 8, alpha: .none)
    }

    /// A grey tile with alpha, each pixel `(white, alpha)` in 0...1: light and dark specks in one image.
    static func image(size: Int, _ pixel: (Int) -> (white: Double, alpha: Double)) -> CGImage {
        var bytes = [UInt8](repeating: 0, count: size * size * 2)
        for index in 0..<size * size {
            let (white, alpha) = pixel(index)
            bytes[index * 2] = byte(white * alpha)
            bytes[index * 2 + 1] = byte(alpha)
        }
        return image(bytes: bytes, size: size, bitsPerPixel: 16, alpha: .premultipliedLast)
    }

    private static func byte(_ value: Double) -> UInt8 { UInt8(max(0, min(255, value * 255))) }

    private static func image(bytes: [UInt8], size: Int, bitsPerPixel: Int, alpha: CGImageAlphaInfo) -> CGImage {
        CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: bitsPerPixel, bytesPerRow: size * bitsPerPixel / 8,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue),
                provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }
}

/// Smooth 1D value noise in roughly [-1, 1], used to make lines wobble like a hand.
struct Wobble: Sendable {
    private let values: [CGFloat]

    init(seed: UInt64, count: Int = 64) {
        var random = InkRandom(seed: seed)
        values = (0..<count).map { _ in random.value(-1...1) }
    }

    /// `t` is in "cycles": the noise completes about one undulation per unit.
    func callAsFunction(_ t: CGFloat) -> CGFloat {
        let n = values.count
        let x = t.truncatingRemainder(dividingBy: CGFloat(n)) + (t < 0 ? CGFloat(n) : 0)
        let i = Int(x) % n
        let f = x - CGFloat(Int(x))
        let smooth = f * f * (3 - 2 * f)
        return values[i] * (1 - smooth) + values[(i + 1) % n] * smooth
    }
}
