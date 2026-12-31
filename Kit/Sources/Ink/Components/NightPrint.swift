import Accelerate
import CoreGraphics
import Foundation
import ImageIO

/// A print as it looks by lamplight on dark paper: the drink, fruit and bottles keep their paint, clear glass is left as
/// the light along its edges, and the wash behind glows faintly. The paper itself is gone.
///
/// The prints of drinks come with a cut (object, room inside the glass, garnish) from `scripts/animation/pour-masks/cut.py`, bottles,
/// fruit and tools with an outline from `lift.swift` beside it; anything else is lifted off its paper by colour.
enum NightPrint {
    static func make(_ key: String) -> CGImage? {
        guard let art = CoastArt.master(key) else { return nil }
        return Sheet(art).flatMap { sheet in
            var sheet = sheet
            let outline = Bundle.drinkArt.url(forResource: key, withExtension: "webp", subdirectory: "Coast/outline")
                .flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
            // A white crown on white paper has nothing to be told apart by.
            return sheet.lit(cut: CoastArt.matte(key), outline: outline, solidGlass: key == "ramos_gin_fizz", brimming: brimming.contains(key) || OwnPlate.isBrimming(key), holes: holes[key] ?? [], fill: PaintCut.of(key)?.profile.first, heap: OwnPlate.heap(key))
        }
    }

    /// Drinks with foam, cream, ice or fruit up to their rim, which hide the glass behind them. Any other glass is empty
    /// over its liquid and seen through.
    private static let brimming: Set<String> = {
        guard let url = Bundle.drinkArt.url(forResource: "brimming", withExtension: "json", subdirectory: "Coast"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode(Set<String>.self, from: data)) ?? []
    }()

    /// Where the page is seen through a print: inside a handle. One point in each hole, in hundredths.
    private static let holes: [String: [(Float, Float)]] = [
        "moscow_mule": [(76, 52)], "virgin_mule": [(77, 55)]
    ]

    /// One at a time: a page of prints asks for all of them at once.
    actor Press {
        static let shared = Press()

        func print(_ key: String, small: Bool) -> CGImage? {
            guard !Task.isCancelled, let print = NightPrint.make(key) else { return nil }
            return small ? NightPrint.reduced(print) : print
        }
    }

    /// The longer side of a small print, in pixels.
    static let smallSide = 420

    private static func reduced(_ print: CGImage) -> CGImage {
        let ratio = CGFloat(smallSide) / CGFloat(max(print.width, print.height))
        guard ratio < 1 else { return print }
        let width = Int((CGFloat(print.width) * ratio).rounded()), height = Int((CGFloat(print.height) * ratio).rounded())
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: print.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return print }
        context.interpolationQuality = .high
        context.draw(print, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? print
    }

    private typealias Plane = [Float]

    /// One print in floating point. Distances are written for a print 420 across.
    private struct Sheet {
        let width: Int, height: Int, unit: Float
        var red: Plane, green: Plane, blue: Plane

        init?(_ image: CGImage) {
            width = image.width; height = image.height
            guard width > 16, height > 16, let planes = Self.planes(image, width, height) else { return nil }
            unit = Float(max(width, height)) / 420
            red = planes[0]; green = planes[1]; blue = planes[2]
            // The paper becomes pure white, whatever its cast.
            red = whitened(red); green = whitened(green); blue = whitened(blue)
        }

