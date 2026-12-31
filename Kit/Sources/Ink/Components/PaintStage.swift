import Catalog
import Foundation
import SwiftUI
import Synchronization
#if os(iOS)
import CoreMotion
import UIKit
#endif

/// The glass being painted: how much is poured, how wet the paper is, how the surface sways. One stage outlives the pages
/// that show it, so a half-poured drink is still half poured on its recipe page and after iPhone Duo opens or closes.
/// Nothing moves on its own: once the paint has settled the clock stops.
@MainActor @Observable public final class PaintStage {
    /// The drink of the first page, and of its recipe.
    public static let shared = PaintStage()

    /// `waiting` stands empty until someone pours it, also where nothing moves.
    public enum Entrance { case pencil, waiting, wet, painted, flooded }

    public private(set) var drink: PaintDrink?
    /// 0 is a pencil drawing, 1 a finished drink.
    public private(set) var poured = 0.0
    /// The paint going in right now, by index.
    public private(set) var pouring: Int?
    /// The ice is going in, or the last of the fruit.
    public private(set) var isIcing = false
    public private(set) var isGarnishing = false
    /// None of the ice is in the glass yet.
    public private(set) var hasIceWaiting = false
    /// Something is on its way into the glass, and the page says what.
    public var isBusy: Bool { pouring != nil || isIcing || isGarnishing || isEmptying }
    /// The last glass is being drunk to make room.
    public private(set) var isEmptying = false
    /// What the glass is finished with, cut out of its print.
    public private(set) var fruit: [CGImage] = []
    /// One glass is sliding out for the next.
    public private(set) var isTurning = false
    /// Counts the glasses a hand has filled. One that arrives already full is not among them.
    public private(set) var fills = 0
    @ObservationIgnored private var wasFull = false
    /// Someone has poured by hand for long enough to know how.
    public private(set) var isPractised = false
    private(set) var sheet: CGImage?
    /// Changes with every frame drawn.
    private(set) var frame = 0

    struct Pose {
        /// How far the page's own colour still covers it, after a drop from the card ran over it.
        var flood = 0.0
        /// How far the surface tips, and how far across the page the glass stands.
        var tilt = 0.0, x = 0.0, time = 2.0
        var light = Light.noon
    }

    struct Light: Equatable {
        var sun, reach, night, noon: Double
        var sky: RGB
        static let dawn = Light(sun: 1, reach: 1.05, night: 0, noon: 0, sky: RGB(r: 0.955, g: 0.945, b: 0.965))
        static let noon = Light(sun: 0.35, reach: 0.35, night: 0, noon: 1, sky: RGB(r: 1, g: 1, b: 1))
        static let dusk = Light(sun: -1, reach: 1.5, night: 0, noon: 0, sky: RGB(r: 0.985, g: 0.915, b: 0.86))
        /// After dinner with the lights on: hardly a shadow, warm white paper.
        static let evening = Light(sun: -0.55, reach: 0.7, night: 0, noon: 0.72, sky: RGB(r: 0.985, g: 0.945, b: 0.905))
        static let lamp = Light(sun: -0.8, reach: 0.85, night: 1, noon: 1, sky: RGB(r: 1, g: 1, b: 1))

        /// Paper by the window: which way the light falls follows the clock.
        static func daylight(at hour: Int) -> Light {
            switch hour {
            case 5..<11: dawn
            case 11..<16: noon
            case 16..<20: dusk
            default: evening
            }
        }

        func toward(_ other: Light, _ t: Double) -> Light {
            func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
            return Light(sun: mix(sun, other.sun), reach: mix(reach, other.reach), night: mix(night, other.night),
                         noon: mix(noon, other.noon), sky: sky.mix(other.sky, t))
        }

        func isNear(_ other: Light) -> Bool {
            abs(sun - other.sun) + abs(reach - other.reach) + abs(night - other.night) + abs(noon - other.noon) < 0.01
        }
    }

