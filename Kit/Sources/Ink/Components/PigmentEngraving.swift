import CoreGraphics
import Foundation

/// A copper plate: laid paper, a border of fruit and herbs, and glasses drawn with nothing but lines that swell in the dark
/// and thin out in the light. Then thin watercolour, by hand and not quite inside the lines.
public struct PigmentEngraving {
    private typealias Tone = SIMD3<Float>
    private static let paper = Tone(0.937, 0.886, 0.769), burin = Tone(0.13, 0.08, 0.05), sepia = Tone(0.18, 0.125, 0.085)
    /// How the border lies on the page: its size, and where its top left corner would be. It runs under the frame at the top and sides.
    private static let size = 1.16, corner = CGPoint(x: -86, y: -60)

    private let width: Int, height: Int
    private let scale: Double, tall: Double
    private var page: [Tone]
    /// 1 where the border may show, 0 behind a glass or a name.
    private var open: [Float]

    /// `words` is where names will be printed, clear of leaves; `foot` is how much of the border the frame hides at the bottom, `pitch` the distance between two lines, both in units of the page.
    public static func plate(_ scene: CGImage?, _ cups: [PigmentEasel.Cup], words: [CGRect], foot: Double, pitch: Double, width: Int, tall: Double) -> PigmentPress.Sheet? {
        var plate = PigmentEngraving(width: width, tall: tall, cups, words)
        plate.layPaper()
        if let border = scene.flatMap({ Border($0, rows: Int(((plate.tall - corner.y + foot) / size).rounded())) }) { plate.print(border) }
        plate.frame()
        for cup in cups { plate.shade(cup) }
        for (i, cup) in cups.enumerated() { plate.engrave(cup, pitch: pitch, seed: Double(i) * 17) }
        return plate.sheet
    }

    private init(width: Int, tall: Double, _ cups: [PigmentEasel.Cup], _ words: [CGRect]) {
        (self.width, height, scale, self.tall) = (width, Int((Double(width) * tall).rounded()), Double(width) / PigmentEasel.across, tall * PigmentEasel.across)
        page = Array(repeating: Self.paper, count: width * height)
        open = Array(repeating: 1, count: width * height)
        guard let film = PigmentEasel.canvas(width, height, scale: scale) else { return }
        // A little wider than the glass, as an engraver stops his leaves short of it.
        for cup in cups {
            for turn in 0..<9 {
                let reach = turn == 0 ? 0 : 5.0, angle = Double(turn) * .pi / 4
                PigmentEasel.put(cup.image, in: cup.picture.offsetBy(dx: cos(angle) * reach, dy: sin(angle) * reach), on: film)
            }
        }
        film.setFillColor(gray: 0, alpha: 1)
        for box in words {
            let box = box.insetBy(dx: -11, dy: -2), bend = min(box.width, box.height) / 2
            film.addPath(CGPath(roundedRect: box, cornerWidth: bend, cornerHeight: bend, transform: nil))
            film.fillPath()
        }
        guard let bytes = film.data?.assumingMemoryBound(to: UInt8.self) else { return }
        for i in open.indices { open[i] = 1 - Self.smooth(0.1, 0.3, Float(bytes[i * 4 + 3]) / 255) }
    }

    private var sheet: PigmentPress.Sheet? {
        var bytes = [UInt8](repeating: 255, count: page.count * 4)
        for (i, tone) in page.enumerated() {
            let c = (tone.clamped(lowerBound: .zero, upperBound: .one) * 255).rounded(.toNearestOrEven)
            (bytes[i * 4], bytes[i * 4 + 1], bytes[i * 4 + 2]) = (UInt8(c.x), UInt8(c.y), UInt8(c.z))
        }
        return PigmentPress.Sheet(bytes, width: width, height: height)
    }