        mutating func lit(cut: CGImage?, outline: CGImage?, solidGlass: Bool, brimming: Bool, holes: [(Float, Float)], fill: [Double]?, heap: CGImage?) -> CGImage? {
            let count = width * height
            let lum = vDSP.add(vDSP.add(vDSP.multiply(0.3, red), vDSP.multiply(0.59, green)), vDSP.multiply(0.11, blue))
            let low = vDSP.minimum(red, vDSP.minimum(green, blue))
            let chroma = vDSP.subtract(vDSP.maximum(red, vDSP.maximum(green, blue)), low)
            let ink = vDSP.add(1, vDSP.multiply(-1, low))
            let layers = cut.flatMap { Self.planes($0, width, height) }
            var open = box(ink, 3)
            if let layers {
                // Pale foam, ice and the flesh of an apple are paint, however near the paper comes to them.
                open = vDSP.add(open, step(box(layers[0], 11), 0.86, 0.99))
            } else {
                open = withoutShadow(open, chroma, paper(open))
            }
            let pierced = through(holes, box(ink, 3)), bare = vDSP.maximum(paper(open), pierced)
            var solid = outline.flatMap { Self.planes($0, width, height)?.first } ?? flipped(spread(bare, 3))

            // How much of the paint stays, and where glass is only its edges.
            var body = solid, glass = Plane(repeating: 0, count: count), wash: Float = 0.5
            if let layers {
                var object = layers[0]
                let liquid = drink(in: layers[1], to: fill)
                let garnish = vDSP.multiply(vDSP.multiply(layers[2], solid), vDSP.maximum(step(box(chroma, 5), 0.10, 0.22), vDSP.multiply(above(liquid), step(box(chroma, 41), 0.03, 0.08))))
                body = vDSP.maximum(liquid, garnish)
                wash = 0.75
                if area(liquid) < area(object) / 20 {
                    // Metal, wood and china hide what is in them. Only the hole of a handle is seen through.
                    let gap = handleGap(box(ink, 3), in: object)
                    body = vDSP.maximum(garnish, vDSP.multiply(vDSP.multiply(object, solid), flipped(spread(gap, 3))))
                    object = vDSP.multiply(object, flipped(gap))
                } else {
                    // The paper leaks in where the far rim is drawn too faintly to hold it off.
                    solid = vDSP.maximum(solid, vDSP.multiply(step(box(object, 5), 0.70, 0.95), flipped(pierced)))
                    // The drink lights the glass a little above and below itself, where there is ice or a breath of colour to light:
                    // empty glass is its edges and a few lights. Colour inside the glass is always kept.
                    let tinted = vDSP.add(0.07, vDSP.multiply(0.93, step(box(chroma, 5), 0.05, 0.16)))
                    let near = vDSP.maximum(glow(liquid, up: 26, down: 9), vDSP.multiply(tinted, glow(liquid, up: 70, down: 70)))
                    let glow = vDSP.maximum(near, vDSP.multiply(step(box(chroma, 3), 0.10, 0.28), columns(of: liquid)))
                    body = vDSP.maximum(body, vDSP.multiply(vDSP.multiply(object, solid), glow))
                    if brimming {
                        body = vDSP.maximum(body, vDSP.multiply(standing(on: liquid), vDSP.multiply(object, solid)))
                    }
                    if let heap = heap.flatMap({ Self.planes($0, width, height)?.first }) { body = vDSP.maximum(body, vDSP.multiply(heap, object)) }
                    if solidGlass { body = vDSP.maximum(body, vDSP.multiply(0.94, vDSP.multiply(object, solid))) }
                }
                let line = vDSP.multiply(vDSP.clip(vDSP.multiply(5, vDSP.subtract(box(lum, 13), lum)), to: 0...1), step(flipped(lum), 0.04, 0.13))
                glass = vDSP.multiply(0.8, vDSP.multiply(line, vDSP.multiply(object, flipped(body))))
            }
            let stain = vDSP.multiply(vDSP.multiply(wash, vDSP.clip(vDSP.add(-0.03, vDSP.multiply(1.5, chroma)), to: 0...1)), flipped(body))

            // Wash under glass under paint, premultiplied.
            let clear = flipped(glass), full = vDSP.clip(ink, to: 0.001...1)
            let alpha = vDSP.add(body, vDSP.multiply(flipped(body), vDSP.add(glass, vDSP.multiply(clear, stain))))
            func channel(_ paint: Plane, _ lamp: Float, _ edge: Float) -> Plane {
                let pigment = vDSP.clip(vDSP.divide(vDSP.subtract(paint, vDSP.subtract(Plane(repeating: 1, count: count), full)), full), to: 0...1)
                let under = vDSP.add(vDSP.multiply(edge, glass), vDSP.multiply(clear, vDSP.multiply(lamp, vDSP.multiply(pigment, stain))))
                return vDSP.add(vDSP.multiply(lamp, vDSP.multiply(paint, body)), vDSP.multiply(flipped(body), under))
            }
            return Self.image([channel(red, 0.96, 0.93), channel(green, 0.892, 0.88), channel(blue, 0.785, 0.78), alpha], width, height)
        }

