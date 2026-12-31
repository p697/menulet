import Foundation
import simd

/// How a bottle pours: how wide its stream is, how thick, whether what comes out sinks or rises, and with what force it lands.
struct PourFlow: Sendable, Equatable {
    let width, thick, weight, force: Double
    /// Shaken or dropped in, not poured.
    var drops = false
    var fizzes = false

    static let spirit = PourFlow(width: 0.0052, thick: 0, weight: -0.25, force: 1)
    static let liqueur = PourFlow(width: 0.0050, thick: 0.35, weight: 0.55, force: 0.8)
    static let juice = PourFlow(width: 0.0082, thick: 0.05, weight: 0.28, force: 1.1)
    static let syrup = PourFlow(width: 0.0030, thick: 1, weight: 1.7, force: 0.45)
    static let soda = PourFlow(width: 0.0072, thick: 0, weight: 0.10, force: 1.25, fizzes: true)
    static let dash = PourFlow(width: 0, thick: 0, weight: 0.9, force: 1, drops: true)
    /// Let down over the back of a spoon, so that it stays on top.
    static let float = PourFlow(width: 0.0046, thick: 0.25, weight: -1.3, force: 0.16)
}

/// One glass being poured. First the ice, then each bottle in turn, then the fruit; and last the colour comes up into the
/// finished picture. Everything seen has a cause: a cube lies where it fell, the stream breaks on it, and what it knocks into
/// is heard. It knows nothing of pages, pictures or sound, and works everything out from the time that has passed.
final class PourGlass {
    /// What a hand on the glass hears and feels.
    enum Cue: Equatable { case bottle, ice(Double, size: Double), thud, drop, land, chime }

    struct Drop {
        var x, y, vx, vy: Double
        let r: Double, color: RGB
        /// It falls onto the drink as a dash does, or is the last of a stream; the others are thrown up by it.
        var dash = false, drip = false
    }

    /// Fruit on its way to the rim. `there` is 1 while it is in the picture.
    struct Fruit {
        let box: [Double]
        var there = 0.0, up = 0.0, across = 0.0, turn = 0.0, speed = 0.0, bounce = 0.0
        var isOn = false
        var middle: Double { (box[0] + box[2]) / 2 }
        var low: Double { box[3] }
    }

    let drink: PaintDrink
    let water: PourWater
    private let hurry: Double
    private(set) var poured = 0.0
    private(set) var pouring: Int?
    /// 0 is a drink still being made, 1 the finished picture.
    private(set) var gate = 0.0
    /// The marks on the paper round the glass, and how wet they are.
    private(set) var wash = 0.0, damp = 0.0
    /// 1 while anything in the glass moves on its own account; the picture waits for 0.
    private(set) var loose = 0.0, foam = 0.0, fizz = 0.0
    /// How much of what moves is seen. A finger in the finished picture blurs it over; it does not cut to another one.
    private(set) var stirred = 0.0
    private(set) var ice: [PourIce]
    private(set) var fruit: [Fruit]
    private(set) var drops: [Drop] = []
    /// The surface from wall to wall, and how fast each bit of it moves.
    private(set) var wave = [Double](repeating: 0, count: 64)
    private var rise = [Double](repeating: 0, count: 64)
    private(set) var stream = Stream()
    /// Seconds since the glass was full.
    private(set) var since = 0.0
    private(set) var cues: [Cue] = []
    /// The stream is on the drink, so it is heard.
    private(set) var isLanding = false
    /// The ice is on its way into the glass, and no bottle is.
    var isIcing: Bool { begun && poured < 0.001 && !ice.isEmpty && (!queue.isEmpty || rest > 0) }
    /// Full, and what goes on top is still on its way, from the last drop of the last bottle on: the words wait for all of it.
    var isGarnishing: Bool { poured >= 0.999 && dressing != .done && !isDrinking }

    struct Stream {
        var isOn = false, isEnding = false
        var x = 0.0, top = 9.0, head = -1.0, speed = 0.0, fall = 0.0, open = 0.0
        var color = RGB(r: 1, g: 1, b: 1), flow = PourFlow.spirit
        /// Where it runs off a cube and into the drink.
        var side: (x: Double, y0: Double, y1: Double)?
    }

    private enum Dressing { case waiting, falling, done }
    private var queue: [Int] = []
    private var time = 0.0, begun = false, pressed = 0.0, idle = 0.0, rest = 0.0, nextIce = 0.0, chained = false
    private var dressing = Dressing.waiting, dash = 0.0, dashes = 0, give = 0.0, want: Double?
    private(set) var isDrinking = false
    /// The finger that is down has brought a drop into the glass: from here on it pours, whatever way it goes.
    private(set) var hasLanded = false
    /// What is in the glass was poured by hand, and may be stirred by it.
    private(set) var isOwn = false
    /// This touch began to empty a finished glass, and where it was not meant to, the glass is filling again as it was.
    private var isEmptied = false
    private(set) var isReturning = false
    /// A hand went into the drink after it was full.
    private var isTouched = false
    private var drunk = 0.0
    /// Where the ice lies in an empty glass, for the eyes that want nothing to fall.
    private var lying: [(at: SIMD3<Double>, turn: simd_quatd)] = []
    private var seed: UInt64
    /// Out of sight above the page, where things are dropped from.
    var above = 0.5
    /// Nothing falls and nothing sways.
    var isStill = false
    var tilt = 0.0