    /// Rows are painted side by side; none looks at another.
    private mutating func eachRow(_ rows: Range<Int>, _ work: (Int, UnsafeMutableBufferPointer<Tone>) -> Void) {
        let width = width
        page.withUnsafeMutableBufferPointer { page in
            DispatchQueue.concurrentPerform(iterations: rows.count) { work(rows.lowerBound + $0, .init(rebasing: page[(rows.lowerBound + $0) * width..<(rows.lowerBound + $0 + 1) * width])) }
        }
    }

    // MARK: Paper

    /// Lighter in the middle, with the wires of the mould just showing.
    private mutating func layPaper() {
        let wires = (0..<width).map { pow(0.5 + 0.5 * cos(Double($0) / scale / 118 * 2 * .pi), 40) * 0.01 }
        let (width, scale, tall) = (width, scale, tall)
        eachRow(0..<height) { y, row in
            let v = Double(y) / scale, laid = 0.006 * (1 + cos(v / 7.2 * 2 * .pi))
            for x in 0..<width {
                let u = Double(x) / scale, far = hypot((u - 540) / 780, (v - tall * 0.48) / 980)
                let fibre = (PigmentEasel.grain(u / 90, v / 90) - 0.5) * 0.02 + (PigmentEasel.grain(u / 7, v / 7) - 0.5) * 0.018 + (PigmentEasel.grain(u / 2.2 + 40, v / 2.2) - 0.5) * 0.012
                let glow = 0.03 * (1 - PigmentEasel.smooth(0, 0.8, far)) - 0.035 * PigmentEasel.smooth(0.55, 1.1, far), all = fibre - laid - wires[x]
                row[x] += Tone(Float(all + glow * 0.8), Float(all + glow), Float(all * 1.1 + glow * 1.5))
            }
        }
    }

    /// The margin of the plate, and the two rules around it.
    private mutating func frame() {
        let margin = 14 * scale
        for y in 0..<height {
            for x in 0..<width {
                let inside = Double(min(x, width - 1 - x, y, height - 1 - y)) - margin
                guard inside < 4 else { continue }
                let rule = max(min(1, max(0, 1.6 - abs(inside - 1))), min(1, max(0, 1 - abs(inside + 5))) * 0.8)
                let i = y * width + x
                page[i] = (inside < 0 ? Self.paper : page[i]) * (1 - Float(rule * 0.85) * (1 - Self.sepia))
            }
        }
    }

    // MARK: The border

    /// The border at its own size, made taller or shorter than it was drawn. Its head and foot stay whole: on either side the stems
    /// are cut where they look the same as they do further on, along whatever line shows least.
    private struct Border {
        static let across = 1080, down = 1440
        let rows: Int
        /// 255 is bare paper; how far a spot lies inside an outline; and what grows there.
        var light: [UInt8], inside: [UInt8], kind: [UInt8]

        init?(_ scene: CGImage, rows: Int) {
            let (w, h) = (Self.across, Self.down)
            guard let film = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                       bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
            film.draw(scene, in: CGRect(x: 0, y: 0, width: w, height: h))
            guard let data = film.data else { return nil }
            let drawn = Array(UnsafeRawBufferPointer(start: data, count: w * h)), within = Self.outlined(drawn), kinds = Self.kinds()
            self.rows = rows
            light = Array(repeating: 255, count: w * rows)
            (inside, kind) = (Array(repeating: 0, count: w * rows), Array(repeating: 0, count: w * rows))
            let extra = rows - h, jumps = extra == 0 ? 0 : max(1, Int((Double(abs(extra)) / 460).rounded(.up))), jump = jumps == 0 ? 0 : extra / jumps
            for right in [false, true] {
                let band = right ? 800..<1080 : 0..<280, seam = jumps == 0 ? [] : Self.seam(drawn, band, jump)
                for x in right ? w / 2..<w : 0..<w / 2 {
                    let cut = seam.isEmpty ? 0 : seam[min(band.count - 1, max(0, x - band.lowerBound))]
                    for y in 0..<rows {
                        var row = y
                        for _ in 0..<jumps where row >= cut { row -= jump }
                        let from = min(h - 1, max(0, row)) * w + x, to = y * w + x
                        (light[to], inside[to], kind[to]) = (drawn[from], within[from], kinds[from])
                    }
                }
                if !seam.isEmpty { sweep(band) }
            }
        }

