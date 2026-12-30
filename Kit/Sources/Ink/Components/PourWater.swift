import Foundation

/// The drink as it runs: a small grid of moving water and, twice as fine, the colour it carries. Colour is kept as what it
/// takes from white light (red, green, blue), so two paints that meet make the one they would make on paper; the fourth
/// number says whether that bit sinks or rises.
final class PourWater {
    let across, down, wide, tall: Int
    /// The grid's corner and the size of its cells, in sides of the print.
    let x0, y0, cell: Double
    /// Four numbers to each fine cell.
    private(set) var ink: UnsafeMutablePointer<Float>
    /// How fast the water runs, on the whole.
    private(set) var energy = 0.0
    private var u, v, u1, v1, press, div: UnsafeMutablePointer<Float>
    private var ink1: UnsafeMutablePointer<Float>
    private let solid: UnsafeMutablePointer<Bool>, room: UnsafeMutablePointer<Bool>
    /// The first and last fine cell inside the wall, row by row; an empty row has first > last.
    private let first, last: [Int]
    private static let fine = 2

    /// `cells` across; a test can do with a few.
    init(_ cut: PaintCut, cells: Int = 58) {
        let profile = cut.profile, end = profile[profile.count - 1], widest = (profile.map { $0[1] }.max() ?? 20) / 100, middle = cut.cx / 100
        let top = profile[0][0] / 100 - profile[0][3] * profile[0][1] / 100 - 0.03, low = end[0] / 100 + end[3] * end[1] / 100 + 0.012
        across = cells
        cell = 2 * (widest + 0.01) / Double(cells)
        down = max(8, Int(((low - top) / cell).rounded(.up)))
        x0 = middle - widest - 0.01
        y0 = top
        wide = across * Self.fine
        tall = down * Self.fine
        let n = across * down, m = wide * tall
        func plane(_ count: Int) -> UnsafeMutablePointer<Float> { let p = UnsafeMutablePointer<Float>.allocate(capacity: count); p.initialize(repeating: 0, count: count); return p }
        u = plane(n); v = plane(n); u1 = plane(n); v1 = plane(n); press = plane(n); div = plane(n)
        ink = plane(m * 4); ink1 = plane(m * 4)
        solid = .allocate(capacity: n)
        room = .allocate(capacity: m)
        func isInside(_ x: Double, _ y: Double) -> Bool {
            let floor = end[0] / 100
            if y > floor {
                let r = end[1] / 100, z = (y - floor) / max(1e-4, end[3] * r)
                return z < 1 && abs(x - end[2] / 100) < r * (1 - z * z).squareRoot()
            }
            return abs(x - cut.middle(at: y * 100) / 100) < cut.halfWidth(at: y * 100) / 100 + 0.002
        }
        for j in 0..<down { for i in 0..<across { solid[j * across + i] = !isInside(x0 + (Double(i) + 0.5) * cell, y0 + (Double(j) + 0.5) * cell) } }
        let small = cell / Double(Self.fine)
        var starts = [Int](repeating: 1, count: tall), ends = [Int](repeating: 0, count: tall)
        for j in 0..<tall {
            var a = -1, b = -2
            for i in 0..<wide {
                let within = isInside(x0 + (Double(i) + 0.5) * small, y0 + (Double(j) + 0.5) * small)
                room[j * wide + i] = within
                if within { if a < 0 { a = i }; b = i }
            }
            if a >= 0 { starts[j] = a; ends[j] = b }
        }
        first = starts
        last = ends
    }

    deinit {
        for plane in [u, v, u1, v1, press, div, ink, ink1] { plane.deallocate() }
        solid.deallocate()
        room.deallocate()
    }

    func clear() { fill([0, 0, 0]); energy = 0; for plane in [u, v] { plane.update(repeating: 0, count: across * down) } }

    func fill(_ colour: SIMD3<Double>) {
        for n in 0..<wide * tall { ink[n * 4] = Float(colour.x); ink[n * 4 + 1] = Float(colour.y); ink[n * 4 + 2] = Float(colour.z); ink[n * 4 + 3] = 0 }
    }

