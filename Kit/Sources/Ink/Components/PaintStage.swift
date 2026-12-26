import Catalog
import Foundation
import SwiftUI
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

    public enum Entrance { case pencil, wet, painted, flooded }

    public private(set) var drink: PaintDrink?
    /// 0 is a pencil drawing, 1 a finished drink.
    public private(set) var poured = 0.0
    /// The paint going in right now, by index.
    public private(set) var pouring: Int?
    /// One glass is sliding out for the next.
    public private(set) var isTurning = false
    /// Someone has poured by hand for long enough to know how.
    public private(set) var isPractised = false
    private(set) var sheet: CGImage?
    /// Changes with every frame drawn.
    private(set) var frame = 0

    struct Pose {
        /// How far the page's own colour still covers it, after a drop from the card ran over it.
        var flood = 0.0
        var gate = 0.0, dry = 0.0, tilt = 0.0, ring = 0.0, x = 0.0, time = 2.0
        var streamTop = 9.0, streamHead = -0.4, stream = 0.0, streamColor = RGB(r: 1, g: 1, b: 1)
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
    @ObservationIgnored private var held = false
    /// How long the finger has been down on this glass, and all told.
    @ObservationIgnored private var pressed = 0.0
    @ObservationIgnored private var practice = 0.0
    /// The page pours by itself as far as `until`.
    @ObservationIgnored private var auto = false
    @ObservationIgnored private var until = 1.0
    @ObservationIgnored private var rest = 0.0
    @ObservationIgnored private var runs = false
    @ObservationIgnored private var opened = false
    @ObservationIgnored private var rinsing = false
    @ObservationIgnored private var rinse = 0.0
    @ObservationIgnored private var dragging = false
    @ObservationIgnored private var grip = 0.0
    @ObservationIgnored private var streamHead = -0.4
    @ObservationIgnored private var slide = 0.0
    @ObservationIgnored private var sway = 0.0
    @ObservationIgnored private var lean = 0.0
    @ObservationIgnored private var felt = 0.0
    /// How the phone has been held of late. Against that the drink tips, and in a moment it lies level again.
    @ObservationIgnored private var usual: Double?
    @ObservationIgnored private var turn: Turn?
    @ObservationIgnored private var landing = false
    @ObservationIgnored private var sheets: [(id: String, image: CGImage)] = []
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var still = false
    @ObservationIgnored private var sound: PourSound?
    #if os(iOS)
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last: CFTimeInterval = 0
    @ObservationIgnored private var motion: CMMotionManager?
    @ObservationIgnored private let touch = PourTouch()
    #endif

    private struct Turn {
        var next: PaintDrink
        let direction: Double
        let dry: Double
        /// Page widths a second.
        var speed: Double
        var progress = 0.0
        var waited = 0.0
    }

    /// Far enough over, in page widths, for a glass to be out of sight.
    private static let beyond = 0.96
    /// The page pours its own drink a little faster than a hand does.
    private static let byItself = 1.2

    public init() {}

    // MARK: What the pages ask for

    /// Puts a drink on the page. The one already there keeps its paint.
    public func show(_ next: PaintDrink, entrance: Entrance) {
        guard drink?.id != next.id || sheet == nil else { return }
        silence()
        loading?.cancel()
        turn = nil
        isTurning = false
        drink = next
        begin(entrance)
        sheet = sheets.first { $0.id == next.id }?.image
        guard sheet == nil else { wake(); return }
        loading = Task {
            let image = await PaintSheet.load(next.id)
            guard !Task.isCancelled, drink?.id == next.id, let image else { return }
            keep(image, for: next.id)
            sheet = image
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

    /// The first drink of the day pours itself, once.
    public func pourItself() {
        guard !still, !opened, poured < 1, !held else { return }
        opened = true
        auto = true
        until = 1
        wake()
    }

    /// The drink on the page, or the one on its way to it.
    public var heading: PaintDrink? { turn?.next ?? drink }

    /// Slides the next glass in from `direction` (1 is from the right). A glass that was thrown leaves at that `speed`.
    public func turn(to next: PaintDrink, direction: Double, speed: Double = 0) {
        // Swiped again before this one is gone: the next one is another.
        if turn != nil, turn?.next.id != next.id {
            turn?.next = next
            turn?.waited = 0
            warm([next.id])
            return
        }
        guard turn == nil, let drink, next.id != drink.id else { return }
        silence()
        guard !still else {
            show(next, entrance: .painted)
            return
        }
        warm([next.id])
        turn = Turn(next: next, direction: direction, dry: pose.dry, speed: max(3.2, min(9, abs(speed))))
        dragging = false
        isTurning = true
        wake()
    }

    public func hold() {
        guard turn == nil, sheet != nil else { return }
        opened = true
        held = true
        pressed = 0
        auto = false
        wake()
    }

    public func release() {
        held = false
        hush()
    }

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
        rinsing = false
        poured = 1
        pose.dry = 0
        isPractised = true
        wake()
    }

    /// The glass follows a finger; `offset` is in page widths.
    func drag(_ offset: Double) {
        guard turn == nil else { return }
        // A finger that came down while the last glass was leaving takes hold of this one where it stands.
        if !dragging { dragging = true; grip = offset - pose.x }
        auto = false
        let next = offset - grip
        sway += (next - pose.x) * 3.2
        pose.x = next
        wake()
    }

    func endDrag() { dragging = false; wake() }

    /// A tap on the glass. An empty one takes a drop, which is how a hand finds out that it pours.
    public func nudge() {
        guard poured > 0.001 || still else {
            guard turn == nil, sheet != nil, !auto else { return }
            auto = true
            until = 0.05
            wake()
            return
        }
        guard !still else { return }
        sway += 0.55
        pose.ring = max(pose.ring, 0.7)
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
        viewers += 1
        wake()
        listen()
    }

    /// Reduce Motion was switched while the page is up.
    func settle(still: Bool) {
        self.still = still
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
        rest = 0
        rinsing = false
        pouring = nil
        switch still ? .painted : entrance {
        case .pencil: poured = 0
        case .wet: poured = 1; pose.dry = 1
        case .flooded: poured = 1; pose.dry = 1; pose.flood = 1
        case .painted: poured = 1; pose.gate = 1
        }
    }

    private func silence() {
        held = false
        auto = false
        pouring = nil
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
        guard let drink, sheet != nil, dt > 0 else { return sheet == nil ? false : true }
        pose.time += dt
        var moving = false

        if var turn {
            turn.speed += dt * 14
            pose.x -= turn.direction * turn.speed * dt
            let t = min(1, abs(pose.x) / Self.beyond)
            pose.dry = max(pose.dry, turn.dry + (1 - turn.dry) * t)
            pose.tilt += (0.10 * turn.direction * t - pose.tilt) * min(1, dt * 12)
            if t >= 1 { pose.x = -Self.beyond * turn.direction; turn.waited += dt }
            self.turn = turn
            // The next print may still be decoding; the empty page waits for it, but not for ever.
            if turn.waited > 1.5 {
                self.turn = nil
                isTurning = false
                pose.dry = turn.dry
                return true
            }
            if t >= 1, let image = sheets.first(where: { $0.id == turn.next.id })?.image {
                self.turn = nil
                isTurning = false
                self.drink = turn.next
                sheet = image
                begin(.wet)
                // It comes in as fast as the last one left.
                pose.x = Self.beyond * turn.direction
                slide = -turn.direction * min(5, turn.speed)
                sway = -0.5 * turn.direction
                landing = true
            }
            frame &+= 1
            return true
        }

        if held {
            pressed += dt
            moving = true
            // A full glass is emptied first, and only by someone who means it.
            if poured >= 1, !rinsing, pressed > 0.2 { rinsing = true; rinse = 0 }
        }
        if rinsing {
            // It goes down as if someone drank it.
            rinse = min(1, rinse + dt / 0.6)
            pose.gate = max(0, pose.gate - dt * 4)
            poured = 1 - rinse * rinse
            if rinse >= 1 { rinsing = false; poured = 0; pose.dry = 0; pose.gate = 0 }
            moving = true
        }
        if rest > 0 { rest -= dt; moving = true }
        if held || auto, !rinsing, poured < 1, rest <= 0 {
            if pose.stream < 0.5 || pose.streamTop > -0.4 { pose.streamTop = -0.8; streamHead = -0.4; pose.stream = 1 }
            streamHead = min(1.2, streamHead + dt * 4.2)
            pose.streamHead = streamHead
            let index = drink.index(at: poured)
            pose.streamColor = drink.paints[index].color
            if pouring != index {
                #if os(iOS)
                if held { touch.change() }
                #endif
                pouring = index
                sway += 0.10
            }
            if streamHead > drink.level(max(poured, 0.0001)) {
                let start = index == 0 ? 0 : drink.marks[index - 1], end = drink.marks[index]
                let speed = (end - start) / drink.beats[index] * (auto ? Self.byItself : 1)
                run(at: drink.height(poured))
                poured = min(end, poured + dt * speed)
                pose.ring += (1 - pose.ring) * min(1, dt * 4)
                if held { practice += dt; if practice > 0.6, !isPractised { isPractised = true } }
                // One bottle is set down before the next is picked up.
                if poured >= end - 1e-6, poured < 1 { poured = end; rest = 0.16 }
            }
            let height = drink.height(poured)
            sound?.fill(height)
            #if os(iOS)
            if runs { touch.fill(height) }
            #endif
            if auto, poured >= until { auto = false }
            if poured >= 1 {
                if held {
                    sound?.chime()
                    #if os(iOS)
                    touch.finish()
                    #endif
                }
                silence()
                pose.ring = 1
                sway += 0.22
            }
            moving = true
        } else {
            if pouring != nil, rest <= 0 { pouring = nil }
            if pose.stream > 0 {
                pose.streamTop += dt * 4.6
                if pose.streamTop > 1 { pose.stream = 0; pose.streamTop = 9 }
                moving = true
            }
            pose.ring *= exp(-dt * 1.7)
            if pose.ring < 0.01 { pose.ring = 0 } else { moving = true }
        }
        if poured >= 1, !rinsing {
            if pose.gate < 1 { pose.gate = min(1, pose.gate + dt / (still ? 0.3 : 1.5)); moving = true }
            if pose.dry > 0 { pose.dry = max(0, pose.dry - dt / 1.5); moving = true }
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
        if still { sway = 0; pose.tilt = 0; pose.ring = 0 }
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
