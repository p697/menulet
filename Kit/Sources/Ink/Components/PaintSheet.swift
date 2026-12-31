import Accelerate
import Catalog
import CoreGraphics
import Foundation
import ImageIO

/// What `scripts/animation/pour-masks/cut.py` measured on a print, in hundredths of its side.
public struct PaintCut: Decodable, Sendable {
    let cx: Double
    let foot: Double
    let top: Double
    /// How far the drawing reaches to either side, garnish and handle included.
    let left: Double
    let right: Double
    /// The room inside the wall from the surface down: row, half width, middle, and how round a surface looks there.
    let profile: [[Double]]

    static let all: [String: PaintCut] = {
        guard let url = Bundle.drinkArt.url(forResource: "pour", withExtension: "json", subdirectory: "Coast"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: PaintCut].self, from: data)) ?? [:]
    }()

    func halfWidth(at row: Double) -> Double { measure(1, at: row) }
    func middle(at row: Double) -> Double { measure(2, at: row) }
    func roundness(at row: Double) -> Double { measure(3, at: row) }

    private func measure(_ column: Int, at row: Double) -> Double {
        for (above, below) in zip(profile, profile.dropFirst()) where row <= below[0] {
            let run = max(below[0] - above[0], 0.001)
            return above[column] + (below[column] - above[column]) * max(0, (row - above[0]) / run)
        }
        return profile.last?[column] ?? 0
    }

    /// Where the surface stands once `share` of the drink is in the glass. A martini fills fast at the point and slowly
    /// at the rim, as the real one does.
    func levels(steps: Int = 80) -> [Double] {
        guard let first = profile.first?[0], let last = profile.last?[0], last > first else { return [0.5, 0.5] }
        let rows = (0...steps).map { last - (last - first) * Double($0) / Double(steps) }
        var sum = [0.0]
        for row in rows.dropFirst() { sum.append(sum[sum.count - 1] + max(0.01, pow(halfWidth(at: row), 2))) }
        let total = sum[steps]
        var at = 0
        return (0...steps).map { step in
            let share = total * Double(step) / Double(steps)
            while at < steps - 1, sum[at + 1] < share { at += 1 }
            let part = (share - sum[at]) / (sum[at + 1] - sum[at])
            return (rows[at] + (rows[at + 1] - rows[at]) * min(1, max(0, part))) / 100
        }
    }
}

/// The one picture `Paint.metal` reads: the print; beside it its cut (object, how far inside the wall, garnish) over its soft light and
/// a tile of noise; and beside those the drink alone, as wet paint shows it before it has dried into the print.
enum PaintSheet {
    private static let side = 864, half = 432, wide = side + half * 2

    /// Decoded away from the main thread; `PaintStage` keeps the last few.
    @concurrent static func load(_ id: String) async -> CGImage? {
        guard let art = CoastArt.master(id),
              let url = Bundle.drinkArt.url(forResource: id, withExtension: "webp", subdirectory: "Coast/pour"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil), let cut = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return make(art: art, cut: cut)
    }

