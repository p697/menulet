import Catalog
import Foundation
import simd

/// Shared contact tracks, not one movie per recipe. The drop trajectory and
/// the buoyancy curve share their first settled pose. Every seek, including an
/// edit to an existing pour, costs two interpolated samples per active ice cube.
struct AtelierIce: Decodable, Sendable {
    private struct Track: Decodable, Sendable {
        let count: Int
        let poses: Data
    }

    private let falling: Int
    private let filling: Int
    private let tracks: [String: Track]

    static func load() -> Self? {
        guard let url = Bundle.main.url(forResource: "AtelierIce", withExtension: "plist"),
            let bytes = try? Data(contentsOf: url, options: .mappedIfSafe),
            bytes.count <= 1_048_576,
            let book = try? PropertyListDecoder().decode(Self.self, from: bytes),
            (1...240).contains(book.falling), (1...240).contains(book.filling),
            book.tracks.values.allSatisfy({ track in
                (1...AtelierUniforms.maxCubes).contains(track.count)
                    && track.poses.count == (book.falling + book.filling + 1) * track.count * 16
            })
        else { return nil }
        return book
    }

    static func occupied(_ frame: AtelierUniforms, filled: Float, entry: Float) -> Float {
        // A live cup reports ml / available capacity. A recipe film already
        // supplies its illustrated fill line, so it needs no displacement here.
        // Blend a level x with 1 - (1-x)^3: each mix has positive slope,
        // starts at the dry floor and ends at the exact same full line.
        var adjusted = frame.illustratedLevel ?? filled
        if frame.interactive && frame.illustratedLevel == nil {
            let x = frame.vessel == .wine ? filled / 0.92 : frame.volume
            let packing: Float
            if frame.ice.isSinglePiece {
                packing = 0.48
            } else {
                // Tall glasses hold a deeper pack. The gaps between solid
                // cubes carry more free liquid than a bed of small chips.
                let tall = frame.vessel == .highball || frame.vessel == .collins
                packing = (tall ? 0.84 : 0.52) + (frame.ice == .crushed ? 0.08 : 0)
            }
            adjusted += filled * packing * (1 - x) * (2 - x) * entry.ease(0.14, 0.91)
        }
        return min(0.946, max(0, adjusted))
    }

    func place(_ frame: AtelierUniforms, into data: inout [Float]) {
        let key: String
        let filled: Float
        let kind = frame.ice.isSinglePiece ? "bigCube" : frame.ice == .crushed ? "crushed" : "cubes"
        switch frame.vessel {
        case .rocks:
            key = "rocks-" + kind
            filled = frame.volume * frame.fill
        case .highball:
            key = "highball-" + kind
            filled = frame.volume * frame.fill
        case .collins:
            key = "collins-" + kind
            filled = frame.volume * frame.fill
        case .wine:
            key = "wine-" + kind
            filled = pow(frame.volume, 0.78) * (frame.interactive ? 0.92 : 0.786)
        case .mixingGlass:
            key = "mixingGlass-cubes"
            filled = frame.volume * 0.71 + 0.117 * frame.volume.ease(0, 0.125)
        default: return
        }
        guard let track = tracks[key] else { return }
        let rig = frame.vessel.rig
        let entry = frame.cue == .ice ? frame.progress : 1
        let occupied = Self.occupied(frame, filled: filled, entry: entry)
        // The workbench already interpolates the changing capacity.
        let displacement: Float = frame.interactive ? 0 : frame.pigment == .mint ? 0.538 : 0.29
        // As each cube goes under the water line it displaces its own volume.
        let fraction = occupied * (1 - displacement * (1 - entry.ease(0.09, 0.86)))
        data[47] = rig.bottom + (rig.rim - rig.bottom) * fraction
        let final = Float(falling) + Float(filling) * occupied
        let drop = Float(falling) * min(1, frame.ice.isSinglePiece ? entry * 1.86 : entry)
        let spinning = frame.cue == .stir
        let strength =
            !spinning
            ? 0
            : frame.handStir >= 0
                ? frame.handStir.ease(0.81, 1)
                : frame.progress.ease(0.18, 0.30) * (1 - frame.progress.ease(0.70, 0.82))
        // Solve contacts in the moving fluid frame. A whole turn returns to
        // the same pack; withdrawing a hand-guided spoon eases to rest.
        let angle = spinning ? frame.spoonAngle - 0.624 : 0
        let rotation = spinning ? angle - atan2(sin(angle), cos(angle)) * (1 - strength) : 0
        // Rotate the entire contact solution around the glass axis. A
        // different recipe gets a different angle without breaking contacts.
        let offset: Float = frame.pigment == .mixture ? frame.variation * 2 * .pi : 0
        let yaw = simd_quatf(angle: offset - rotation, axis: SIMD3(0, 1, 0))
        let stride = track.count
        let supported = Garnish.mint.atelierBit | Garnish.orangeTwist.atelierBit | Garnish.limeWedge.atelierBit
        let anchored = frame.interactive || (frame.ice.isSinglePiece && frame.decoration & Garnish.cherry.atelierBit != 0)
        let needsSurface = anchored && frame.decoration & supported != 0
        var cherry = anchored ? Cherry(frame, level: data[47]) : nil
        var top = data[47]
        track.poses.withUnsafeBytes { bytes in
            for i in 0..<stride {
                let resting = Pose(frame: final, cube: i, stride: stride, bytes: bytes)
                var pose = resting
                if drop < Float(falling) {
                    let incoming = Pose(frame: drop, cube: i, stride: stride, bytes: bytes)
                    if incoming.scale <= 0 { break }
                    let approach = (resting.center.y + 0.40 - incoming.center.y).ease(0, 0.51)
                    let merge = max(approach * occupied * 0.72, entry.ease(0.74, 0.999))
                    pose = Pose(merging: incoming, into: resting, fraction: merge)
                }
                let base = AtelierUniforms.firstCube + i * AtelierUniforms.cubeStride
                var center = yaw.act(pose.center)
                if strength > 0 {
                    center.y += strength * 0.018 * sin(Float(i) * 2.2 + angle)
                }
                let orientation = yaw * pose.quaternion
                if needsSurface {
                    // Vertical extent of the rotated cube. Rotation about y
                    // does not affect this, even while the glass is stirred.
                    let up = simd_abs(pose.quaternion.inverse.act(SIMD3<Float>(0, 1, 0)))
                    let extent = frame.ice == .sphere ? 1 : up.x + up.y + up.z
                    top = max(top, center.y + extent * pose.scale)
                }
                // Extend arrivals beyond the frame only above the rim.
                if frame.cue == .ice {
                    center.y += 1.36 * max(0, center.y - rig.rim - 0.434)
                }
                cherry?.support(center: center, scale: pose.scale, orientation: orientation, sphere: frame.ice == .sphere)
                let q = orientation.vector
                data[base] = center.x
                data[base + 1] = center.y
                data[base + 2] = center.z
                data[base + 3] = pose.scale
                data[base + 4] = q.x
                data[base + 5] = q.y
                data[base + 6] = q.z
                data[base + 7] = q.w
            }
        }
        if needsSurface {
            data[321] = data[47] + (min(top, rig.rim) - data[47]) * entry.ease(0.65, 1)
        }
        if let cherry {
            let point = cherry.seat(arrival: entry)
            data[356] = point.x
            data[357] = point.y
            data[358] = point.z
        }
    }

