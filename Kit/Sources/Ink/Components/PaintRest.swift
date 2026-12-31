import Catalog
import Foundation
import simd

/// What `scripts/animation/pour-rest/place.py` read off a print, in sides of it: where everything lies once the drink is made.
struct PaintRest: Decodable, Sendable {
    /// The mouth of the glass: middle x, middle y, half width, half height.
    let rim: [Double]
    /// Sixteen colours of the liquid alone, from its surface to the bottom, and the colour of the surface.
    let rows, lid: String
    /// One line per cube: x, y, half its edge, and how it is turned (w, x, y, z). A ball has no turn.
    let lumps: [[Double]]
    /// What is laid on last: left, top, right, bottom.
    let fruit: [[Double]]
    let isOpaque: Bool
    /// Salt or sugar round the rim, which was there before the drink.
    let hasCrust: Bool

    /// Two small glasses side by side, each with a drink of its own: the middle of either, half the width of one, and how round it is.
    let apart: [Double]?

    private enum CodingKeys: String, CodingKey { case rim, rows, lid, lumps = "ice", fruit, opaque, crust, apart }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        rim = try box.decode([Double].self, forKey: .rim)
        rows = try box.decode(String.self, forKey: .rows)
        lid = try box.decode(String.self, forKey: .lid)
        lumps = try box.decodeIfPresent([[Double]].self, forKey: .lumps) ?? []
        fruit = try box.decodeIfPresent([[Double]].self, forKey: .fruit) ?? []
        isOpaque = try box.decodeIfPresent(Int.self, forKey: .opaque) == 1
        hasCrust = try box.decodeIfPresent(Int.self, forKey: .crust) == 1
        apart = try box.decodeIfPresent([Double].self, forKey: .apart)
    }

    /// A glass nobody has measured.
    init(_ cut: PaintCut) {
        let top = cut.profile.first ?? [20, 20, 50, 0.2]
        rim = [top[2] / 100, cut.top / 100 + 0.03, top[1] / 100, top[1] * top[3] / 100]
        rows = String(repeating: "E2C79A", count: 16)
        lid = "E2C79A"
        lumps = []
        fruit = []
        isOpaque = false
        hasCrust = false
        apart = nil
    }

    static let all: [String: PaintRest] = {
        guard let url = Bundle.drinkArt.url(forResource: "rest", withExtension: "json", subdirectory: "Coast"), let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: PaintRest].self, from: data)) ?? [:]
    }()

    var colours: [RGB] {
        let digits = Array(rows)
        return stride(from: 0, to: digits.count - 5, by: 6).map { RGB(hex: String(digits[$0..<$0 + 6])) }
    }
    var surface: RGB { RGB(hex: lid) }
    /// How far from above the glass is seen: 0 is from the side.
    var tilt: Double { min(0.30, max(0.06, rim[3] / max(rim[2], 0.01))) }

    /// The height of the surface as the glass fills. One that hides its drink is as good as full of ice to begin with: the
    /// surface comes into its mouth with the first drops and rises there.
    func levels(_ cut: PaintCut) -> [Double] {
        let levels = cut.levels()
        guard isOpaque else { return levels }
        let low = rim[1] + rim[3] * 1.7, high = min(levels.last ?? low, rim[1] + rim[3] * 0.45), last = Double(levels.count - 1)
        return levels.indices.map { low + (high - low) * Double($0) / last }
    }
    /// The lowest a lump sinks: past the edge of a mouth it would be out of sight.
    func floor(_ cut: PaintCut) -> Double {
        let end = cut.profile[cut.profile.count - 1]
        return isOpaque ? rim[1] + rim[3] * 2.6 : end[0] / 100 + end[3] * end[1] / 100 * 0.25
    }

    /// The lumps of this drink, each at its place in the finished picture.
    func ice(_ kind: Ice, cut: PaintCut, levels: [Double]) -> [PourIce] {
        let top = levels.last ?? 0.3, floor = levels.first ?? 0.8
        var ice: [PourIce] = []
        func add(_ x: Double, _ y: Double, _ half: Double, _ turn: simd_quatd, round: Double = 0.24, rough: Double = 0) {
            ice.append(PourIce(half: half, round: half * round, rough: rough, home: SIMD3(x, y, 0), turn: turn.normalized, index: ice.count))
        }
        var seed: UInt64 = 5
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 40) / Double(1 << 24)
        }
        func any() -> simd_quatd { simd_quatd(ix: random() - 0.5, iy: random() - 0.5, iz: random() - 0.5, r: random() - 0.45) }
        let wide = cut.halfWidth(at: (top + (floor - top) * 0.3) * 100) / 100
        switch kind {
        case .cubes, .bigCube, .sphere:
            for lump in lumps {
                if lump.count >= 7 { add(lump[0], lump[1], lump[2], simd_quatd(ix: lump[4], iy: lump[5], iz: lump[6], r: lump[3])) }
                else { add(lump[0], lump[1], lump[2], simd_quatd(ix: 0, iy: 0, iz: 0, r: 1), round: 1) }
            }
            guard ice.isEmpty else { break }
            // Metal and china do not show how it lies.
            for k in 0..<3 { add(cut.cx / 100 + (Double(k) - 1) * wide * 0.5, top + wide * 0.10 * Double(k % 2), wide * 0.30, any()) }
        case .crushed where isOpaque:
            // Heaped in the mouth, highest in the middle.
            let half = min(0.042, rim[2] * 0.17)
            for k in 0..<16 {
                let ring = k < 9 ? 1.0 : k < 15 ? 0.55 : 0, angle = Double(k) * 2.4
                add(rim[0] + cos(angle) * rim[2] * 0.72 * ring, rim[1] + rim[3] * (0.75 + 0.5 * sin(angle)) * ring - half * (1 - ring) * 1.6, half * (0.86 + 0.28 * random()), any(), round: 0.42, rough: 1)
            }
        case .crushed:
            // It fills the glass from the bottom to the top.
            let deep = floor - top, half = min(0.058, max(0.018, (2 * wide * deep * 0.80 / (16 * 4)).squareRoot()))
            var y = top - half * 0.15, line = 0
            while ice.count < 16, y < floor - half {
                let room = max(half, cut.halfWidth(at: y * 100) / 100 - half * 1.15), count = max(1, Int(2 * room / (half * 2.15)) + 1), shift = line % 2 == 0 ? 0 : 0.5
                for k in 0..<count where ice.count < 16 {
                    let x = count == 1 ? 0 : -1 + 2 * (Double(k) + shift) / (Double(count) - 0.5)
                    add(cut.middle(at: y * 100) / 100 + max(-1, min(1, x)) * room, y + (random() - 0.5) * half * 0.5, half * (0.86 + 0.28 * random()), any(), round: 0.42, rough: 1)
                }
                y += half * 1.75
                line += 1
            }
        default: break
        }
        PourIce.arrange(&ice, tilt: tilt) { cut.halfWidth(at: $0 * 100) / 100 }
        return ice
    }
}

extension PourFlow {
    static func of(_ item: RecipeItem, kind: IngredientKind?) -> PourFlow {
        switch item.amount.unit {
        case .dash, .drop, .pinch, .leaf, .sprig, .piece, .slice, .wedge, .cube: return .dash
        default: break
        }
        switch kind {
        case .liqueur: return .liqueur
        case .juice, .tea, .dairy, .fruit, .pantry, .herb: return .juice
        case .syrup: return .syrup
        case .soda: return .soda
        case .bitters: return .dash
        default: return .spirit
        }
    }
}