    init(_ drink: PaintDrink, cells: Int = 58) {
        self.drink = drink
        water = PourWater(drink.cut, cells: cells)
        hurry = Self.hurry(drink)
        ice = drink.ice
        fruit = drink.rest.fruit.map { Fruit(box: $0) }
        seed = drink.id.unicodeScalars.reduce(UInt64(11)) { ($0 &* 31) &+ UInt64($1.value) }
        stream.x = spout
        empty()
    }

    private func random() -> Double {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(seed >> 40) / Double(1 << 24)
    }

    // MARK: The glass

    private var rim: (x: Double, y: Double, rx: Double, ry: Double) { drink.rim }
    private var spout: Double {
        if let two = drink.rest.apart { return two[drink.side(at: poured)] - two[2] * 0.3 }
        return drink.cut.cx / 100 - (drink.cut.profile.first?[1] ?? 20) / 100 * 0.35
    }
    private var brim: Double { (drink.cut.profile.first?[0] ?? 20) / 100 }
    func middle(_ y: Double) -> Double {
        if let two = drink.rest.apart { return two[drink.side(at: poured)] }
        return drink.cut.middle(at: y * 100) / 100
    }
    func halfWidth(_ y: Double) -> Double {
        if let two = drink.rest.apart { return two[2] }
        guard y < brim else { return drink.cut.halfWidth(at: y * 100) / 100 }
        let t = min(1, max(0, (y - rim.y) / max(1e-4, brim - rim.y))), lip = rim.rx - 0.012
        return lip + (drink.cut.halfWidth(at: brim * 100) / 100 - lip) * t
    }
    var level: Double {
        guard drink.rest.apart != nil else { return drink.level(max(poured, 0.0001)) }
        let two = drink.sides(max(poured, 0.0001))
        return drink.side(at: poured) == 0 ? two.0 : min(two.1, drink.levels.first ?? 1)
    }
    private var isFull: Bool { poured >= 1 }

    /// What the drink is made of so far, evenly stirred; a layer that keeps to itself is left out.
    private var mixed: SIMD3<Double> { Self.depth(drink.mixture(max(poured, 0.002))) }
    /// What a colour takes from white light.
    static func depth(_ c: RGB) -> SIMD3<Double> { SIMD3(-log(max(c.r, 0.02)), -log(max(c.g, 0.02)), -log(max(c.b, 0.02))) }
    /// The same of a paint. Thinned, a black coffee is not grey but the warm brown it was all along.
    static func takes(_ c: RGB) -> SIMD3<Double> {
        let own = depth(c), mean = own.sum() / 3
        let grey = min(1, max(0, 1 - (own.max() - own.min()) / max(mean, 0.01) / 0.9)) * min(1, max(0, (mean - 0.7) / 0.9))
        return own * (SIMD3(repeating: 1) + SIMD3(-0.42, 0.04, 0.38) * grey)
    }

    /// How far what is in the glass has come round to the picture of it. While it fills it is already painted in the picture's own
    /// colours and in the places it has them, only wet; then it comes into focus.
    var finish: Double { drink.finish(poured) }

    private static func ease(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }

    // MARK: Asked for

    /// A pencil drawing, with everything still to come.
    func empty() {
        poured = 0; gate = 0; wash = 0; damp = 0; loose = 0; stirred = 0; isTouched = false; foam = 0; fizz = 0; since = 0; time = 2
        wave = .init(repeating: 0, count: 64); rise = wave
        drops = []; stream = Stream(); stream.x = spout; cues = []
        pouring = nil; begun = false; pressed = 0; idle = 0; rest = 0; chained = false; isLanding = false
        dressing = .waiting; give = 0; want = nil; isDrinking = false; drunk = 0; dash = 0; dashes = 0
        hasLanded = false; isOwn = false; isEmptied = false; isReturning = false
        for i in ice.indices { ice[i].isIn = false; ice[i].shown = 1 }
        // The first one in lies at the bottom.
        queue = ice.indices.sorted { ice[$0].home.y > ice[$1].home.y }
        nextIce = 0
        for i in fruit.indices { fruit[i] = Fruit(box: fruit[i].box) }
        water.clear()
    }

    /// Everything in its place. `painted` is the finished picture; otherwise the colour is still to come up.
    func full(painted: Bool) {
        empty()
        poured = 1; wash = 1; since = 9; gate = painted ? 1 : 0; damp = painted ? 0 : 1
        queue = []
        for i in ice.indices { ice[i].isIn = true; ice[i].at = ice[i].home; ice[i].turn = ice[i].homeTurn; ice[i].speed = .zero; ice[i].spin = .zero; ice[i].shown = 1 }
        for i in fruit.indices { fruit[i].isOn = true; fruit[i].there = 1 }
        dressing = .done
        foam = drink.foams ? foamHeight : 0
        water.fill(drink.rowsTaken, top: brim, floor: drink.levels.first ?? 1)
    }