        /// Clears away crumbs that a cut left lying on the bare paper.
        private mutating func sweep(_ band: Range<Int>) {
            let wide = Self.across
            var seen = [Bool](repeating: false, count: light.count)
            for y in 300..<max(300, rows - 300) {
                for x in max(8, band.lowerBound)..<min(wide - 8, band.upperBound) where light[y * wide + x] < 215 && !seen[y * wide + x] {
                    var island = [y * wide + x], next = 0
                    seen[island[0]] = true
                    while next < island.count {
                        let i = island[next]
                        next += 1
                        for j in [i - 1, i + 1, i - wide, i + wide, i - wide - 1, i - wide + 1, i + wide - 1, i + wide + 1] where light.indices.contains(j) && !seen[j] && light[j] < 215 {
                            seen[j] = true
                            island.append(j)
                        }
                    }
                    // What lies on a fruit has colour all round it and belongs there.
                    guard island.count < 160, [-14, 14, -14 * wide, 14 * wide].allSatisfy({ inside[y * wide + x + $0] < 20 }) else { continue }
                    for i in island { for j in [i, i - 1, i + 1, i - wide, i + wide] { (light[j], inside[j]) = (255, 0) } }
                }
            }
        }

        /// For each column of `band`, the row from which the drawing goes on `jump` rows higher up (lower down when negative).
        private static func seam(_ drawn: [UInt8], _ band: Range<Int>, _ jump: Int) -> [Int] {
            let reach = 70, quiet = 300..<1130
            func cut(_ middle: Int, _ step: Int) -> (cost: Float, rows: [Int]) {
                let columns = band.count / step, lines = 2 * reach / step + 1
                var cost = [Float](repeating: 0, count: lines), came = [Int8](repeating: 0, count: columns * lines)
                for c in 0..<columns {
                    var next = cost
                    for l in 0..<lines {
                        var apart = 0
                        for y in 0..<step {
                            let row = (middle - reach + l * step + y) * across + band.lowerBound + c * step
                            for x in row..<row + step {
                                let a = Int(drawn[x]), b = Int(drawn[x - jump * across])
                                apart += abs(a - b) * 16 + 510 - a - b
                            }
                        }
                        var least = Float.infinity
                        for turn in -1...1 where l + turn >= 0 && l + turn < lines && cost[l + turn] + Float(abs(turn)) * 2 < least {
                            least = cost[l + turn] + Float(abs(turn)) * 2
                            came[c * lines + l] = Int8(turn)
                        }
                        next[l] = least + Float(apart) / Float(16 * step * step)
                    }
                    cost = next
                }
                var line = cost.indices.min { cost[$0] < cost[$1] } ?? 0, rows = [Int](repeating: 0, count: columns)
                let total = cost[line] * Float(step)
                for c in (0..<columns).reversed() {
                    rows[c] = middle - reach + line * step
                    line += Int(came[c * lines + line])
                }
                return (total, rows)
            }
            let first = max(quiet.lowerBound, quiet.lowerBound + jump) + reach, last = min(quiet.upperBound, quiet.upperBound + jump) - reach
            let best = stride(from: first, through: max(first, last), by: 10).map { ($0, cut($0, 5).cost) }.min { $0.1 < $1.1 }
            return cut(best?.0 ?? first, 1).rows
        }