        // MARK: Pixels

        private static func planes(_ image: CGImage, _ width: Int, _ height: Int) -> [Plane]? {
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let page = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                       space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
            page.setFillColor(.init(red: 1, green: 1, blue: 1, alpha: 1))
            page.fill(CGRect(x: 0, y: 0, width: width, height: height))
            page.interpolationQuality = .high
            page.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            guard let pixels = page.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            return (0..<3).map { channel in
                var plane = Plane(repeating: 0, count: width * height)
                vDSP_vfltu8(pixels + channel, 4, &plane, 1, vDSP_Length(plane.count))
                return vDSP.multiply(1 / 255, plane)
            }
        }

        private static func image(_ planes: [Plane], _ width: Int, _ height: Int) -> CGImage? {
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let page = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                       space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  let pixels = page.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            for (channel, plane) in planes.enumerated() {
                let bytes = vDSP.multiply(255, vDSP.clip(plane, to: 0...1))
                vDSP_vfixru8(bytes, 1, pixels + channel, 4, vDSP_Length(bytes.count))
            }
            return page.makeImage()
        }

        /// Divided by the median of the border, which is bare paper on every print.
        private func whitened(_ plane: Plane) -> Plane {
            var border: [Float] = []
            for y in stride(from: 0, to: height, by: 4) { border += [plane[y * width + 2], plane[y * width + width - 3]] }
            for x in stride(from: 0, to: width, by: 4) { border += [plane[2 * width + x], plane[(height - 3) * width + x]] }
            border.sort()
            return vDSP.clip(vDSP.multiply(1 / max(0.2, border[border.count / 2]), plane), to: 0...1)
        }

        // MARK: Planes

        private func flipped(_ plane: Plane) -> Plane { vDSP.add(1, vDSP.multiply(-1, plane)) }
        private func area(_ plane: Plane) -> Float { vDSP.sum(vDSP.threshold(plane, to: 0.5, with: .zeroFill)) }

        private func step(_ plane: Plane, _ from: Float, _ to: Float) -> Plane {
            let t = vDSP.clip(vDSP.multiply(1 / (to - from), vDSP.add(-from, plane)), to: 0...1)
            return vDSP.multiply(vDSP.multiply(t, t), vDSP.add(3, vDSP.multiply(-2, t)))
        }

        private func odd(_ size: Float) -> UInt32 { UInt32(size * unit / 2) * 2 + 1 }

        /// Two box blurs, close enough to a gaussian.
        private func box(_ plane: Plane, _ size: Float) -> Plane {
            var source = plane, spare = Plane(repeating: 0, count: plane.count)
            let side = odd(size)
            guard side > 1 else { return plane }
            source.withUnsafeMutableBytes { a in
                spare.withUnsafeMutableBytes { b in
                    var a = vImage_Buffer(data: a.baseAddress, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: width * 4)
                    var b = vImage_Buffer(data: b.baseAddress, height: a.height, width: a.width, rowBytes: a.rowBytes)
                    let kernel = [Float](repeating: 1 / Float(side), count: Int(side))
                    for _ in 0..<2 {
                        vImageSepConvolve_PlanarF(&a, &b, nil, 0, 0, kernel, side, kernel, side, 0, 0, vImage_Flags(kvImageEdgeExtend))
                        swap(&a.data, &b.data)
                    }
                }
            }
            return source
        }

        /// Widened by half of `size`, with a soft edge.
        private func spread(_ plane: Plane, _ size: Float) -> Plane {
            vDSP.clip(vDSP.multiply(1.6, box(plane, size + 1)), to: 0...1)
        }