    @ObservationIgnored private(set) var pose = Pose()
    @ObservationIgnored private var target = Light.noon
    /// What is in the glass, and what is on its way there.
    @ObservationIgnored private(set) var glass: PourGlass?
    /// Where the print stands on the screen, for a finger.
    @ObservationIgnored private var print: (corner: CGPoint, side: CGFloat)?
    @ObservationIgnored private var held = false
    /// A hand did this, so it is heard and felt.
    @ObservationIgnored private var byHand = false
    @ObservationIgnored private var stirred: CGPoint?
    /// How long a hand has poured, all told.
    @ObservationIgnored private var practice = 0.0
    /// The page pours by itself as far as `until`.
    @ObservationIgnored private var auto = false
    @ObservationIgnored private var until = 1.0
    @ObservationIgnored private var runs = false
    @ObservationIgnored private var opened = false
    @ObservationIgnored private var dragging = false
    @ObservationIgnored private var grip = 0.0
    @ObservationIgnored private var slide = 0.0
    @ObservationIgnored private var sway = 0.0
    @ObservationIgnored private var lean = 0.0
    @ObservationIgnored private var felt = 0.0
    /// How the phone has been held of late. Against that the drink tips, and in a moment it lies level again.
    @ObservationIgnored private var usual: Double?
    @ObservationIgnored private var turn: Turn?
    /// The turn a finger took hold of. Let go the same way, the glass goes on where it was going.
    @ObservationIgnored private var caught: Turn?
    /// The finger took hold of a glass standing in its place, and not of one on its way.
    @ObservationIgnored private var stood = true
    @ObservationIgnored private var landing = false
    @ObservationIgnored private var sheets: [(id: String, image: CGImage)] = []
    @ObservationIgnored private var loading: Task<Void, Never>?
    /// The print of the drink the page is about to open with.
    @ObservationIgnored private var expected: (id: String, sheet: Task<CGImage?, Never>, done: Early)?
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var still = false
    @ObservationIgnored private var sound: PourSound?
    #if os(iOS)
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last: CFTimeInterval = 0
    @ObservationIgnored private var motion: CMMotionManager?
    @ObservationIgnored private let touch = PourTouch()
    #endif

    private final class Early: Sendable { let image = Mutex<CGImage?>(nil) }

    private struct Turn {
        var next: PaintDrink
        var entrance: Entrance
        let direction: Double
        /// Page widths a second, on its way out.
        var speed: Double
        var waited = 0.0
    }

    /// Far enough over, in page widths, for a glass to be out of sight.
    private static let beyond = 0.96
    /// The water of a glass is worked out on this many cells across.
    @ObservationIgnored private let cells: Int

    public convenience init() { self.init(cells: 58) }
    init(cells: Int) { self.cells = cells }

    // MARK: What the pages ask for

    /// Begins to load the drink the page will open with, before there is a page: laying that out takes as long as the print.
    public func expect(_ id: String) {
        guard drink == nil, expected == nil else { return }
        let done = Early()
        expected = (id, Task.detached(priority: .userInitiated) {
            let image = await PaintSheet.load(id)
            done.image.withLock { $0 = image }
            return image
        }, done)
    }

    /// Puts a drink on the page. The one already there keeps its paint.
    public func show(_ next: PaintDrink, entrance: Entrance) {
        guard drink?.id != next.id || sheet == nil else { return }
        silence()
        loading?.cancel()
        turn = nil
        caught = nil
        isTurning = false
        drink = next
        begin(entrance)
        // Ready before the page was, the print is there in its first frame. A task would only come to it once the page is laid out.
        if expected?.id == next.id, let image = expected?.done.image.withLock({ $0 }) { keep(image, for: next.id) }
        sheet = sheets.first { $0.id == next.id }?.image
        cutFruit()
        let early = expected?.id == next.id ? expected?.sheet : nil
        expected = nil
        guard sheet == nil else { wake(); return }
        loading = Task {
            let image = if let early { await early.value } else { await PaintSheet.load(next.id) }
            guard !Task.isCancelled, drink?.id == next.id, let image else { return }
            keep(image, for: next.id)
            sheet = image
            cutFruit()
            wake()
        }
    }