        /// Paint runs up to the outlines: whatever the bare paper cannot reach from the middle of the page is a leaf or a fruit.
        private static func outlined(_ drawn: [UInt8]) -> [UInt8] {
            var bare = [Float](repeating: 1, count: drawn.count), edge = [700 * across + 540]
            for x in 2..<across - 2 { edge += [2 * across + x, (down - 3) * across + x] }
            for y in 2..<down - 2 { edge += [y * across + 2, y * across + across - 3] }
            while let at = edge.popLast() {
                guard bare[at] == 1, drawn[at] > 150 else { continue }
                bare[at] = 0
                let x = at % across
                if x > 0 { edge.append(at - 1) }
                if x < across - 1 { edge.append(at + 1) }
                if at >= across { edge.append(at - across) }
                if at < drawn.count - across { edge.append(at + across) }
            }
            PigmentEngraving.blur(&bare, across, down, 2)
            return bare.map { UInt8($0 * 255) }
        }

        /// 0 and 1 are two greens. The rest lies where it was drawn: middle and half size of each fruit and flower.
        static let paints: [Tone] = [Tone(0.74, 0.83, 0.62), Tone(0.80, 0.84, 0.58), .one, Tone(1, 0.84, 0.42), Tone(1, 0.74, 0.40), Tone(0.86, 0.88, 0.55),
                                     Tone(0.66, 0.72, 0.86), Tone(0.88, 0.42, 0.38), Tone(0.88, 0.78, 0.88)]
        private static let grown: [(paint: UInt8, [(x: Int, y: Int, w: Int, h: Int)])] = [
            // Flowers and the ribbon keep the white of the paper.
            (2, [(168, 112, 70, 60), (914, 1236, 66, 62), (1004, 476, 56, 56), (945, 632, 60, 36), (535, 128, 212, 74), (346, 165, 30, 40), (722, 165, 30, 40)]),
            // Lemons, a blood orange, hops.
            (3, [(92, 190, 62, 68), (205, 212, 66, 66), (962, 1332, 68, 64), (998, 576, 60, 66)]), (4, [(832, 1326, 64, 64)]),
            (5, [(838, 108, 36, 44), (880, 125, 48, 62), (922, 222, 46, 58), (990, 222, 42, 56), (50, 1362, 46, 62),
                 (108, 1318, 38, 56), (168, 1318, 38, 56), (1040, 1340, 34, 70), (752, 1318, 32, 38)]),
            // Juniper, cherries, and the small spikes of flowers.
            (6, [(300, 100, 42, 32), (104, 386, 44, 30), (680, 1362, 42, 36), (1006, 740, 36, 32)]),
            (7, [(36, 896, 31, 29), (92, 868, 29, 29), (122, 838, 28, 27), (66, 852, 16, 16), (332, 1385, 29, 28), (384, 1385, 31, 28)]),
            (8, [(104, 520, 34, 46), (876, 284, 40, 46), (700, 48, 60, 40), (545, 40, 60, 36)])
        ]

        private static func kinds() -> [UInt8] {
            var kinds = [UInt8](repeating: 0, count: across * down)
            for y in 0..<down { for x in 0..<across where PigmentEasel.grain(Double(x) / 60, Double(y) / 60) < 0.5 { kinds[y * across + x] = 1 } }
            for (paint, spots) in grown {
                for spot in spots {
                    for y in max(0, spot.y - spot.h)..<min(down, spot.y + spot.h) {
                        let across = Double(spot.w) * (1 - pow(Double(y - spot.y) / Double(spot.h), 2)).squareRoot()
                        for x in max(0, spot.x - Int(across))..<min(Self.across, spot.x + Int(across) + 1) { kinds[y * Self.across + x] = paint }
                    }
                }
            }
            return kinds
        }
    }

