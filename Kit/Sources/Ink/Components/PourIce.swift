import Foundation
import simd

/// One lump of ice: a rounded cube that tumbles, slides, leans on its neighbours and floats. Lengths are in sides of the
/// print, down is positive, and z comes toward the reader.
struct PourIce {
    /// Half its edge, and how round the edge is.
    let half, round: Double
    /// 0 is a clean cube, 1 a crushed lump.
    let rough: Double
    let seed: Double
    /// Where it lies in the finished picture.
    var home: SIMD3<Double>
    let homeTurn: simd_quatd
    var at: SIMD3<Double>
    var speed = SIMD3<Double>()
    var turn: simd_quatd
    var spin = SIMD3<Double>()
    var isIn = false
    /// How much of it is there. Only a glass that may not move lets its ice fade in.
    var shown = 1.0
    /// How much of it is under the surface.
    var sunk = 0.0
    /// The hardest knock it took in this step, and when it was last heard.
    var bump = 0.0, heard = -1.0
    private(set) var from = SIMD3<Double>(), fromTurn = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1), landing = 0.0, pace = 0.0, before = 0.0

    /// How wide it stands in the stream.
    var reach: Double { half * 1.12 }

    init(half: Double, round: Double, rough: Double, home: SIMD3<Double>, turn: simd_quatd, index: Int) {
        self.half = half
        self.round = round
        self.rough = rough
        self.home = home
        homeTurn = turn
        at = home
        self.turn = turn
        seed = 1.7 + Double(index) * 2.31
    }

    /// How far it is from its place in the picture, turning counted a little.
    var astray: Double { abs(at.x - home.x) + abs(at.y - home.y) + simd_length(spin) * 0.02 }

    /// What the ice stands in for this moment.
    struct Room {
        let middle: (Double) -> Double, halfWidth: (Double) -> Double
        let rim, floor, level: Double
        var isWet = false, isDone = false
        /// 0–1: how strongly each lump is drawn to its place in the picture, and how far it may pass through the others for it.
        var home = 0.0, give = 0.0
        /// Dies down when nobody has touched the glass for a while.
        var calm = 0.0
        /// The way the drink runs at a point, and how it turns there.
        let flow: (Double, Double) -> SIMD3<Double>
    }

    // MARK: Moving

    private static let corners: [SIMD3<Double>] = [-1, 1].flatMap { a in [-1, 1].flatMap { b in [-1, 1].map { SIMD3(a, b, $0) } } }
    private static let points: [SIMD3<Double>] = corners + [-1.0, 1].flatMap { a in [-1.0, 1].flatMap { b in [SIMD3(a, b, 0), SIMD3(a, 0, b), SIMD3(0, a, b)] } }
    /// A cube turned by a quarter is the same cube: it goes home by the shortest of these.
    private static let twins: [simd_quatd] = {
        let quarters = [simd_quatd(angle: .pi / 2, axis: [1, 0, 0]), simd_quatd(angle: .pi / 2, axis: [0, 1, 0])]
        var all = [simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)], next = 0
        while next < all.count, all.count < 24 {
            for quarter in quarters {
                let turned = all[next] * quarter
                if !all.contains(where: { abs(simd_dot($0, turned)) > 0.99 }) { all.append(turned) }
            }
            next += 1
        }
        return all
    }()

    private static func turned(_ q: simd_quatd, _ by: SIMD3<Double>) -> simd_quatd { (simd_quatd(real: 1, imag: by / 2) * q).normalized }
    private static func spinning(_ from: simd_quatd, _ to: simd_quatd) -> SIMD3<Double> {
        let way = to * from.conjugate
        return way.imag * (way.real < 0 ? -2 : 2)
    }

    /// Lumps drawn over one another in the picture stand one behind the other in the glass.
    static func arrange(_ ice: inout [PourIce], tilt: Double, room: (Double) -> Double) {
        for i in ice.indices { ice[i].home.z = ice.count > 1 ? (i % 2 == 0 ? 0.35 : -0.35) * ice[i].half : 0 }
        for _ in 0..<60 {
            for i in ice.indices {
                for j in ice.indices where j > i {
                    let way = ice[j].home - ice[i].home, far = simd_length(way), near = (ice[i].half + ice[j].half) * 1.05
                    if far < near {
                        let step = (way.z < 0 ? -1.0 : 1.0) * (near - far) * 0.3
                        ice[i].home.z -= step
                        ice[j].home.z += step
                    }
                    for k in [i, j] {
                        let most = max(0, room(ice[k].home.y) - ice[k].half * 1.15)
                        ice[k].home.z = min(most, max(-most, ice[k].home.z))
                    }
                }
            }
        }
        // Seen from a little above, what stands nearer is drawn lower.
        for i in ice.indices { ice[i].home.y -= ice[i].home.z * tilt; ice[i].at = ice[i].home }
    }

    private mutating func push(_ r: SIMD3<Double>, _ n: SIMD3<Double>, _ d: Double) -> Double {
        let t = simd_cross(r, n), inertia = half * half * (2.0 / 3), amount = d / (1 + simd_length_squared(t) / inertia)
        at += n * amount
        turn = Self.turned(turn, t * (amount / inertia))
        return amount
    }

    private mutating func rub(_ r: SIMD3<Double>, _ n: SIMD3<Double>, _ pressed: Double, _ grip: Double) {
        let was = from + fromTurn.act(turn.conjugate.act(r)), way = at + r - was, slid = way - n * simd_dot(way, n), far = simd_length(slid)
        if far > 1e-7 { _ = push(r, -slid / far, min(far, grip * pressed)) }
    }

    static func step(_ ice: inout [PourIce], _ dt: Double, in room: Room) {
        let live = ice.indices.filter { ice[$0].isIn }
        guard !live.isEmpty, dt > 0 else { return }
        let steps = live.count > 7 ? 4 : 8, h = dt / Double(steps)
        for i in live { ice[i].bump = 0 }
        for _ in 0..<steps {
            for i in live { ice[i].drift(h, room) }
            let loose = 1 - room.give, soft = (room.isDone ? 1 - room.home * 0.9 : 1) * loose
            for a in live { for b in live where a != b { touch(&ice, a, b, soft) } }
            for i in live { ice[i].lean(room, loose); ice[i].settle(h) }
        }
    }

    /// Falls, floats, and is drawn home.
    private mutating func drift(_ h: Double, _ room: Room) {
        var wet = 0.0, lift = SIMD3<Double>()
        if room.isWet {
            for corner in Self.corners {
                let r = turn.act(corner * (half * 0.8)), under = min(1, max(0, (at.y + r.y - room.level) / (half * 0.5) + 0.5)) / 8
                wet += under
                lift += simd_cross(r, SIMD3(0, -3.6 / 0.9 * under, 0))
            }
        }
        sunk = wet
        var pull = SIMD3(0, 3.6 * (1 - wet / 0.9), 0)
        let inertia = half * half * (2.0 / 3)
        spin += lift * (h / inertia)
        if room.home > 0 {
            let g = room.home * (room.isDone ? 70 : 14)
            pull.x = (home.x - at.x) * g
            pull.z = (home.z - at.z) * g
            pull.y += ((home.y - at.y) * g - pull.y) * (room.isDone ? 1 : room.home)
            let back = turn.conjugate
            var way = homeTurn * back, best = -1.0
            // A ball has no sides to line up.
            for twin in round < half ? Self.twins : [] {
                let next = homeTurn * twin * back
                if abs(next.real) > best { best = abs(next.real); way = next }
            }
            spin += way.imag * ((way.real < 0 ? -2 : 2) * g * h)
        }
        if wet > 0.1 {
            let run = room.flow(at.x, at.y)
            speed.x += (run.x - speed.x) * min(1, h * 2)
            speed.y += (run.y * 0.5 - speed.y) * min(1, h * 1.1)
            spin.z += run.z * h * 5
        }
        let held = room.isDone ? 9 * room.home : 0, still = room.calm * 6
        speed = (speed + pull * h) * exp(-(held + 0.15 + 4.05 * wet + still) * h)
        let turning = simd_length(spin), limit = 15 - 11 * wet
        spin *= exp(-(0.5 + 2.9 * wet + held + still) * h) * (turning > limit ? limit / turning : 1)
        from = at
        fromTurn = turn
        pace = simd_length(speed)
        before = speed.y
        at += speed * h
        turn = Self.turned(turn, spin * h)
    }

    /// The corners and edges of `a` against the round-edged sides of `b`.
    private static func touch(_ ice: inout [PourIce], _ a: Int, _ b: Int, _ soft: Double) {
        let way = ice[a].at - ice[b].at
        guard soft > 0, simd_length(way) < (ice[a].half + ice[b].half) * 1.74 else { return }
        let ka = ice[a].half - ice[a].round, kb = ice[b].half - ice[b].round, near = ice[a].round + ice[b].round
        for point in ka > 1e-6 ? points : [SIMD3()] {
            let r = ice[a].turn.act(point * ka), l = ice[b].turn.conjugate.act(ice[a].at - ice[b].at + r), q = simd_abs(l) - kb, most = q.max()
            if most > near { continue }
            var n = SIMD3<Double>(), deep: Double
            if most <= 0 {
                let axis = q.x == most ? 0 : q.y == most ? 1 : 2
                n[axis] = l[axis] < 0 ? -1 : 1
                deep = near - most
            } else {
                let out = simd_max(q, SIMD3()) * SIMD3(l.x < 0 ? -1 : 1, l.y < 0 ? -1 : 1, l.z < 0 ? -1 : 1), far = simd_length(out)
                deep = near - far
                if deep <= 0 { continue }
                n = out / far
            }
            n = ice[b].turn.act(n)
            let rb = ice[a].at + r - ice[b].at, meeting = -simd_dot(ice[a].speed - ice[b].speed, n)
            ice[a].bump = max(ice[a].bump, meeting)
            deep = min(deep, 0.004) * 0.5 * soft
            let la = ice[a].push(r, n, deep), lb = ice[b].push(rb, -n, deep)
            ice[a].rub(r, n, la, 0.12)
            ice[b].rub(rb, -n, lb, 0.12)
        }
    }

    /// Stays inside the wall and on the floor.
    private mutating func lean(_ room: Room, _ loose: Double) {
        let reach = half - round
        for corner in reach > 1e-6 ? Self.corners : [SIMD3()] {
            var r = turn.act(corner * reach)
            let y = at.y + r.y
            // What is dropped in comes down over the mouth of the glass and never beside it, so the wall goes on above the rim.
            do {
                let x = at.x + r.x - room.middle(y), z = at.z + r.z, far = hypot(x, z), most = max(0.002, room.halfWidth(y) - round)
                if far > most, far > 1e-6 {
                    let slope = y > room.rim ? (room.halfWidth(y + 0.004) - room.halfWidth(y - 0.004)) / 0.008 : 0, long = hypot(1, slope)
                    let n = SIMD3(-x / far / long, slope / long, -z / far / long)
                    bump = max(bump, -simd_dot(speed, n))
                    let pressed = push(r, n, (far - most) / long * (room.isDone ? 0.5 : 1) * loose)
                    rub(r, n, pressed, 0.10)
                }
            }
            r = turn.act(corner * reach)
            let over = at.y + r.y + round - room.floor
            if over > 0, !(room.isDone && room.home > 0.6) {
                bump = max(bump, speed.y)
                let pressed = push(r, SIMD3(0, -1, 0), over)
                rub(r, SIMD3(0, -1, 0), pressed, 0.28)
                landing = speed.y
            }
        }
    }

    private mutating func settle(_ h: Double) {
        speed = (at - from) / h
        // Lumps pressed into each other part at a walk: being set free is not a throw.
        let fast = simd_length(speed), most = max(pace, 0.9)
        if fast > most { speed *= most / fast; at = from + speed * h }
        speed.y = max(speed.y, min(-0.55, before))
        if landing > 0.35, speed.y > -0.05 { speed.y -= landing * 0.16 }
        landing = 0
        spin = Self.spinning(fromTurn, turn) / h
    }
}