    /// As the finished picture has it, from the surface down.
    func fill(_ rows: [SIMD3<Double>], top: Double, floor: Double) {
        var mood = Mood()
        mood.top = top
        mood.floor = floor
        for j in 0..<tall {
            let c = Self.row(rows, y0 + (Double(j) + 0.5) * cell / Double(Self.fine), mood)
            for i in 0..<wide { for e in 0..<3 { ink[(j * wide + i) * 4 + e] = Float(c[e]) }; ink[(j * wide + i) * 4 + 3] = 0 }
        }
    }

    /// The way it runs at a point, and how it turns there.
    func flow(_ x: Double, _ y: Double) -> SIMD3<Double> {
        let i = min(across - 2, max(1, Int((x - x0) / cell))), j = min(down - 2, max(1, Int((y - y0) / cell))), n = j * across + i
        return SIMD3(Double(u[n]), Double(v[n]), Double(v[n + 1] - v[n - 1]))
    }

    /// Something moves the water: a stream, a finger, a lump of ice.
    func push(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double, _ r: Double, _ amount: Double) {
        let i0 = max(0, Int((x - r * 2 - x0) / cell)), i1 = min(across - 1, Int((x + r * 2 - x0) / cell))
        let j0 = max(0, Int((y - r * 2 - y0) / cell)), j1 = min(down - 1, Int((y + r * 2 - y0) / cell))
        guard i0 <= i1, j0 <= j1 else { return }
        for j in j0...j1 {
            for i in i0...i1 {
                let a = ((Double(i) + 0.5) * cell + x0 - x) / r, b = ((Double(j) + 0.5) * cell + y0 - y) / r, w = Float(exp(-a * a - b * b) * amount), n = j * across + i
                u[n] += (Float(dx) - u[n]) * w
                v[n] += (Float(dy) - v[n]) * w
            }
        }
    }

    /// Colour let into the water at a point.
    func stain(_ x: Double, _ y: Double, _ colour: SIMD3<Double>, weight: Double, _ r: Double, _ amount: Double) {
        let small = cell / Double(Self.fine), i0 = max(0, Int((x - r * 2.4 - x0) / small)), i1 = min(wide - 1, Int((x + r * 2.4 - x0) / small))
        let j0 = max(0, Int((y - r * 2.4 - y0) / small)), j1 = min(tall - 1, Int((y + r * 2.4 - y0) / small))
        guard i0 <= i1, j0 <= j1 else { return }
        let c = SIMD4<Float>(Float(colour.x), Float(colour.y), Float(colour.z), Float(weight))
        for j in j0...j1 {
            for i in i0...i1 {
                let p = ((Double(i) + 0.5) * small + x0 - x) / r, q = ((Double(j) + 0.5) * small + y0 - y) / r, w = Float(min(1, exp(-p * p - q * q) * amount)), n = (j * wide + i) * 4
                for e in 0..<4 { ink[n + e] += (c[e] - ink[n + e]) * w }
            }
        }
    }

    struct Mood {
        /// What the glass holds, evenly stirred, and how fast it gets there.
        var target = SIMD3<Double>(), settle = 0.3
        /// The finished picture's own colours from the top down, and how far the drink has come round to them.
        var rows: [SIMD3<Double>] = [], toward = 0.0
        /// A layer keeps to itself: what goes in is not evened out.
        var isLayered = false
        /// What floats lies above this row, in this colour, and leaves alone what is under it.
        var float: (row: Double, colour: SIMD3<Double>)?
        var damp = 0.55
        var top = 0.0, floor = 1.0
    }