        /// The room inside the wall, up to the far edge of the surface.
        private func drink(in wall: Plane, to surface: [Double]?) -> Plane {
            var liquid = step(wall, 0.49, 0.51)
            guard let surface, surface.count > 3 else { return liquid }
            let row = Float(surface[0]) / 100 * Float(height), half = Float(surface[1]) / 100 * Float(width), middle = Float(surface[2]) / 100 * Float(width)
            for x in 0..<width {
                let across = (Float(x) - middle) / max(half, 1), top = row - Float(surface[3]) * half * max(0, 1 - across * across).squareRoot()
                for y in 0..<max(0, min(height, Int(top.rounded()))) { liquid[y * width + x] = 0 }
            }
            return liquid
        }

        /// The liquid fades out above and below itself, over so much of a print 420 high.
        private func glow(_ liquid: Plane, up above: Float, down below: Float) -> Plane {
            var up = liquid, down = liquid
            up.withUnsafeMutableBufferPointer { up in
                down.withUnsafeMutableBufferPointer { down in
                    var rise = -1 / (above * unit), fall = -1 / (below * unit)
                    var row = Plane(repeating: 0, count: width)
                    for y in 1..<height {
                        let line = down.baseAddress! + y * width
                        vDSP_vsadd(line - width, 1, &fall, &row, 1, vDSP_Length(width))
                        vDSP_vmax(line, 1, row, 1, line, 1, vDSP_Length(width))
                        let back = up.baseAddress! + (height - 1 - y) * width
                        vDSP_vsadd(back + width, 1, &rise, &row, 1, vDSP_Length(width))
                        vDSP_vmax(back, 1, row, 1, back, 1, vDSP_Length(width))
                    }
                }
            }
            let both = vDSP.clip(vDSP.maximum(up, down), to: 0...1)
            return box(vDSP.multiply(both, both), 5)
        }

        /// The rows over the liquid's surface: cream and fruit stand there, a handle hangs lower.
        private func above(_ liquid: Plane) -> Plane {
            let surface = (0..<height).first { y in vDSP.maximum(liquid[(y * width)..<((y + 1) * width)]) > 0.5 } ?? 0
            return Plane(repeating: 1, count: surface * width) + Plane(repeating: 0, count: (height - surface) * width)
        }

        /// All that is over the liquid's surface, column by column, down to where the paint takes over.
        private func standing(on liquid: Plane) -> Plane {
            var over = Plane(repeating: 0, count: liquid.count)
            let first = (0..<height).first { y in vDSP.maximum(liquid[(y * width)..<((y + 1) * width)]) > 0.5 } ?? 0
            let lap = Int(8 * unit), side = first + lap
            for x in 0..<width {
                let top = (first..<height).first { liquid[$0 * width + x] > 0.5 } ?? side
                for y in 0..<min(height, top + lap) { over[y * width + x] = 1 }
            }
            return box(over, 5)
        }

        /// The columns the liquid stands in: a handle is beside them.
        private func columns(of liquid: Plane) -> Plane {
            var most = Plane(repeating: 0, count: width)
            liquid.withUnsafeBufferPointer { plane in
                for y in 0..<height { vDSP_vmax(most, 1, plane.baseAddress! + y * width, 1, &most, 1, vDSP_Length(width)) }
            }
            let inside = most.indices.filter { most[$0] > 0.5 }
            guard let first = inside.first, let last = inside.last else { return Plane(repeating: 0, count: liquid.count) }
            let margin = Int(6 * unit)
            let row = most.indices.map { $0 >= first - margin && $0 <= last + margin ? Float(1) : 0 }
            return Array(repeatElement(row, count: height).joined())
        }

        // MARK: Regions

        /// The bare paper that reaches the edge of the print. Found at half size, which is enough for a soft edge.
        private func paper(_ ink: Plane) -> Plane {
            regions(on: ink, below: 0.075) { $0.touchesEdge }
        }