    func hold(at x: Double?) { pressed = 0; idle = 0; hasLanded = false; isEmptied = false; if let x { aim(x) }; if !isFull, dressing == .waiting { begun = true } }
    /// The bottle follows the finger as far as the mouth of the glass.
    func aim(_ x: Double) {
        // Of two glasses it is the one whose turn it is.
        if let two = drink.rest.apart { let at = two[drink.side(at: poured)]; want = min(at + two[2] * 0.5, max(at - two[2] * 0.6, x)); return }
        want = min(rim.x + rim.rx * 0.45, max(rim.x - rim.rx * 0.72, x))
    }
    func release() {
        want = nil
        pressed = 0
        // Let go before anything went in, it was only a rest of the finger: a finished picture is not lost to that.
        if isEmptied, !hasLanded { comeBack() }
    }

    /// Whatever had already gone out of it comes in again, faster than it went.
    private func comeBack() {
        isEmptied = false
        isReturning = true
        if poured <= 0 { water.fill(drink.rowsTaken, top: brim, floor: drink.levels.first ?? 1); drunk = 1 }
        isDrinking = false
        stream = Stream()
        stream.x = spout
        drops = []
        pouring = nil
        begun = false
        chained = false
        rest = 0
        dressing = .done
    }

    private func comeBack(_ dt: Double) {
        drunk = max(0, drunk - dt / 0.35)
        poured = drunk > 0 ? 1 - drunk * drunk * (3 - 2 * drunk) : 1
        guard drunk <= 0 else { return }
        for i in fruit.indices where !fruit[i].isOn { fruit[i] = Fruit(box: fruit[i].box); fruit[i].isOn = true; fruit[i].there = 0 }
        wash = min(1, wash + dt * 2.4)
        gate = min(1, gate + dt * 2.4)
        if gate >= 1, wash >= 1 { isReturning = false }
    }

    func begin() { idle = 0; begun = true }
    func drain() -> [Cue] { defer { cues.removeAll(keepingCapacity: true) }; return cues }

    /// A finger on the glass: an empty one gets its ice, a full one rings.
    /// False where there is nothing in it to touch.
    @discardableResult func tap() -> Bool {
        idle = 0
        give = 0
        guard !isStill else { return true }
        if poured < 0.001, !queue.isEmpty { begun = true; return true }
        guard poured > 0.001 || ice.contains(where: \.isIn) else { return false }
        for i in ice.indices where ice[i].isIn {
            ice[i].speed.y -= 0.10 + 0.08 * random()
            ice[i].speed.x += (random() - 0.5) * 0.16
            ice[i].spin.z += (random() - 0.5) * 2.4
        }
        if poured > 0.001 { loose = 1; isTouched = isFull }
        for i in 0..<64 { rise[i] += sin(Double(i) / 63 * .pi * 2) * 0.05 }
        if !ice.isEmpty { cues.append(.ice(0.35, size: ice[0].half)) }
        return true
    }

    /// A finger drawn through the drink, in sides a second.
    func stir(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double) {
        guard poured > 0.02, !isStill, !isDrinking else { return }
        idle = 0
        give = 0
        loose = 1
        isTouched = isFull
        let level = level, vx = min(1.6, max(-1.6, dx)), vy = min(1.6, max(-1.6, dy))
        water.push(x, max(y, level + 0.02), vx * 0.9, vy * 0.9, 0.035, 0.8)
        for i in ice.indices where ice[i].isIn {
            let k = exp(-(pow(ice[i].at.x - x, 2) + pow(ice[i].at.y - y, 2)) / 0.012)
            ice[i].speed.x += vx * k * 0.22
            ice[i].speed.y += vy * k * 0.22
            ice[i].spin.z += vx * k * 5
        }
        rise[spot(x, level, 1)] -= abs(vx) * 0.05
        if hypot(vx, vy) > 0.25, !ice.isEmpty, random() < 0.10 { cues.append(.ice(0.22, size: ice[0].half)) }
    }

    /// Whether a point of the print is in the drink.
    func holds(_ x: Double, _ y: Double) -> Bool {
        poured > 0.05 && !drink.isOpaque && abs(x - middle(y)) < halfWidth(y) && y > level - 0.05 && y < (drink.levels.first ?? 1) + 0.04
    }

    /// The whole glass is moved sideways.
    func lurch(_ v: Double) {
        guard !isStill else { return }
        for i in 0..<64 { rise[i] += (Double(i) / 63 - 0.5) * v }
        for i in ice.indices { ice[i].speed.x -= v * 0.25 }
    }

    // MARK: Time