    /// Loads the drinks a swipe away.
    public func warm(_ ids: [String]) {
        Task {
            for id in ids where !sheets.contains(where: { $0.id == id }) {
                if let image = await PaintSheet.load(id) { keep(image, for: id) }
            }
        }
    }

    /// Choosing a name is an explicit request to see this glass fill, even on a return visit.
    public func pourFromMenu(_ next: PaintDrink, reduceMotion: Bool) {
        still = reduceMotion
        if drink?.id == next.id, sheet != nil {
            silence()
            turn = nil
            caught = nil
            isTurning = false
            begin(.pencil)
        } else {
            show(next, entrance: .pencil)
        }
        opened = true
        auto = !still
        until = 1
        wake()
    }

    /// The drink on the page, or the one on its way to it.
    public var heading: PaintDrink? { turn?.next ?? drink }

    /// Slides the next glass in from `direction` (1 is from the right). A glass that was thrown leaves as fast as the finger
    /// let it go. A glass nobody has poured yet comes in empty, `waiting`; any other comes with its drink.
    public func turn(to next: PaintDrink, direction: Double, entrance: Entrance = .wet) {
        // Swiped again before this one is gone: the next one is another.
        if turn != nil, turn?.next.id != next.id {
            turn?.next = next
            turn?.entrance = entrance
            turn?.waited = 0
            warm([next.id])
            return
        }
        guard turn == nil, let drink, next.id != drink.id else { return }
        silence()
        guard !still else {
            show(next, entrance: entrance == .waiting ? .waiting : .painted)
            return
        }
        warm([next.id])
        turn = Turn(next: next, entrance: entrance, direction: direction, speed: -slide * direction)
        dragging = false
        isTurning = true
        wake()
    }

    /// A hand on the glass, or on the page to turn it.
    public var isTouched: Bool { held || dragging || turn != nil || stirred != nil }
    /// The glass as it came: nothing in it, nothing on its way there, and no hand on it.
    public var isUntouched: Bool { poured <= 0 && !isBusy && !isTouched && glass?.ice.contains { $0.isIn } != true }

    /// A finger has come down and may be about to pour.
    func ready() {
        #if os(iOS)
        touch.prepare()
        #endif
    }

    /// A finger down, where it is known.
    public func hold(at point: CGPoint? = nil) {
        guard turn == nil, sheet != nil else { return }
        opened = true
        held = true
        byHand = true
        auto = false
        glass?.hold(at: point.flatMap { place($0) }.map { Double($0.x) })
        wake()
    }

    /// The bottle goes along with the finger.
    func aim(at point: CGPoint) {
        guard held, let x = place(point)?.x else { return }
        glass?.aim(x)
    }

    public func release() {
        held = false
        glass?.release()
        hush()
        wake()
    }

    /// The finger that is down has poured something. Until then it may still be on its way to turn the page.
    var hasLanded: Bool { glass?.hasLanded == true }
    /// Called with the first drop of a hold.
    @ObservationIgnored var landed: (() -> Void)?

    /// Where a point of the screen lies on the print, in sides of it.
    private func place(_ point: CGPoint) -> CGPoint? {
        print.map { CGPoint(x: (point.x - $0.corner.x) / $0.side, y: (point.y - $0.corner.y) / $0.side) }
    }

    func stands(at corner: CGPoint, side: CGFloat) { print = side > 0 ? (corner, side) : nil }

    /// The middle of the drink's surface, on the screen.
    public var surface: CGPoint? {
        guard let print, let glass else { return nil }
        return CGPoint(x: print.corner.x + glass.middle(glass.level) * print.side, y: print.corner.y + glass.level * print.side)
    }

    /// A finger that starts slowly in the drink stirs it. False where it is a swipe.
    func stir(from point: CGPoint, speed: CGFloat) -> Bool {
        // One that is still sliding is caught, not stirred.
        guard turn == nil, abs(pose.x) < 0.02, !still, let glass, glass.isOwn, let at = place(point), glass.holds(at.x, at.y), let print, abs(speed) / print.side < 1.1 else { return false }
        stirred = at
        byHand = true
        return true
    }