    func step(_ dt: Double, level: Double, _ mood: Mood) {
        let t = Float(dt), nx = across, ny = down, top = min(ny - 2, max(1, Int(((level - y0) / cell).rounded(.down)))), k = Self.fine
        let u = u, v = v, press = press, div = div, solid = solid
        // The heavy goes down and the light comes up.
        for j in top..<ny - 1 {
            for i in 1..<nx - 1 {
                let n = j * nx + i
                if solid[n] { u[n] = 0; v[n] = 0 } else { v[n] += ink[((j * k) * wide + i * k) * 4 + 3] * t * 1.5 }
            }
        }
        // A grid this coarse would iron the small eddies flat.
        for j in 1..<ny - 1 { for i in 1..<nx - 1 { let n = j * nx + i; div[n] = (v[n + 1] - v[n - 1] - u[n + nx] + u[n - nx]) * 0.5 } }
        if max(2, top) < ny - 2 {
            for j in max(2, top)..<ny - 2 {
                for i in 2..<nx - 2 {
                    let n = j * nx + i
                    if solid[n] { continue }
                    let a = abs(div[n + 1]) - abs(div[n - 1]), b = abs(div[n + nx]) - abs(div[n - nx]), long = (a * a + b * b).squareRoot() + 1e-5
                    u[n] += b / long * div[n] * t * 9
                    v[n] -= a / long * div[n] * t * 9
                }
            }
        }
        // As much runs into every cell as out of it.
        for n in 0..<nx * ny { press[n] = 0; div[n] = 0 }
        for j in top..<ny - 1 { for i in 1..<nx - 1 { let n = j * nx + i; if !solid[n] { div[n] = (u[n + 1] - u[n - 1] + v[n + nx] - v[n - nx]) * 0.5 } } }
        for round in 0..<26 {
            for j in top..<ny - 1 {
                var i = 1 + ((j + round) & 1)
                while i < nx - 1 {
                    let n = j * nx + i
                    if !solid[n] {
                        let c = press[n], l = solid[n - 1] ? c : press[n - 1], r = solid[n + 1] ? c : press[n + 1]
                        let a = j - 1 < top ? c : press[n - nx], b = solid[n + nx] ? c : press[n + nx]
                        press[n] = c + ((l + r + a + b - div[n]) * 0.25 - c) * 1.6
                    }
                    i += 2
                }
            }
        }
        let damp = Float(exp(-dt * mood.damp))
        for j in top..<ny - 1 {
            for i in 1..<nx - 1 {
                let n = j * nx + i
                if solid[n] { u[n] = 0; v[n] = 0; continue }
                let c = press[n], l = solid[n - 1] ? c : press[n - 1], r = solid[n + 1] ? c : press[n + 1]
                let a = j - 1 < top ? c : press[n - nx], b = solid[n + nx] ? c : press[n + nx]
                u[n] = (u[n] - (r - l) * 0.5) * damp
                v[n] = (v[n] - (b - a) * 0.5) * damp
                if solid[n - 1] && u[n] < 0 || solid[n + 1] && u[n] > 0 { u[n] *= 0.4 }
                if j == top, v[n] < 0 { v[n] *= 0.1 }
                if solid[n + nx], v[n] > 0 { v[n] *= 0.1 }
            }
        }
        carry(t, top)
        dye(dt, level, mood)
    }

    @inline(__always) private func at(_ a: UnsafeMutablePointer<Float>, _ x: Float, _ y: Float) -> Float {
        let x = min(Float(across) - 1.001, max(0, x)), y = min(Float(down) - 1.001, max(0, y)), i = Int(x), j = Int(y), f = x - Float(i), g = y - Float(j), n = j * across + i
        return (a[n] * (1 - f) + a[n + 1] * f) * (1 - g) + (a[n + across] * (1 - f) + a[n + across + 1] * f) * g
    }

    private func carry(_ t: Float, _ top: Int) {
        let scale = t / Float(cell)
        var sum: Float = 0
        for j in 0..<down {
            for i in 0..<across {
                let n = j * across + i
                if j < top || solid[n] { u1[n] = 0; v1[n] = 0; continue }
                let x = Float(i) - u[n] * scale, y = max(Float(top), Float(j) - v[n] * scale)
                u1[n] = at(u, x, y)
                v1[n] = at(v, x, y)
                sum += u1[n] * u1[n] + v1[n] * v1[n]
            }
        }
        swap(&u, &u1)
        swap(&v, &v1)
        energy = Double((sum / Float(max(1, (down - top) * across))).squareRoot())
    }