    /// Paler than the glasses, in ink and in paint, so that it stays around them.
    private mutating func print(_ border: Border) {
        let wide = Border.across
        let (width, scale, open) = (width, scale, open)
        eachRow(0..<height) { y, row in
            let v = (Double(y) / scale - Self.corner.y) / Self.size, j = Int(v), down = Float(v - Double(j))
            guard j >= 0, j < border.rows - 2 else { return }
            for x in 0..<width {
                let u = (Double(x) / scale - Self.corner.x) / Self.size, i = Int(u), along = Float(u - Double(i)), at = j * wide + i
                guard i >= 0, i < wide - 3, open[y * width + x] > 0 else { continue }
                func light(_ at: Int) -> Float { Float(border.light[at]) }
                let above = light(at) * (1 - along) + light(at + 1) * along, below = light(at + wide) * (1 - along) + light(at + wide + 1) * along
                let clear = open[y * width + x], ink = min(1, max(0, 0.97 - (above * (1 - down) + below * down) / 255) * 1.02) * 0.9 * clear
                // The brush did not keep quite to the lines.
                let laid = at + wide + 2, thick = Float(border.inside[laid]) / 255 * clear * 0.55 * Float(0.8 + 0.4 * PigmentEasel.grain(u / 26 + 9, v / 26))
                row[x] *= (1 - ink * (1 - Self.sepia)) * (1 - thick * (1 - Border.paints[Int(border.kind[laid])]))
            }
        }
    }

    // MARK: The glasses

    /// A few level lines: the glass stands on something.
    private mutating func shade(_ cup: PigmentEasel.Cup) {
        for line in 0..<5 {
            let row = cup.body.maxY - 15 + Double(line) * 4.6, half = cup.body.width * (0.4 - 0.045 * Double(abs(line - 2))), middle = cup.body.midX + cup.body.width * 0.16 + Double(line) * 3
            for x in max(0, Int((middle - half) * scale))..<min(width, Int((middle + half) * scale)) {
                let away = (Double(x) / scale - middle) / half, thick = 2.5 * pow(max(0, 1 - away * away), 0.8)
                for y in max(0, Int((row - 4) * scale))..<min(height, Int((row + 4) * scale)) {
                    let ink = min(1, max(0, (thick / 2 - abs(Double(y) / scale - row)) * scale + 0.5)) * 0.75
                    page[y * width + x] *= 1 - Float(ink) * open[y * width + x] * (1 - Self.sepia)
                }
            }
        }
    }

