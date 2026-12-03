import SwiftUI

/// Procedural paper grain: soft fibres plus a few specks. Generated once, tiled everywhere.
public enum PaperGrain {
    public static let size = 192

    /// Mostly-white noise for `multiply` on light paper: darkens by a few percent on average.
    public static let image: CGImage = make(seed: 7, size: size, light: true)
    /// Mostly-black noise for `screen` on the chalkboard.
    public static let dark: CGImage = make(seed: 7, size: size, light: false)

    static func make(seed: UInt64, size: Int, light: Bool) -> CGImage {
        var random = InkRandom(seed: seed)
        var raw = [Double](repeating: 0, count: size * size)
        for i in raw.indices { raw[i] = Double(random.value(-1...1)) }
        // Two box-blur passes give a soft, fibrous texture instead of TV static.
        for _ in 0..<2 {
            var blurred = raw
            for y in 0..<size {
                for x in 0..<size {
                    var sum = 0.0
                    for dy in -1...1 {
                        for dx in -2...2 {
                            sum += raw[((y + dy + size) % size) * size + (x + dx + size) % size]
                        }
                    }
                    blurred[y * size + x] = sum / 15
                }
            }
            raw = blurred
        }
        var bytes = [UInt8](repeating: 0, count: size * size)
        for i in bytes.indices {
            // Distance from white: fibres from the blurred field, fine tooth from per-pixel noise, rare specks.
            var depth = abs(raw[i]) * 0.9 + Double(random.value(0...0.07))
            if random.value(0...1) < 0.0006 { depth += 0.3 }
            let v = light ? 1 - depth : depth
            bytes[i] = UInt8(max(0, min(255, v * 255)))
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(
            width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: size,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )!
    }
}

/// Full-bleed paper (or chalkboard) background with subtle grain.
public struct PaperBackground: View {
    @Environment(\.inkTheme) private var theme

    public init() {}

    public var body: some View {
        theme.paper
            .overlay {
                Image(decorative: theme.isNight ? PaperGrain.dark : PaperGrain.image, scale: 2)
                    .resizable(resizingMode: .tile)
                    .blendMode(theme.isNight ? .screen : .multiply)
                    .opacity(theme.artStyle == .watercolor ? 0.15 : (theme.isNight ? 0.25 : 0.2))
            }
            .ignoresSafeArea()
    }
}

extension GraphicsContext {
    func tile(_ texture: CGImage, scale: CGFloat, over bounds: CGRect) {
        let image = resolve(Image(decorative: texture, scale: scale))
        let side = CGFloat(texture.width) / scale
        var y = floor(bounds.minY / side) * side
        while y < bounds.maxY {
            var x = floor(bounds.minX / side) * side
            while x < bounds.maxX {
                draw(image, in: CGRect(x: x, y: y, width: side, height: side))
                x += side
            }
            y += side
        }
    }

    /// Lays printed-ink texture over whatever was just drawn inside `clip`, like a risograph print.
    public func grain(in clip: Path, bounds: CGRect, strength: Double, night: Bool) {
        var layer = self
        layer.clip(to: clip)
        layer.opacity *= strength
        layer.blendMode = night ? .screen : .multiply
        let tile = CGFloat(PaperGrain.size) / 2
        let image = layer.resolve(Image(decorative: night ? PaperGrain.dark : PaperGrain.image, scale: 2))
        var y = floor(bounds.minY / tile) * tile
        while y < bounds.maxY {
            var x = floor(bounds.minX / tile) * tile
            while x < bounds.maxX {
                layer.draw(image, in: CGRect(x: x, y: y, width: tile, height: tile))
                x += tile
            }
            y += tile
        }
    }
}