    func stir(to point: CGPoint, velocity: CGPoint) {
        guard stirred != nil, let at = place(point), let print else { return }
        glass?.stir(at.x, at.y, velocity.x / print.side, velocity.y / print.side)
        wake()
    }

    func endStir() { stirred = nil }

    /// The pour is heard and felt from the moment it lands.
    private func run(at height: Double) {
        guard held, !runs else { return }
        runs = true
        #if os(iOS)
        touch.start(at: height)
        #endif
        guard L10n.defaults.object(forKey: MixingSoundPlayer.preferenceKey) as? Bool ?? true else { return }
        if sound == nil { sound = PourSound() }
        sound?.start(at: height)
    }

    private func hush() {
        guard runs else { return }
        runs = false
        sound?.stop()
        #if os(iOS)
        touch.stop()
        #endif
    }

    /// Finishes the drink at once, for a tap where holding is not possible.
    public func finish() {
        silence()
        byHand = true
        glass?.full(painted: still)
        publish()
        isPractised = true
        wake()
    }

    /// The glass follows a finger; `offset` is in page widths. One on its way out or in is taken hold of where it is.
    func drag(_ offset: Double) {
        if !dragging {
            dragging = true
            grip = offset - pose.x
            stood = turn == nil && abs(pose.x) < 0.02
            slide = 0
            caught = turn
            turn = nil
            isTurning = false
        }
        auto = false
        let next = offset - grip
        sway += (next - pose.x) * 3.2
        glass?.lurch((next - pose.x) * 0.9)
        pose.x = next
        wake()
    }

    /// Lets go of the glass, which keeps the finger's `speed` in page widths a second. The way to turn, 1 for the next glass
    /// and -1 for the one before, or nil where it only comes back to its place or goes on where it was going.
    @discardableResult func endDrag(_ offset: Double = 0, speed: Double = 0) -> Double? {
        guard dragging else { return nil }
        dragging = false
        slide = min(9, max(-9, speed))
        wake()
        defer { caught = nil }
        // From its place the finger's own way counts: a quick flick may be over before the glass has followed it.
        let from = stood ? offset : pose.x, thrown = from + slide * 0.12
        // Thrown back from the side it is on, it is on its way home.
        guard abs(thrown) > 0.2, thrown * from > 0 else { return nil }
        let way = thrown < 0 ? 1.0 : -1
        guard var caught, caught.direction == way else { return way }
        caught.speed = -slide * way
        turn = caught
        isTurning = true
        // Only a second throw asks for another one.
        return -(offset + slide * 0.12) * way > 0.2 ? way : nil
    }

    /// A tap on the glass. An empty one gets its ice, or a drop where it takes none, which is how a hand finds out that it pours.
    public func nudge() {
        guard turn == nil, sheet != nil, let glass else { return }
        byHand = true
        opened = true
        if !glass.tap(), !auto { auto = true; until = 0.05 }
        if poured > 0.001, !still { sway += 0.35 }
        wake()
    }

    func light(night: Bool, hour: Int) {
        let next = night ? Light.lamp : .daylight(at: hour)
        guard next != target else { return }
        target = next
        if viewers == 0 || still || frame == 0 { pose.light = next }
        wake()
    }

    func appear(still: Bool) {
        self.still = still
        glass?.isStill = still
        viewers += 1
        wake()
        listen()
    }

    /// Reduce Motion was switched while the page is up.
    func settle(still: Bool) {
        self.still = still
        glass?.isStill = still
        if still { lean = 0 } else { listen() }
        wake()
    }

    func disappear() {
        viewers = max(0, viewers - 1)
        guard viewers == 0 else { return }
        silence()
        #if os(iOS)
        link?.isPaused = true
        motion?.stopDeviceMotionUpdates()
        usual = nil
        lean = 0
        #endif
    }

    // MARK: The clock