    /// Any plate can be poured that comes with its cut.
    static func make(art: CGImage, cut: CGImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let page = CGContext(data: nil, width: wide, height: side, bitsPerComponent: 8, bytesPerRow: wide * 4,
                                   space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let small = CGContext(data: nil, width: half, height: half, bitsPerComponent: 8, bytesPerRow: half * 4,
                                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let pixels = page.data?.assumingMemoryBound(to: UInt8.self),
              let colours = small.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        page.interpolationQuality = .high
        page.draw(art, in: CGRect(x: 0, y: 0, width: side, height: side))
        page.draw(cut, in: CGRect(x: side, y: half, width: half, height: half))
        small.interpolationQuality = .high
        small.draw(art, in: CGRect(x: 0, y: 0, width: half, height: half))
        // The shader's own weights: a grey of the system's reads a deep red as lighter than its own light, and hatches it all over.
        var soft = (0..<half * half).map { UInt8((Int(colours[$0 * 4]) * 77 + Int(colours[$0 * 4 + 1]) * 151 + Int(colours[$0 * 4 + 2]) * 28) >> 8) }
        blur(&soft, 13)
        let wet = drink(colours, pixels + side * 4)
        for y in 0..<half {
            let row = pixels + ((half + y) * wide + side) * 4, over = pixels + (y * wide + side + half) * 4
            for x in 0..<half {
                row[x * 4] = soft[y * half + x]
                row[x * 4 + 1] = 0
                row[x * 4 + 2] = noise[y * half + x]
                row[x * 4 + 3] = 255
                for e in 0..<3 { over[x * 4 + e] = wet[e][y * half + x] }
                over[x * 4 + 3] = 255
            }
        }
        return page.makeImage()
    }

    /// A few box blurs come close to a wide gaussian.
    private static func blur(_ plane: inout [UInt8], _ size: UInt32) {
        var spare = [UInt8](repeating: 0, count: plane.count)
        let flags = vImage_Flags(kvImageEdgeExtend)
        plane.withUnsafeMutableBytes { one in
            spare.withUnsafeMutableBytes { two in
                var a = vImage_Buffer(data: one.baseAddress, height: vImagePixelCount(half), width: vImagePixelCount(half), rowBytes: half), b = a
                b.data = two.baseAddress
                for _ in 0..<2 {
                    vImageBoxConvolve_Planar8(&a, &b, nil, 0, 0, size, size, 0, flags)
                    vImageBoxConvolve_Planar8(&b, &a, nil, 0, 0, size, size, 0, flags)
                }
            }
        }
    }

    private static func blurred(_ plane: [Int], _ size: UInt32) -> [UInt8] {
        var out = plane.map { UInt8($0) }
        blur(&out, size)
        return out
    }

    /// The colours inside the glass run together, and nothing of the wall, the garnish or the paper runs in with them.
    private static func drink(_ colours: UnsafeMutablePointer<UInt8>, _ cut: UnsafeMutablePointer<UInt8>) -> [[UInt8]] {
        // How far a pixel lies inside the wall is in the cut's green, half on it; the wall itself is drawn some way in.
        let inside = (0..<half * half).map { at -> Int in
            let mask = cut + (at / half * wide + at % half) * 4
            return max(0, min(255, (Int(mask[1]) - 146) * 12)) * (255 - Int(mask[2])) / 255
        }
        // Close by where there is drink enough, from further off along the wall and under a slice of fruit.
        let near = blurred(inside, 7), far = blurred(inside, 41)
        return (0..<3).map { e in
            let plane = inside.indices.map { Int(colours[$0 * 4 + e]) * inside[$0] / 255 }, close = blurred(plane, 7), wide = blurred(plane, 41)
            return inside.indices.map { at in
                func colour(_ sum: [UInt8], _ weight: [UInt8]) -> Int { weight[at] > 3 ? min(255, Int(sum[at]) * 255 / Int(weight[at])) : 255 }
                let share = min(96, Int(near[at])), rest = share < 96 ? colour(wide, far) * (96 - share) : 0
                return UInt8((colour(close, near) * share + rest) / 96)
            }
        }
    }

    /// The fruit of a drink, lifted off its sheet for a line of text.
    static func fruit(_ sheet: CGImage, _ rest: PaintRest) -> [CGImage] {
        rest.fruit.compactMap { box in
            let wide = box[2] - box[0], tall = box[3] - box[1], k = 66 / max(wide, tall), size = (Int(wide * k), Int(tall * k))
            func pixels(_ x: Int, _ y: Int, _ side: Int) -> CGContext? {
                let from = CGRect(x: Double(x) + box[0] * Double(side), y: Double(y) + box[1] * Double(side), width: wide * Double(side), height: tall * Double(side))
                guard size.0 > 0, size.1 > 0, let part = sheet.cropping(to: from), let space = CGColorSpace(name: CGColorSpace.sRGB),
                      let page = CGContext(data: nil, width: size.0, height: size.1, bitsPerComponent: 8, bytesPerRow: size.0 * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
                page.interpolationQuality = .high
                page.draw(part, in: CGRect(x: 0, y: 0, width: size.0, height: size.1))
                return page
            }
            guard let art = pixels(0, 0, side), let cut = pixels(side, 0, half), let out = art.data?.assumingMemoryBound(to: UInt8.self), let mask = cut.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            for n in 0..<size.0 * size.1 {
                let isAbove = box[1] + Double(n / size.0) / k < rest.rim[1], known = Int(rest.isOpaque && isAbove ? max(mask[n * 4], mask[n * 4 + 2]) : mask[n * 4 + 2])
                // As the glass has it: the paper round its edge stays behind.
                let solid = max(0, min(255, (known - 77) * 255 / 81))
                for e in 0..<3 { out[n * 4 + e] = UInt8(Int(out[n * 4 + e]) * solid / 255) }
                out[n * 4 + 3] = UInt8(solid)
            }
            return art.makeImage()
        }
    }

    /// Four octaves of soft noise that tile without a seam.
    private static let noise: [UInt8] = {
        var seed = 11
        func random() -> Float { seed = seed * 16_807 % 2_147_483_647; return Float(seed) / 2_147_483_647 }
        let octaves = [8, 16, 32, 64].map { size in (size, (0..<size * size).map { _ in random() }) }
        var tile = [UInt8](repeating: 0, count: half * half)
        for y in 0..<half {
            for x in 0..<half {
                var value: Float = 0, weight: Float = 0.5
                for (size, grid) in octaves {
                    let u = Float(x * size) / Float(half), v = Float(y * size) / Float(half)
                    let i = Int(u), j = Int(v), i1 = (i + 1) % size, j1 = (j + 1) % size
                    let f = (u - Float(i)) * (u - Float(i)) * (3 - 2 * (u - Float(i))), h = (v - Float(j)) * (v - Float(j)) * (3 - 2 * (v - Float(j)))
                    let top = grid[j * size + i] * (1 - f) + grid[j * size + i1] * f
                    let low = grid[j1 * size + i] * (1 - f) + grid[j1 * size + i1] * f
                    value += weight * (top * (1 - h) + low * h)
                    weight *= 0.5
                }
                tile[y * half + x] = UInt8(min(255, value / 0.9375 * 255))
            }
        }
        return tile
    }()
}