        /// What stands on the paper casts a pale shadow on it, which goes with the paper.
        private func withoutShadow(_ ink: Plane, _ chroma: Plane, _ bare: Plane) -> Plane {
            func isEmpty(_ y: Int) -> Bool { stride(from: 0, to: width, by: 2).allSatisfy { bare[y * width + $0] > 0.5 } }
            guard let top = (0..<height).first(where: { !isEmpty($0) }), let foot = (0..<height).last(where: { !isEmpty($0) }) else { return ink }
            // Beside its foot, that is: under it the shadow is hidden, and clear glass is as pale as one.
            let floor = max(0, foot - (foot - top) / 8)
            let standing = (0..<width).filter { bare[floor * width + $0] < 0.5 }
            guard let left = standing.first, let right = standing.last else { return ink }
            var result = ink
            result.withUnsafeMutableBufferPointer { result in
                chroma.withUnsafeBufferPointer { chroma in
                    for y in floor..<height {
                        for x in 0..<width where x < left || x > right {
                            let at = y * width + x
                            if result[at] < 0.34, chroma[at] < 0.10 { result[at] = 0 }
                        }
                    }
                }
            }
            return result
        }

        private func through(_ holes: [(Float, Float)], _ ink: Plane) -> Plane {
            guard !holes.isEmpty else { return Plane(repeating: 0, count: ink.count) }
            return regions(on: ink, below: 0.24) { region in
                holes.contains { region.holds(Int($0.0 / 100 * Float(width)) / 2, Int($0.1 / 100 * Float(height)) / 2) }
            }
        }

        private func handleGap(_ ink: Plane, in object: Plane) -> Plane {
            var left = width, right = 0
            for y in stride(from: 0, to: height, by: 2) {
                for x in stride(from: 0, to: width, by: 2) where object[y * width + x] > 0.5 { left = min(left, x); right = max(right, x) }
            }
            let outside = vDSP.add(ink, vDSP.multiply(2, flipped(object)))
            let least = Float(width * height) * 0.0025, span = Float(max(1, right - left))
            return regions(on: outside, below: 0.17) {
                let at = ($0.middle - Float(left)) / span
                return $0.area > least && (at < 0.16 || at > 0.84)
            }
        }

        private struct Region {
            var area: Float, middle: Float, touchesEdge: Bool
            /// Whether a point, at half size, lies in it.
            var holds: (Int, Int) -> Bool
        }

        private func regions(on plane: Plane, below limit: Float, keep: (Region) -> Bool) -> Plane {
            let columns = width / 2, rows = height / 2
            var label = [UInt8](repeating: 0, count: columns * rows)   // 1 open, 2 visited, 3 kept
            var stack = [Int32](), result = Plane(repeating: 0, count: plane.count)
            plane.withUnsafeBufferPointer { plane in
                label.withUnsafeMutableBufferPointer { label in
                    for y in 0..<rows { for x in 0..<columns where plane[y * 2 * width + x * 2] < limit { label[y * columns + x] = 1 } }
                    for seed in 0..<(columns * rows) where label[seed] == 1 {
                        stack.removeAll(keepingCapacity: true)
                        stack.append(Int32(seed)); label[seed] = 2
                        var next = 0, sum = 0, edge = false
                        while next < stack.count {
                            let at = Int(stack[next]); next += 1
                            let x = at % columns, y = at / columns
                            sum += x
                            if x == 0 || y == 0 || x == columns - 1 || y == rows - 1 { edge = true }
                            if x > 0, label[at - 1] == 1 { label[at - 1] = 2; stack.append(Int32(at - 1)) }
                            if x < columns - 1, label[at + 1] == 1 { label[at + 1] = 2; stack.append(Int32(at + 1)) }
                            if y > 0, label[at - columns] == 1 { label[at - columns] = 2; stack.append(Int32(at - columns)) }
                            if y < rows - 1, label[at + columns] == 1 { label[at + columns] = 2; stack.append(Int32(at + columns)) }
                        }
                        let region = Region(area: Float(stack.count * 4), middle: Float(sum) / Float(stack.count) * 2, touchesEdge: edge,
                                            holds: { x, y in stack.contains(Int32(y * columns + x)) })
                        if keep(region) { for at in stack { label[Int(at)] = 3 } }
                    }
                    result.withUnsafeMutableBufferPointer { result in
                        for y in 0..<height {
                            let row = min(rows - 1, y / 2) * columns
                            for x in 0..<width where label[row + min(columns - 1, x / 2)] == 3 { result[y * width + x] = 1 }
                        }
                    }
                }
            }
            return result
        }
    }
}