    private func begin(_ entrance: Entrance) {
        let light = pose.light
        pose = Pose()
        pose.light = light
        slide = 0
        dragging = false
        byHand = false
        stirred = nil
        guard let drink else { return }
        if glass?.drink.id != drink.id { glass = PourGlass(drink, cells: cells) }
        glass?.isStill = still
        switch still && entrance != .waiting ? .painted : entrance {
        case .pencil, .waiting: glass?.empty()
        case .wet: glass?.full(painted: false)
        case .flooded: glass?.full(painted: false); pose.flood = 1
        case .painted: glass?.full(painted: true)
        }
        wasFull = true
        publish()
    }

    private func cutFruit() {
        guard let sheet, let drink else { return fruit = [] }
        fruit = PaintSheet.fruit(sheet, drink.rest)
    }

    /// What the words on the page follow.
    private func publish() {
        guard let glass else { return }
        if poured != glass.poured { poured = glass.poured }
        if pouring != glass.pouring { pouring = glass.pouring }
        if isIcing != glass.isIcing { isIcing = glass.isIcing }
        if isEmptying != (glass.isDrinking || glass.isReturning) { isEmptying = glass.isDrinking || glass.isReturning }
        if isGarnishing != glass.isGarnishing { isGarnishing = glass.isGarnishing }
        let ice = !glass.ice.isEmpty && !glass.ice.contains { $0.isIn }
        if hasIceWaiting != ice { hasIceWaiting = ice }
        let full = glass.poured >= 0.999 && glass.pouring == nil && !glass.isGarnishing && !glass.isDrinking
        if full, !wasFull, byHand { fills += 1 }
        // A glass that only fills again as it was is not one more that a hand has filled.
        wasFull = full || glass.isReturning
    }

    private func silence() {
        held = false
        auto = false
        glass?.release()
        hush()
    }

    private func keep(_ image: CGImage, for id: String) {
        sheets.removeAll { $0.id == id }
        sheets.append((id, image))
        while sheets.count > 5, let old = sheets.firstIndex(where: { $0.id != drink?.id }) { sheets.remove(at: old) }
    }

    private func wake() {
        frame &+= 1
        #if os(iOS)
        guard viewers > 0 else { return }
        if link == nil {
            let link = CADisplayLink(target: Ticker(self), selector: #selector(Ticker.tick(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        if link?.isPaused != false || last == 0 { last = CACurrentMediaTime() }
        link?.isPaused = false
        #endif
    }

    #if os(iOS)
    /// A display link keeps its target alive; this one lets the stage go.
    private final class Ticker: NSObject {
        weak var stage: PaintStage?
        init(_ stage: PaintStage) { self.stage = stage }
        @MainActor @objc func tick(_ link: CADisplayLink) {
            guard let stage else { link.invalidate(); return }
            let elapsed = min(0.1, max(0, link.targetTimestamp - stage.last))
            stage.last = link.targetTimestamp
            if !stage.step(elapsed) { link.isPaused = true }
        }
    }
    #endif

    /// The liquid sways when the phone is tipped, and comes to rest level in its glass.
    private func listen() {
        #if os(iOS)
        guard !still else { return }
        if motion == nil { motion = CMMotionManager() }
        guard let motion, motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let gravity = data?.gravity else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                // Lying flat there is no down to follow.
                let upright = min(1, hypot(gravity.x, gravity.y) * 1.6)
                let next = max(-0.13, min(0.13, -gravity.x * 0.42)) * upright
                if self.lean(to: next) { self.wake() }
            }
        }
        #endif
    }

    /// Heard and felt, as long as it was a hand that did it.
    private func answer(_ glass: PourGlass) {
        if held, glass.hasLanded, let landed { self.landed = nil; landed() }
        let cues = glass.drain(), height = glass.drink.height(glass.poured)
        if glass.isLanding { run(at: height) } else if runs, !held || glass.pouring == nil || !glass.stream.isOn { hush() }
        if runs {
            sound?.fill(height)
            #if os(iOS)
            touch.fill(height)
            #endif
        }
        guard byHand, viewers > 0 else { return }
        let isHeard = L10n.defaults.object(forKey: MixingSoundPlayer.preferenceKey) as? Bool ?? true
        if isHeard, sound == nil, !cues.isEmpty { sound = PourSound() }
        for cue in cues {
            if isHeard { sound?.answer(cue) }
            #if os(iOS)
            switch cue {
            case .bottle: if held { touch.change() }
            case .thud: touch.arrive()
            case .land: touch.change()
            case .chime: touch.finish()
            default: break
            }
            #endif
        }
    }