    /// False once nothing is left to move.
    func step(_ elapsed: Double, held isDown: Bool, auto: Bool) -> Bool {
        guard elapsed > 0 else { return true }
        let dt = min(elapsed, 0.1), steady = min(dt, 0.034)
        if isDown { press(dt) }
        // A press is spent on the glass it filled: the picture comes up under the finger, and only another one drinks it.
        let held = isDown && !(isFull && !isDrinking && pressed < 0)
        // The last drops fall by themselves: nobody lets go of a glass that is one dash short.
        let wants = held || auto || begun && poured > 0.97 && !isFull && !isDrinking
        time += dt
        if isDrinking { drinkUp(dt, held) }
        if isReturning { comeBack(dt) }
        let goes = wants && !isDrinking && dressing == .waiting, before = poured
        if goes, !isFull { begun = true }
        dropIce(dt)
        if rest > 0 { rest -= dt }
        pour(dt * hurry, goes, wants)
        if isDown, goes, poured > before { hasLanded = true; isOwn = true }
        stream.x += ((want ?? spout) - stream.x) * min(1, dt * 9)
        froth(dt)
        dress(dt)
        colour(dt)
        let level = level, done = isFull && !isDrinking
        moveIce(steady, level, held)
        ripple(steady)
        fly(steady, level)
        let busy = wants || stream.isOn || isDrinking || isReturning || dressing == .falling || dressing == .done && gate < 1 || begun && !queue.isEmpty || !drops.isEmpty || rest > 0
        idle = busy ? 0 : idle + dt
        let calm = min(1, max(0, idle - 1) / 2)
        if poured > 0.0005, !done || loose > 0 || gate < 1 {
            var mood = PourWater.Mood()
            mood.target = mixed
            let near = finish, floats = drink.isFloating(at: poured)
            mood.isLayered = drink.isLayered && pouringLast || floats
            mood.toward = 0.97 * near
            // What is let down over a spoon lies still at once; what is poured in keeps its swirls until nothing more comes.
            mood.settle = floats ? 4 : mood.isLayered ? 0.3 + near * 1.2 : pouring != nil ? 0.22 + 0.9 * near * near : 0.75 + (done ? 0.5 : 0)
            mood.rows = drink.rowsTaken
            mood.damp = 0.55 + calm * 3
            mood.top = brim
            mood.floor = drink.levels.first ?? 1
            water.step(steady, level: level, mood)
        }
        // The picture comes back over what moved, once it lies still again.
        if loose > 0, done, gate > 0.3, idle > 3.5 || water.energy < 0.06 && ice.allSatisfy({ $0.astray < (gate >= 0.99 ? 0.007 : 0.012) }) { loose = max(0, loose - dt * 0.9) }
        // A glass that was only poured does not wait for its ice: drink, ice and paper turn into the picture together.
        if done, dressing == .done, !isTouched { loose = min(loose, 1 - Self.ease(0.08, 1, gate)) }
        if loose <= 0 { isTouched = false }
        stirred = min(loose, stirred + dt * 5)
        let surface = wave.reduce(0) { max($0, abs($1)) } > 0.0004 || rise.reduce(0) { max($0, abs($1)) } > 0.006
        if done, gate >= 1, dressing == .done { return held || loose > 0 || surface && idle < 3 || damp > 0.002 || abs(foam - (drink.foams ? foamHeight : 0)) > 0.0005 }
        let moves = surface || water.energy > 0.010 && poured > 0 || ice.contains { $0.isIn && (simd_length($0.speed) > 0.004 || simd_length($0.spin) > 0.06) }
        return busy || idle < 0.6 || moves && idle < 4
    }

    private var pouringLast: Bool { drink.marks.count > 1 && poured > drink.marks[drink.marks.count - 2] }

    /// A full glass is emptied first, and only by someone who means it.
    private func press(_ dt: Double) {
        guard !isDrinking, !isReturning else { return }
        pressed = isFull && dressing == .done && gate > 0.9 ? pressed + dt : -99
        guard pressed > 0.2 else { return }
        isDrinking = true
        isEmptied = true
        loose = 1
        drunk = 0
    }

    /// It goes down as if someone drank it. The ice stays.
    private func drinkUp(_ dt: Double, _ held: Bool) {
        loose = 1
        gate = max(0, gate - dt * 3.2)
        wash = max(0, wash - dt * 1.4)
        if gate < 0.3 { for i in fruit.indices { fruit[i].isOn = false } }
        guard gate <= 0 else { return }
        drunk = min(1, drunk + dt / 0.8)
        poured = max(0, 1 - drunk * drunk * (3 - 2 * drunk))
        guard drunk >= 1 else { return }
        poured = 0
        isDrinking = false
        dressing = .waiting
        since = 0
        rest = 0.25
        foam = 0
        fizz = 0
        chained = false
        begun = held
        water.clear()
        // What fell in is still there for the next one.
        for i in ice.indices { ice[i].sunk = 0 }
    }