    private mutating func engrave(_ cup: PigmentEasel.Cup, pitch: Double, seed: Double) {
        // The film starts on a whole pixel of the page.
        let left = Int((cup.body.minX - 18) * scale), top = Int((cup.body.minY - 18) * scale)
        let w = Int((cup.body.width + 36) * scale), h = Int((cup.body.height + 36) * scale), count = w * h
        guard w > 8, h > 8, let film = PigmentEasel.canvas(w, h, scale: scale) else { return }
        PigmentEasel.put(cup.image, in: cup.picture.offsetBy(dx: -Double(left) / scale, dy: -Double(top) / scale), on: film)
        guard let bytes = film.data?.assumingMemoryBound(to: UInt8.self) else { return }

        var solid = [Float](repeating: 0, count: count), light = solid, red = solid, green = solid, blue = solid
        for i in 0..<count {
            let clear = 1 - Float(bytes[i * 4 + 3]) / 255
            solid[i] = Self.smooth(0.06, 0.4, 1 - clear)
            (red[i], green[i], blue[i]) = (Float(bytes[i * 4]) / 255 + clear, Float(bytes[i * 4 + 1]) / 255 + clear, Float(bytes[i * 4 + 2]) / 255 + clear)
            light[i] = red[i] * 0.3 + green[i] * 0.59 + blue[i] * 0.11
        }
        let form = Self.form(solid, w, h, soft: Int(12 * scale))
        func soft(_ values: [Float], _ reach: Double) -> [Float] {
            var values = values
            Self.blur(&values, w, h, max(1, Int((reach * scale).rounded())))
            return values
        }
        let tones = soft(light, 1.6), swells = soft(light, 6), near = soft(solid, 2.2), fine = soft(light, 0.9), wide = soft(light, 3.2)
        red = soft(red, 2); green = soft(green, 2); blue = soft(blue, 2)
        // The outline, and the edges of ice, fruit and foam; no strokes too short to have been meant.
        var pen = (0..<count).map { Self.smooth(0.028, 0.075, wide[$0] - fine[$0]) * Self.smooth(0.1, 0.6, solid[$0]) * 0.95 }
        Self.sweep(&pen, w, h, under: Int(70 * scale * scale))

        let unit = Float(1 / scale), dense = Float(scale), gap = Float(pitch), slip = Int((1.2 * scale).rounded()) * w + Int((1.6 * scale).rounded())
        let width = width
        eachRow(max(0, top)..<min(height, h + top)) { row, page in
            let y = row - top
            for x in max(0, -left)..<min(w, width - left) {
                let i = y * w + x
                guard near[i] > 0.004 || solid[i] > 0.004 else { continue }
                let u = Float(x) * unit, v = Float(y) * unit

                // The drink's own colour, light enough for the lines to do the darkening.
                let from = max(0, i - slip), raw = Tone(red[from], green[from], blue[from]), high = raw.max(), low = raw.min()
                let grey = raw.x * 0.3 + raw.y * 0.59 + raw.z * 0.11, lift = min(pow(max(0.02, grey), -0.4), 1 / max(0.05, high))
                let pooled = 0.94 + 0.2 * (Float(PigmentEasel.grain(Double(u) / 11 + seed, Double(v) / 11)) - 0.5)
                let load = Self.smooth(0.04, 0.26, max(high > 0 ? (high - low) / high : 0, (1 - grey) * 0.7)) * pooled
                let bright = Tone(repeating: grey * lift) + (raw * lift - grey * lift) * 1.28
                var wash = (1 - (1 - bright) * load).clamped(lowerBound: .zero, upperBound: .one)
                // An old paintbox has no turquoise: its blues are duller and a little green.
                wash += (wash * Tone(0.9, 0.78, 0.88) + Tone(0.2, 0, 0) - wash) * Self.smooth(0.05, 0.5, (wash.y + wash.z) / 2 - wash.x)
                // Laid on in a few coats, each with the edge it dried with.
                let depth = 1 - (wash.x * 0.3 + wash.y * 0.59 + wash.z * 0.11), coats = depth / 0.13 + 0.3 + 0.6 * (Float(PigmentEasel.grain(Double(u) / 15 + seed * 3, Double(v) / 15)) - 0.5)
                let coat = max(0, coats.rounded(.down) + Self.smooth(0.36, 0.64, coats - coats.rounded(.down))) * 0.13
                wash = (1 - (1 - wash) * (0.4 + 0.6 * min(1.35, coat / max(0.02, depth)))).clamped(lowerBound: .zero, upperBound: .one)

                // Lines go round the glass as its rim does, and lean over whatever floats in it.
                let side = (Float(x) - form.middle[y]) / max(4, form.half[y]), round = max(0, 1 - side * side).squareRoot()
                let turn = (v - 0.24 * form.half[y] * unit * round - (1 - swells[i]) * 8) / gap, line = (turn + 0.5).rounded(.down)
                let dark = 0.965 - tones[i] - 0.35 * (max(red[i], green[i], blue[i]) - tones[i])
                var tone = pow(min(1, max(0, dark / 0.84)), 0.85)
                tone = min(1, tone + (0.3 * Self.smooth(0.4, 1, side) + 0.14 * Self.smooth(0.55, 1, -side)) * (1 - tone)) * solid[i]
                let hand = 1 + 0.25 * (Float(PigmentEasel.grain(Double(u) / 22 + Double(line) * 7.3 + seed, Double(line) * 3.1)) - 0.5)
                func cut(_ thick: Float, _ away: Float, _ least: Float) -> Float { min(1, max(0, (thick / 2 - away) * dense + 0.5)) * Self.smooth(0, least, thick) }
                var ink = cut(gap * (0.1 + 0.52 * tone) * hand * Self.smooth(0.05, 0.17, tone), abs(turn - line) * gap, 0.9)
                if tone > 0.5 {
                    let across = (u * 0.5 + v * 0.866 + (1 - swells[i]) * 6) / (gap * 1.05)
                    ink = max(ink, cut(gap * 0.62 * (tone - 0.5), abs(across - (across + 0.5).rounded(.down)) * gap * 1.05, 0.7))
                }
                let rim = Self.smooth(0.5, 0.8, near[i] * (1 - near[i]) * 4) * Self.smooth(0.35, 0.55, near[i]) * (side > 0.1 ? 1 : 0.8)
                page[x + left] *= wash * (1 - max(ink, pen[i], rim) * (1 - Self.burin))
            }
        }
    }