    /// How far the surface is asked to tip.
    var leaning: Double { lean }

    /// Thirty times a second. True when the drink has to move for it.
    @discardableResult func lean(to next: Double) -> Bool {
        guard let usual else { usual = next; felt = next; return false }
        felt += (next - felt) * 0.35
        self.usual = usual + (felt - usual) * 0.05
        // A hand is never quite still; only a real tilt moves the drink.
        let tip = abs(felt - usual) > 0.02 ? max(-0.13, min(0.13, felt - usual)) : 0
        guard tip == 0 ? lean != 0 : abs(tip - lean) > 0.012 else { return false }
        lean = tip
        return true
    }

    /// Moves everything on by `dt`. False once nothing is left to move.
    @discardableResult func step(_ dt: Double) -> Bool {
        guard drink != nil, sheet != nil, dt > 0 else { return sheet != nil }
        pose.time += dt
        var moving = false

        if var turn {
            turn.speed = min(9, turn.speed + dt * 22)
            pose.x -= turn.direction * turn.speed * dt
            let t = min(1, abs(pose.x) / Self.beyond)
            pose.tilt += (0.10 * turn.direction * t - pose.tilt) * min(1, dt * 12)
            if t >= 1 { pose.x = -Self.beyond * turn.direction; turn.waited += dt }
            self.turn = turn
            // The next print may still be decoding; the empty page waits for it, but not for ever.
            if turn.waited > 1.5 {
                self.turn = nil
                isTurning = false
                slide = 0
                return true
            }
            if t >= 1, let image = sheets.first(where: { $0.id == turn.next.id })?.image {
                self.turn = nil
                isTurning = false
                self.drink = turn.next
                sheet = image
                cutFruit()
                begin(turn.entrance)
                // It comes in as fast as the last one left.
                pose.x = Self.beyond * turn.direction
                slide = -turn.direction * min(5, turn.speed)
                sway = -0.5 * turn.direction
                landing = true
            }
            frame &+= 1
            return true
        }

        if let glass {
            glass.isHandheld = held
            glass.tilt = pose.tilt
            if let print { glass.above = min(1.6, max(0.1, print.corner.y / print.side)) }
            if glass.step(dt, held: held, auto: auto) { moving = true }
            if auto, glass.poured >= until { auto = false }
            answer(glass)
            if held, glass.isLanding { practice += dt; if practice > 0.6, !isPractised { isPractised = true } }
            publish()
        }
        if pose.flood > 0 { pose.flood = max(0, pose.flood - dt / 0.62); moving = true }
        if !dragging, abs(pose.x) > 0.0005 || abs(slide) > 0.0005 {
            // Response 0.42 s, damping 0.84.
            let pull = -pose.x * 224 - slide * 25
            slide += pull * dt
            pose.x += slide * dt
            sway += pull * dt * 0.02
            moving = true
            if landing, abs(pose.x) < 0.02 {
                landing = false
                #if os(iOS)
                touch.arrive()
                #endif
            }
        }
        if still { sway = 0; pose.tilt = 0 }
        let level = still ? 0 : lean
        if abs(level - pose.tilt) > 0.0006 || abs(sway) > 0.004 {
            sway += ((level - pose.tilt) * 62 - sway * 4.6) * dt
            pose.tilt = max(-0.16, min(0.16, pose.tilt + sway * dt))
            moving = true
        }
        if !pose.light.isNear(target) { pose.light = pose.light.toward(target, 1 - exp(-dt * 2.4)); moving = true } else { pose.light = target }
        frame &+= 1
        return moving
    }
}