    /// The ice comes first, one lump after another.
    private func dropIce(_ dt: Double) {
        guard begun, !queue.isEmpty, !isDrinking else { return }
        if isStill {
            for i in queue { ice[i].isIn = true; ice[i].speed = .zero; ice[i].spin = .zero; ice[i].shown = 0 }
            queue = []
            float()
            return
        }
        nextIce -= dt
        guard nextIce <= 0 else { return }
        let crushed = ice.count > 7
        // Crushed ice comes by the scoop.
        for _ in 0..<(crushed ? 2 : 1) where !queue.isEmpty {
            let i = queue[0], alone = ice.count == 1, wide = max(0, halfWidth(rim.y) - ice[i].half * 1.5)
            func place() -> SIMD3<Double> {
                let angle = random() * 6.28
                return SIMD3(middle(rim.y) + (alone ? 0.012 : cos(angle) * wide * 0.8), -above * 0.6 - 0.12 - (crushed ? random() * 0.08 : 0), alone ? -0.01 : sin(angle) * wide * 0.8)
            }
            // Never two in one place: where there is no room yet, the next one waits for the last to fall.
            guard let at = (0..<6).lazy.map({ _ in place() }).first(where: { at in
                !self.ice.contains { $0.isIn && simd_length($0.at - at) < ($0.half + self.ice[i].half) * 1.35 }
            }) else { return }
            queue.removeFirst()
            ice[i].isIn = true
            ice[i].at = at
            ice[i].speed = SIMD3(0, 1.1, 0)
            let any = simd_quatd(ix: random() - 0.5, iy: random() - 0.5, iz: random() - 0.5, r: random() - 0.5)
            ice[i].turn = alone ? simd_quatd(ix: 0.05, iy: 0.36, iz: -0.05, r: 0.93).normalized : simd_length(any.vector) > 0.05 ? any.normalized : ice[i].homeTurn
            ice[i].spin = alone ? SIMD3(0.5, 0.5, -0.3) : SIMD3(random() * 8 - 4, random() * 8 - 4, random() * 8 - 4)
            nextIce = alone ? 0.1 : crushed ? 0.055 : 0.12 + ice[i].half * 1.6 + 0.05 * random()
        }
        if queue.isEmpty { rest = ice.count == 1 ? 0.62 : crushed ? 0.42 : 0.50 }
    }

    // MARK: The bottle

    /// Every bottle takes a moment to be picked up. With eight of them the hand has to be quicker, or the finger tires.
    private static func hurry(_ drink: PaintDrink) -> Double {
        let time = drink.paints.indices.reduce(0) { $0 + (drink.flow(of: $1).drops ? 1.3 : drink.beats[$1] / 1.05 + 0.5) }
        return min(1.8, max(1, time / 8))
    }

    /// Where the stream lands: on the drink, or on a cube that stands in its way.
    private func landing(_ level: Double) -> (y: Double, ice: Int?) {
        var y = level, on: Int?
        for i in ice.indices where ice[i].isIn && ice[i].speed.y < 0.5 {
            let dx = (stream.x - ice[i].at.x) / (ice[i].reach * 0.96)
            guard abs(dx) < 1 else { continue }
            let top = ice[i].at.y - ice[i].reach * 0.86 * (1 - dx * dx).squareRoot()
            if top < y - 0.012 { y = top; on = i }
        }
        return (y, on)
    }

    private func pour(_ dt: Double, _ goes: Bool, _ wants: Bool) {
        isLanding = false
        let level = level
        var isPouring = false
        if goes, !isFull, queue.isEmpty, rest <= 0, !stream.isEnding {
            let index = drink.index(at: poured), paint = drink.paints[index], flow = drink.flow(of: index)
            if pouring != index, index > 0, drink.rest.apart != nil { stream = Stream(); stream.x = spout; want = nil }
            if pouring != index { pouring = index; cues.append(.bottle); dash = 0; dashes = 0 }
            let start = index == 0 ? 0 : drink.marks[index - 1], end = drink.marks[index]
            if flow.drops {
                // Three drops from the neck of a small bottle.
                dash += dt
                while dashes < 3, dash > Double(dashes) * 0.26 {
                    drops.append(Drop(x: stream.x + Double(dashes - 1) * 0.02, y: -0.35, vx: 0, vy: 0.9, r: 0.0062, color: paint.color, dash: true))
                    dashes += 1
                }
                poured = min(end - 1e-5, max(poured, start + (end - start) * min(1, max(0, (dash - 0.3) / 0.85))))
                if dash > 1.2 { poured = end; rest = 0.04; dash = 0; dashes = 0 }
            } else {
                isPouring = true
                stream.color = paint.color
                stream.flow = flow
                if !stream.isOn {
                    let x = stream.x
                    stream = Stream(isOn: true, x: x, top: -1.1, head: -max(0.2, above), speed: 2.2, open: index > 0 && chained ? 0.55 : 0, color: paint.color, flow: flow)
                }
                chained = true
                // A bottle just tipped lets out a thread; held, it opens up.
                stream.open = min(1, stream.open + dt * 1.9)
                let hit = landing(level)
                stream.speed += dt * 5
                stream.head = min(hit.y, stream.head + stream.speed * dt)
                if stream.head >= hit.y - 0.001 {
                    stream.head = hit.y
                    isLanding = true
                    // The page pours its own drink a little faster than a hand does.
                    let pace = (end - start) / drink.beats[index] * (want == nil && !isHandheld ? 1.2 : 1) * (0.5 + 0.62 * stream.open)
                    poured = min(end, poured + pace * dt)
                    if poured >= end - 1e-6, !isFull { poured = end; rest = 0.06 }
                    land(hit, paint.color, flow, dt)
                }
            }
        } else if pouring != nil, rest <= 0, !goes || isFull { pouring = nil }
        guard !isPouring, stream.isOn else { stream.isEnding = false; if !stream.isOn { stream.side = nil }; return }
        // The bottle is set upright: the tail follows down and breaks into drops.
        if !stream.isEnding {
            stream.isEnding = true
            stream.fall = wants ? 2 : 1
            if !wants { chained = false }
            stream.top = max(stream.top, -0.5)
            for i in 0..<2 where !isStill {
                drops.append(Drop(x: stream.x, y: stream.top - 0.05 - 0.07 * Double(i), vx: 0, vy: 0.8, r: 0.0036 - 0.0008 * Double(i), color: stream.color, drip: true))
            }
        }
        stream.fall += dt * 5.5
        stream.top += stream.fall * dt
        let hit = landing(level)
        stream.head = max(stream.head, min(hit.y, stream.head + 3 * dt))
        if stream.head >= hit.y - 0.002 { stream.head = hit.y; if stream.top < hit.y - 0.08 { land(hit, stream.color, stream.flow, dt, 0.5) } }
        if stream.top > stream.head { stream = Stream(x: stream.x) }
    }
    var isHandheld = false