    /// The colour goes where the water goes, and in time comes to rest.
    private func dye(_ dt: Double, _ level: Double, _ mood: Mood) {
        let k = Float(Self.fine), small = cell / Double(Self.fine), top = min(tall - 2, max(0, Int(((level - y0) / small).rounded(.down)))), scale = Float(dt / small)
        var sum = SIMD3<Float>(), count: Float = 0
        for j in top..<tall where first[j] <= last[j] {
            for i in first[j]...last[j] {
                let d = (j * wide + i) * 4, gx = (Float(i) + 0.5) / k - 0.5, gy = (Float(j) + 0.5) / k - 0.5
                let x = min(Float(wide) - 1.001, max(0, Float(i) - at(u, gx, gy) * scale)), y = min(Float(tall) - 1.001, max(Float(top), Float(j) - at(v, gx, gy) * scale))
                let a = Int(x), b = Int(y), f = x - Float(a), g = y - Float(b), n = b * wide + a
                var w0 = room[n] ? (1 - f) * (1 - g) : 0, w1 = room[n + 1] ? f * (1 - g) : 0, w2 = room[n + wide] ? (1 - f) * g : 0, w3 = room[n + wide + 1] ? f * g : 0
                let w = w0 + w1 + w2 + w3
                if w < 1e-4 { for e in 0..<4 { ink1[d + e] = ink[d + e] } } else {
                    w0 /= w; w1 /= w; w2 /= w; w3 /= w
                    let p = ink + n * 4, q = ink + (n + wide) * 4
                    for e in 0..<4 { ink1[d + e] = p[e] * w0 + p[4 + e] * w1 + q[e] * w2 + q[4 + e] * w3 }
                }
                sum += SIMD3(ink1[d], ink1[d + 1], ink1[d + 2])
                count += 1
            }
        }
        let settle = Float(1 - exp(-dt * mood.settle)), even = mood.isLayered ? 0 : Float((1 - exp(-dt * 2.2)) * (1 - mood.toward)), lose = Float(exp(-dt * 0.9))
        let aim = SIMD3<Float>(mood.target), less = count > 0 ? (aim - sum / count) * even : SIMD3()
        let quick = Float(1 - exp(-dt * 5))
        for j in top..<tall where first[j] <= last[j] {
            var want = aim, settle = settle
            let y = y0 + (Double(j) + 0.5) * small
            if let float = mood.float {
                let over = Float(min(1, max(0, (float.row + 0.012 - y) / 0.024)))
                want = SIMD3<Float>(float.colour)
                settle = quick * over + settle * Float(mood.toward) * (1 - over)
            }
            if mood.toward > 0, mood.rows.count > 1 {
                want += (SIMD3<Float>(Self.row(mood.rows, y, mood)) - want) * (mood.float != nil && y > mood.float!.row + 0.012 ? 1 : Float(mood.toward))
            }
            for i in first[j]...last[j] {
                let d = (j * wide + i) * 4
                for e in 0..<3 { let c = ink1[d + e]; ink1[d + e] = max(0, c + less[e] + (want[e] - c) * settle) }
                ink1[d + 3] *= lose
            }
            // A little past the wall, so that no white shows along it.
            for i in 0..<first[j] { for e in 0..<4 { ink1[(j * wide + i) * 4 + e] = ink1[(j * wide + first[j]) * 4 + e] } }
            for i in last[j] + 1..<wide { for e in 0..<4 { ink1[(j * wide + i) * 4 + e] = ink1[(j * wide + last[j]) * 4 + e] } }
        }
        // And past the surface and the floor.
        let from = min(tall - 1, top + 1)
        for j in 0..<from { (ink1 + j * wide * 4).update(from: ink1 + from * wide * 4, count: wide * 4) }
        if let low = (from..<tall).last(where: { first[$0] <= last[$0] }), low + 1 < tall { for j in low + 1..<tall { (ink1 + j * wide * 4).update(from: ink1 + low * wide * 4, count: wide * 4) } }
        swap(&ink, &ink1)
    }

    /// What the picture shows at a height, from the surface down.
    static func row(_ rows: [SIMD3<Double>], _ y: Double, _ mood: Mood) -> SIMD3<Double> {
        let at = min(1, max(0, (y - mood.top) / max(1e-4, mood.floor - mood.top))) * Double(rows.count - 1), i = min(rows.count - 2, Int(at))
        return rows[i] + (rows[i + 1] - rows[i]) * (at - Double(i))
    }

    /// The colour as the shader reads it: three numbers to a cell, 8192 to a whole.
    func pack() -> Data {
        let n = wide * tall
        var data = Data(count: n * 6)
        data.withUnsafeMutableBytes { bytes in
            let out = bytes.bindMemory(to: UInt16.self)
            for i in 0..<n { for e in 0..<3 { out[i * 3 + e] = UInt16(min(65_535, max(0, ink[i * 4 + e] * 8_192))) } }
        }
        return data
    }
}