    /// Position the cherry in the gap against the wall if one exists.
    /// Test the existing, rotated ice poses once per frame (at most 32)
    /// rather than tracing them again in every fragment of glass.
    private struct Cherry {
        let seat: SIMD3<Float>
        let rim: Float
        var supportY: Float

        init?(_ frame: AtelierUniforms, level: Float) {
            let bit = Garnish.cherry.atelierBit
            guard frame.decoration & bit != 0 else { return nil }
            let sign: Float = frame.placement.right & bit == 0 ? -1 : 1
            let rear = frame.placement.rear & bit != 0
            let rig = frame.vessel.rig
            rim = rig.rim
            let y = max(rig.bottom + 0.184, level + 0.076)
            var wall = rig.outer - 0.027
            if frame.vessel == .wine {
                let bevel = (y - 2.464) / 1.174
                wall = min(0.788, (rig.outer - 0.021) * sqrt(max(0, 1 - bevel * bevel)))
            }
            let radius = max(0, wall - 0.186)
            let angle: Float = rear ? 2.802 : 0.746
            seat = SIMD3(sign * radius * sin(angle), y, radius * cos(angle))
            supportY = y
        }

        mutating func support(center: SIMD3<Float>, scale: Float, orientation: simd_quatf, sphere: Bool) {
            guard scale > 0, center.y <= rim + 0.05,
                  center.y + 1.733 * scale + 0.166 > supportY else { return }
            let delta = SIMD3<Float>(seat.x - center.x, 0, seat.z - center.z)
            if sphere {
                let squared = (scale + 0.163) * (scale + 0.163) - simd_length_squared(delta)
                if squared > 0 { supportY = max(supportY, center.y + sqrt(squared)) }
                return
            }
            let local = orientation.inverse
            let distance = simd_length(simd_max(simd_abs(local.act(delta)) - scale, .zero))
            guard distance < 0.174 else { return }
            let up = simd_abs(local.act(SIMD3<Float>(0, 1, 0)))
            let top = center.y + scale * (up.x + up.y + up.z)
            let clearance = sqrt(max(0, 0.163 * 0.163 - distance * distance))
            let contact = 1 - distance.ease(0.146, 0.174)
            supportY = max(supportY, seat.y + contact * (top + clearance - seat.y))
        }

        func seat(arrival: Float) -> SIMD3<Float> {
            var point = seat
            point.y += (min(rim + 0.105, supportY) - seat.y) * arrival.ease(0.65, 1)
            return point
        }
    }

    private struct Pose {
        var center: SIMD3<Float>
        var scale: Float
        var quaternion: simd_quatf

        init(frame: Float, cube: Int, stride: Int, bytes: UnsafeRawBufferPointer) {
            let index = Int(frame)
            let offset = 16 * (index * stride + cube)
            let next = min(offset + stride * 16, bytes.count - 16)
            let t = frame - Float(index)
            func read(_ p: Int) -> SIMD4<Float> {
                let raw = bytes.loadUnaligned(fromByteOffset: p, as: SIMD4<Int16>.self)
                return SIMD4<Float>(raw) * (1 / 4096)
            }
            let start = read(offset)
            let payload = start + (read(next) - start) * t
            center = SIMD3(payload.x, payload.y, payload.z)
            scale = start.w
            guard scale > 0 else {
                quaternion = simd_quatf(real: 1, imag: .zero)
                return
            }
            let a = read(offset + 8)
            let b = read(next + 8)
            let sign: Float = simd_dot(a, b) < 0 ? -1 : 1
            quaternion = simd_quatf(vector: simd_normalize(a + (sign * b - a) * t))
        }

        init(merging a: Pose, into b: Pose, fraction: Float) {
            center = a.center + (b.center - a.center) * fraction
            scale = a.scale
            quaternion = simd_slerp(a.quaternion, b.quaternion, fraction)
        }
    }
}