    /// Pushes the water, lets its colour in, and makes a small mess.
    private func land(_ hit: (y: Double, ice: Int?), _ color: RGB, _ flow: PourFlow, _ dt: Double, _ part: Double = 1) {
        let level = level, takes = Self.takes(color) * 0.88, x = hit.ice.map(edge) ?? stream.x
        let force = (hit.ice == nil ? 1 : 0.45) * stream.open * part, deep = (drink.levels.first ?? level) - level, down = min(deep * 0.55, 0.07)
        stream.side = hit.ice == nil ? nil : (x, hit.y, max(level, hit.y + 0.01))
        // The steps of the clock are not all as long.
        let k = min(2, dt * 60)
        if deep > 0.004 {
            let gentle = flow == .float ? 0.12 : 1
            water.push(x + sin(time * 9) * 0.004, level + down * 0.35 * gentle, sin(time * 5.3) * 0.12 * force, (0.62 + 0.5 * flow.force) * force * gentle, 0.013 + 0.4 * flow.width, min(1, 0.55 * k))
            water.stain(x, level + 0.006, takes, weight: flow.weight, 0.010 + flow.width * (flow == .float ? 6 : 1.1), 0.55 * force * k)
            if flow != .float { water.stain(x + sin(time * 7) * 0.004, level + down * 0.45, takes, weight: flow.weight, 0.009 + flow.width, 0.34 * force * k) }
            if flow.fizzes { water.push(middle(level) + sin(time * 2.7) * 0.09, level + deep * 0.6, 0, -0.22, 0.04, 0.10 * k) }
        } else { water.stain(x, level + 0.004, takes, weight: 0, 0.06, min(1, 0.6 * k)) }
        guard !isStill else { loose = 1; return }
        rise[spot(x, level, 2)] += (0.10 + 0.20 * random()) * force * flow.force * dt * 3
        if random() < dt * 7 * force * flow.force * (deep < 0.03 ? 1.6 : 1) { splash(x, level, 1, color, 0.45) }
        if let on = hit.ice {
            ice[on].speed.y += 0.10 * dt * force
            ice[on].spin.z += (stream.x - ice[on].at.x) * dt * 20
        } else {
            for i in ice.indices where ice[i].isIn && abs(ice[i].at.x - x) < ice[i].reach + 0.02 && ice[i].at.y > level - ice[i].reach {
                let way = ice[i].at.x < x ? -1.0 : 1
                ice[i].speed.x += way * dt * 0.35 * force
                ice[i].spin.z += way * dt * 2.2 * force
            }
        }
        loose = 1
    }

    /// The side of a cube the stream runs down.
    private func edge(_ i: Int) -> Double {
        let level = level, m = middle(level), h = halfWidth(level)
        return min(m + h * 0.9, max(m - h * 0.9, ice[i].at.x + (stream.x < ice[i].at.x ? -1 : 1) * ice[i].reach * 1.02))
    }

    private func spot(_ x: Double, _ level: Double, _ margin: Int) -> Int {
        min(63 - margin, max(margin, Int(((x - middle(level)) / halfWidth(level) * 0.5 + 0.5) * 63)))
    }

    private func splash(_ x: Double, _ y: Double, _ count: Int, _ color: RGB, _ k: Double) {
        for _ in 0..<count where drops.count < 15 {
            drops.append(Drop(x: x, y: y - 0.004, vx: (random() - 0.5) * 0.34 * k * 1.6, vy: -(0.30 + 0.42 * random()) * k.squareRoot() * 1.05, r: 0.0016 + 0.0026 * random(), color: color))
        }
    }

    private func knock(_ x: Double, _ k: Double) {
        let n = spot(x, level, 3)
        for i in -3...3 { rise[n + i] += k * exp(-Double(i * i) / 5) }
    }