    /// The middle and half the width of a glass, row by row. The far side of the rim and the near side of the foot count as wide as
    /// the ring they belong to, or lines would close there like a target.
    private static func form(_ solid: [Float], _ w: Int, _ h: Int, soft: Int) -> (middle: [Float], half: [Float]) {
        var middle = [Float](repeating: Float(w) / 2, count: h), half = [Float](repeating: 0, count: h)
        for y in 0..<h {
            let row = solid[y * w..<(y + 1) * w]
            guard let first = row.firstIndex(where: { $0 > 0.7 }), let last = row.lastIndex(where: { $0 > 0.7 }) else { continue }
            (middle[y], half[y]) = (Float(first + last) / 2 - Float(y * w), Float(last - first) / 2 + 1)
        }
        guard let widest = half.max(), widest > 0, var rim = half.firstIndex(where: { $0 > widest * 0.55 }), var foot = half.lastIndex(where: { $0 > 0 }) else { return (middle, half) }
        while rim < h - 1, half[rim + 1] > half[rim] * 1.004 { rim += 1 }
        while foot > 1, half[foot - 1] > half[foot] * 1.004 { foot -= 1 }
        for y in 0..<h where y < rim || y > foot { (middle[y], half[y]) = y < rim ? (middle[rim], half[rim]) : (middle[foot], half[foot]) }
        blur(&middle, 1, h, soft)
        blur(&half, 1, h, max(1, soft * 3 / 4))
        return (middle, half)
    }

    // MARK: Small arithmetic

    @inline(__always) private static func smooth(_ a: Float, _ b: Float, _ v: Float) -> Float {
        let t = min(1, max(0, (v - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    /// Clears away marks of fewer than `least` pixels.
    private static func sweep(_ marks: inout [Float], _ w: Int, _ h: Int, under least: Int) {
        var seen = [Bool](repeating: false, count: marks.count), island: [Int] = []
        for start in marks.indices where marks[start] > 0.15 && !seen[start] {
            island.removeAll(keepingCapacity: true)
            island.append(start)
            seen[start] = true
            var next = 0
            while next < island.count {
                let i = island[next], x = i % w, y = i / w
                next += 1
                for v in max(0, y - 1)...min(h - 1, y + 1) {
                    for u in max(0, x - 1)...min(w - 1, x + 1) where !seen[v * w + u] && marks[v * w + u] > 0.15 {
                        seen[v * w + u] = true
                        island.append(v * w + u)
                    }
                }
            }
            if island.count < least { for i in island { marks[i] = 0 } }
        }
    }

    /// Twice over with a sliding window, so its reach costs nothing.
    private static func blur(_ values: inout [Float], _ w: Int, _ h: Int, _ reach: Int) {
        var other = values
        for _ in 0..<2 {
            for (count, along, lines, jump) in [(w, 1, h, w), (h, w, w, 1)] {
                values.withUnsafeBufferPointer { from in
                    other.withUnsafeMutableBufferPointer { to in
                        for line in 0..<lines {
                            let start = line * jump
                            var sum: Float = 0, n: Float = 0
                            for k in 0..<min(reach, count) { sum += from[start + k * along]; n += 1 }
                            for k in 0..<count {
                                if k + reach < count { sum += from[start + (k + reach) * along]; n += 1 }
                                if k > reach { sum -= from[start + (k - reach - 1) * along]; n -= 1 }
                                to[start + k * along] = sum / n
                            }
                        }
                    }
                }
                swap(&values, &other)
            }
        }
    }
}
