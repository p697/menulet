import Catalog
import CoreGraphics
import Foundation

/// A stain of thin watercolour that dried on its own: pale and grainy inside, darker where the water stopped.
public struct WashStain {
    let middle: CGPoint, wide: Double, high: Double, color: RGB, seed: Double
    public init(middle: CGPoint, wide: Double, high: Double, color: RGB, seed: Int) {
        (self.middle, self.wide, self.high, self.color, self.seed) = (middle, wide, high, color, Double(seed))
    }

    /// What colour the picture of a drink leaves behind: its strongest ones, together. Coffee turns to toffee, not to grey.
    public static func color(of cup: CupCutout) -> RGB {
        let side = 48, whole = CGRect(x: -cup.bounds.minX * Double(side) / cup.bounds.width, y: -cup.bounds.minY * Double(side) / cup.bounds.height,
                                      width: Double(side) / cup.bounds.width, height: Double(side) / cup.bounds.height)
        guard let film = PigmentEasel.canvas(side, side, scale: 1) else { return RGB(r: 0.8, g: 0.8, b: 0.7) }
        PigmentEasel.put(cup.image, in: whole, on: film)
        let bytes = PigmentEasel.pixels(film)?.bytes ?? []
        var sum = SIMD3<Double>.zero, all = 0.0
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let c = SIMD3(Double(bytes[i]), Double(bytes[i + 1]), Double(bytes[i + 2])) / 255, weight = (c.max() - c.min()) * Double(bytes[i + 3])
            sum += c * weight
            all += weight
        }
        let mean = sum / max(1, all)
        var c = RGB(r: mean.x, g: mean.y, b: mean.z).lab
        c.x = min(0.86, max(0.68, c.x))
        let chroma = max(0.001, (c.y * c.y + c.z * c.z).squareRoot()), wanted = min(0.15, max(0.115, chroma))
        return RGB(lab: [c.x, c.y * wanted / chroma, c.z * wanted / chroma])
    }

    /// Soaks into whatever is on the page already.
    public func soak(into easel: PigmentEasel) {
        // The edge wanders by up to a third of the radius.
        let area = CGRect(x: middle.x - wide * 1.4, y: middle.y - high * 1.4, width: wide * 2.8, height: high * 2.8)
            .intersection(CGRect(x: 0, y: 0, width: PigmentEasel.across, height: easel.tall))
        let w = Int(area.width * easel.scale), h = Int(area.height * easel.scale), unit = 1 / easel.scale, shift = seed * 7.3
        guard !area.isEmpty, w > 0, h > 0 else { return }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ink = [color.r, color.g, color.b].map { UInt8(max(0, min(1, $0)) * 255) }
        bytes.withUnsafeMutableBufferPointer { out in
            for row in 0..<h {
                let y: Double = area.minY + (Double(row) + 0.5) * unit
                for column in 0..<w {
                    let x: Double = area.minX + (Double(column) + 0.5) * unit, across: Double = (x - middle.x) / wide, down: Double = (y - middle.y) / high
                    let far: Double = (across * across + down * down).squareRoot()
                    guard far < 1.4 else { continue }
                    let bays: Double = (Self.cloud(x / 150 + shift, y / 150) - 0.5) * 0.6, ripples: Double = (Self.cloud(x / 30, y / 30 + shift) - 0.5) * 0.11
                    // The water stops before the edge of the page does: the page may lie on paper of its own colour.
                    let edge: Double = min(x, PigmentEasel.across - x, y, easel.tall - y) / min(wide, high)
                    let bank: Double = 1.04 + (bays + 0.3) * 0.62 + ripples - edge, away = far + bays + ripples
                    // Round where the two meet, as water is.
                    let near = max(0, 0.34 - abs(away - bank)) / 0.34
                    let shore: Double = max(away, bank) + near * near * 0.085
                    guard shore < 1 else { continue }
                    let within = 1 - PigmentEasel.smooth(0.975, 1, shore), rim: Double = (shore - 0.968) / 0.02
                    let drift: Double = (Self.cloud(x / 95 + shift, y / 115) - 0.5) * 0.42, tooth: Double = (PigmentEasel.grain(x / 3.1, y / 3.1) - 0.5) * 0.09
                    let pool: Double = 0.20 + 0.20 * PigmentEasel.smooth(0, 1, shore) + drift + tooth
                    let depth: Double = within * (max(0.05, pool) + 0.2 * exp(-rim * rim)), i = (row * w + column) * 4
                    for k in 0..<3 { out[i + k] = ink[k] }
                    out[i + 3] = UInt8(min(1, depth) * 255)
                }
            }
        }
        guard let image = PigmentEasel.image(.init(width: w, height: h, bytes: bytes)) else { return }
        easel.page.saveGState()
        easel.page.setBlendMode(.multiply)
        PigmentEasel.put(image, in: area, on: easel.page)
        easel.page.restoreGState()
    }

    private static func cloud(_ x: Double, _ y: Double) -> Double {
        let one: Double = PigmentEasel.grain(x, y) * 0.56, two: Double = PigmentEasel.grain(x * 2.1 + 9, y * 2.1 + 4) * 0.28
        return one + two + PigmentEasel.grain(x * 4.3 + 31, y * 4.3 + 17) * 0.16
    }
}