    // MARK: What moves by itself

    private var foamHeight: Double { min(0.040, halfWidth(brim) * 0.30) }

    private func froth(_ dt: Double) {
        let head = drink.foams && !isDrinking ? foamHeight * Self.ease(0.42, 0.97, poured) : 0
        foam += (head - foam) * min(1, dt * 3)
        guard drink.bubbles else { return }
        let want = pouring.map { drink.flow(of: $0).fizzes } == true ? 1.5 : isFull ? 0.38 : 0
        fizz += (want - fizz) * min(1, dt * (want > fizz ? 2.4 : 0.35))
    }

    /// The last touch.
    private func dress(_ dt: Double) {
        guard !isReturning else { fadeFruit(dt); return }
        if isFull, dressing == .waiting, !stream.isOn, drops.allSatisfy({ !$0.dash }) {
            dressing = .falling
            since = 0
            pouring = nil
            begun = false
        }
        guard dressing != .waiting else { fadeFruit(dt); return }
        if !isDrinking { since += dt }
        for i in fruit.indices where dressing == .falling && !fruit[i].isOn && since > 0.28 + Double(i) * 0.34 {
            fruit[i].isOn = true
            fruit[i].there = isStill ? 0 : 1
            guard !isStill else { continue }
            fruit[i].up = -max(0.5, above + fruit[i].low * 0.6)
            fruit[i].speed = 0.6
            fruit[i].turn = i % 2 == 0 ? 0.45 : -0.55
            fruit[i].across = i % 2 == 0 ? 0 : 0.10
        }
        fadeFruit(dt)
        if dressing == .falling, fruit.allSatisfy({ $0.isOn && $0.up >= -0.004 && $0.there >= 1 }), since > (fruit.isEmpty ? 0.10 : 0) {
            dressing = .done
            if fruit.isEmpty { cues.append(.chime) }
        }
        if dressing == .done, !isDrinking, gate < 1 { gate = min(1, gate + dt / (isStill ? 0.4 : 2)) }
    }

    /// 0–1: how far each piece still has to fall, for its turn and its drift.
    func height(of piece: Fruit) -> Double { min(1, max(0, -piece.up / 0.62)) }

    private func fadeFruit(_ dt: Double) {
        for i in fruit.indices {
            if fruit[i].isOn {
                if fruit[i].there < 1 { fruit[i].there = min(1, fruit[i].there + dt * 3.2) }
                if fruit[i].up < 0 {
                    fruit[i].speed += dt * 4.6
                    fruit[i].up = min(0, fruit[i].up + fruit[i].speed * dt)
                    guard fruit[i].up == 0 else { continue }
                    let x = fruit[i].middle
                    knock(x, 0.05)
                    splash(min(rim.x + rim.rx * 0.6, max(rim.x - rim.rx * 0.6, x)), level, 3, drink.signature, 0.5)
                    for k in ice.indices where ice[k].isIn { ice[k].speed.y += 0.05 * exp(-pow(ice[k].at.x - x, 2) / 0.01) }
                    loose = 1
                    fruit[i].bounce = 0.16
                    cues.append(i == fruit.count - 1 ? .chime : .drop)
                    cues.append(.land)
                } else if fruit[i].bounce > 0 {
                    fruit[i].bounce *= exp(-dt * 7)
                    if fruit[i].bounce < 0.004 { fruit[i].bounce = 0 }
                }
            } else if fruit[i].there > 0 {
                fruit[i].there = max(0, fruit[i].there - dt * 3.2)
                fruit[i].up = fruit[i].there > 0 ? -(1 - fruit[i].there) * 0.10 : 0
            }
        }
    }

    /// The angle a piece is held at, in radians.
    func angle(of piece: Fruit) -> Double { piece.up < 0 ? piece.turn * height(of: piece) : sin(time * 26) * piece.bounce * 0.35 }

    /// The marks round the glass spread with what has gone in. They dry toward the picture's own while the glass fills, so the
    /// paper has little left to change when it is full.
    private func colour(_ dt: Double) {
        let want = isDrinking ? wash : dressing == .done ? 1 : poured
        wash += (want - wash) * min(1, dt * 2.2)
        let wet = gate > 0 || poured < 0.002 ? 0 : 1 - 0.65 * Self.ease(0.45, 1, poured)
        damp += (wet - damp) * min(1, dt * (wet > 0 ? 3 : 1.6))
        if damp < 0.002 { damp = 0 }
    }

    private func moveIce(_ dt: Double, _ level: Double, _ held: Bool) {
        for i in ice.indices where ice[i].isIn && ice[i].shown < 1 { ice[i].shown = min(1, ice[i].shown + dt * 4) }
        guard !isStill else { return float() }
        guard ice.contains(where: \.isIn) else { return }
        let done = isFull && !isDrinking
        // The finished picture is not disturbed by what lies under it.
        if done, gate >= 1, loose <= 0 { return }
        let home = isDrinking ? 0 : done ? (dressing == .done ? 1 : 0.8) : Self.ease(0.62, 1, poured) * 0.45
        give = done && dressing == .done && !held && water.energy < 0.06 ? min(1, give + dt * 0.7) : 0
        let water = water
        let room = PourIce.Room(middle: middle, halfWidth: halfWidth, rim: rim.y, floor: drink.rest.floor(drink.cut), level: level, isWet: poured > 0.001, isDone: done,
                                home: done && held ? home * 0.5 : home, give: give, calm: min(1, max(0, idle - 1) / 2), flow: { water.flow($0, $1) })
        PourIce.step(&ice, dt, in: room)
        for i in ice.indices where ice[i].isIn {
            if ice[i].bump > 0.10, time - ice[i].heard > 0.07 {
                ice[i].heard = time
                cues.append(.ice(min(0.9, max(0.05, ice[i].bump * 0.8)), size: ice[i].half))
                if ice[i].bump > 0.5, ice.count == 1, poured < 0.001 { cues.append(.thud) }
            }
            guard poured > 0.001 else { continue }
            if ice[i].sunk > 0, ice[i].sunk < 1, abs(ice[i].speed.y) > 0.05 { knock(ice[i].at.x, ice[i].speed.y * dt * 0.6) }
            if ice[i].sunk > 0.2, poured < 0.999 || loose > 0.5 {
                water.push(ice[i].at.x, max(ice[i].at.y, level + 0.01), ice[i].speed.x, ice[i].speed.y, ice[i].reach * 0.5, poured < 0.999 ? 0.35 : 0.2)
            }
        }
    }

    /// Where nothing may move by itself the ice lies at the bottom from the start, and rises only as far as the drink does.
    private func float() {
        guard ice.contains(where: \.isIn) else { return }
        if lying.isEmpty { lying = settled() }
        let rise = Self.ease(0, 1, poured), level = level
        for i in ice.indices where ice[i].isIn {
            let low = lying[i], home = ice[i].home
            var at = low.at + (home - low.at) * rise
            // It never stands higher out of the drink than ice does, nor lower than the glass goes.
            at.y = poured >= 1 ? home.y : min(max(low.at.y, home.y), max(at.y, min(low.at.y, level - ice[i].half * 0.25)))
            ice[i].at = at
            ice[i].turn = simd_slerp(low.turn, ice[i].homeTurn, rise)
        }
    }

    /// How the lumps come to lie in the empty glass, worked out at once instead of shown.
    private func settled() -> [(at: SIMD3<Double>, turn: simd_quatd)] {
        let kept = (ice, queue, begun, cues, rest, nextIce, time, seed, poured, isDrinking)
        defer { (ice, queue, begun, cues, rest, nextIce, time, seed, poured, isDrinking) = kept; isStill = true }
        isStill = false
        begun = true
        poured = 0
        isDrinking = false
        for i in ice.indices { ice[i].isIn = false }
        queue = ice.indices.sorted { ice[$0].home.y > ice[$1].home.y }
        for _ in 0..<(90 + ice.count * 14) { dropIce(1 / 60); moveIce(1 / 60, 9, false) }
        return ice.map { ($0.at, $0.turn) }
    }

    private func ripple(_ dt: Double) {
        guard !isStill else { return }
        let h = dt / 4, calm = 3.4 + min(1, max(0, idle - 1) / 2) * 6
        for _ in 0..<4 {
            for i in 0..<64 { rise[i] += ((wave[max(0, i - 1)] + wave[min(63, i + 1)] - 2 * wave[i]) * 1500 - wave[i] * 16) * h }
            var mean = 0.0
            for i in 0..<64 { rise[i] *= exp(-h * calm); wave[i] += rise[i] * h; mean += wave[i] / 64 }
            for i in 0..<64 { wave[i] = min(0.02, max(-0.02, wave[i] - mean)) }
        }
    }

    private func fly(_ dt: Double, _ level: Double) {
        guard !drops.isEmpty else { return }
        for i in drops.indices.reversed() {
            drops[i].vy += dt * 2.9
            drops[i].x += drops[i].vx * dt
            drops[i].y += drops[i].vy * dt
            let drop = drops[i], falls = drop.dash || drop.drip
            if drop.vy > 0, drop.y > (falls ? landing(level).y : level), abs(drop.x - middle(level)) < halfWidth(level) * 0.96 {
                if poured > 0.001 || drop.dash {
                    if !isStill { knock(drop.x, drop.dash ? 0.035 : 0.008) }
                    if falls {
                        water.stain(drop.x, level + 0.012, Self.takes(drop.color), weight: drop.dash ? 0.9 : 0.1, drop.dash ? 0.016 : 0.008, 0.9)
                        water.push(drop.x, level + 0.02, 0, 0.35, 0.014, 0.7)
                        loose = 1
                    }
                }
                if drop.dash { cues.append(.drop) }
                drops.remove(at: i)
                continue
            }
            // Thrown up inside the glass, it stays inside.
            if !falls, abs(drop.x - middle(drop.y)) > halfWidth(drop.y) - 0.006 { drops[i].vx *= -0.3 }
            if drop.y > 1.1 { drops.remove(at: i) }
        }
    }
}
