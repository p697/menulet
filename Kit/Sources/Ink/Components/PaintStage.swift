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

    public enum Entrance { case pencil, wet, painted }

    public private(set) var drink: PaintDrink?
    /// 0 is a pencil drawing, 1 a finished drink.
    public private(set) var poured = 0.0
    /// The paint going in right now, by index.
    public private(set) var pouring: Int?
    /// One glass is sliding out for the next.
    public private(set) var isTurning = false
    /// Counts drinks poured by hand to the last drop.
    public private(set) var finishes = 0
    private(set) var sheet: CGImage?
    /// Changes with every frame drawn.
    private(set) var frame = 0

    struct Pose {
        var gate = 0.0, dry = 0.0, tilt = 0.0, ring = 0.0, x = 0.0, time = 2.0
        var streamTop = 9.0, stream = 0.0, streamColor = RGB(r: 1, g: 1, b: 1)
        var light = Light.noon
    }

    struct Light: Equatable {
        var sun, reach, night, noon: Double
        var sky: RGB
        static let dawn = Light(sun: 1, reach: 1.05, night: 0, noon: 0, sky: RGB(r: 0.955, g: 0.945, b: 0.965))
        static let noon = Light(sun: 0.35, reach: 0.35, night: 0, noon: 1, sky: RGB(r: 1, g: 1, b: 1))
        static let dusk = Light(sun: -1, reach: 1.65, night: 0, noon: 0, sky: RGB(r: 0.985, g: 0.875, b: 0.795))
        static let lamp = Light(sun: -0.8, reach: 0.85, night: 1, noon: 1, sky: RGB(r: 1, g: 1, b: 1))

        /// Paper by the window: which way the light falls follows the clock.
        static func daylight(at hour: Int) -> Light {
            switch hour {
            case 5..<11: dawn
            case 11..<16: noon
            default: dusk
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
    @ObservationIgnored private var auto = false
    @ObservationIgnored private var opened = false
    @ObservationIgnored private var rinsing = false
    @ObservationIgnored private var dragging = false
    @ObservationIgnored private var streamHead = -0.7
    @ObservationIgnored private var slide = 0.0
    @ObservationIgnored private var sway = 0.0
    @ObservationIgnored private var lean = 0.0
    @ObservationIgnored private var turn: Turn?
    @ObservationIgnored private var sheets: [(id: String, image: CGImage)] = []
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private var still = false
    @ObservationIgnored private var sound: PourSound?
    #if os(iOS)
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last: CFTimeInterval = 0
    @ObservationIgnored private var motion: CMMotionManager?
    #endif

    private struct Turn {
        let next: PaintDrink
        let direction: Double
        let from: Double
        let dry: Double
        var progress = 0.0
    }

    /// Seconds a whole drink takes, by hand and when the page pours one itself.
    private static let byHand = 9.3, byItself = 7.5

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

    /// The first drink of the day pours itself, once.
    public func pourItself() {
        guard !still, !opened, poured < 1, !held else { return }
        opened = true
        auto = true
        wake()
    }

    /// Slides the next glass in from `direction` (1 is from the right).
    public func turn(to next: PaintDrink, direction: Double) {
        guard turn == nil, let drink, next.id != drink.id else { return }
        silence()
        guard !still else {
            show(next, entrance: .painted)
            return
        }
        warm([next.id])
        turn = Turn(next: next, direction: direction, from: pose.x, dry: pose.dry)
        isTurning = true
        wake()
    }

    public func hold() {
        guard turn == nil, sheet != nil else { return }
        opened = true
        if poured >= 1 { rinsing = true }
        held = true
        auto = false
        if L10n.defaults.object(forKey: MixingSoundPlayer.preferenceKey) as? Bool ?? true {
            if sound == nil { sound = PourSound() }
            sound?.start(at: rinsing ? 0 : poured)
        }
        wake()
    }

    public func release() {
        held = false
        sound?.stop()
    }

    /// Finishes the drink at once, for a tap where holding is not possible.
    public func finish() {
        silence()
        rinsing = false
        poured = 1
        pose.dry = 0
        wake()
    }

    /// The glass follows a finger; `offset` is in page widths.
    func drag(_ offset: Double) {
        guard turn == nil else { return }
        dragging = true
        auto = false
        sway += (offset - pose.x) * 3.2
        pose.x = offset
        wake()
    }

    func endDrag() { dragging = false; wake() }

    /// A tap on the glass.
    public func nudge() {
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

    func disappear() {
        viewers = max(0, viewers - 1)
        guard viewers == 0 else { return }
        silence()
        #if os(iOS)
        link?.isPaused = true
        motion?.stopDeviceMotionUpdates()
        #endif
    }

    // MARK: The clock

    private func begin(_ entrance: Entrance) {
        let light = pose.light
        pose = Pose()
        pose.light = light
        slide = 0
        rinsing = false
        pouring = nil
        switch still ? .painted : entrance {
        case .pencil: poured = 0
        case .wet: poured = 1; pose.dry = 1
        case .painted: poured = 1; pose.gate = 1
        }
    }

    private func silence() {
        held = false
        auto = false
        pouring = nil
        sound?.stop()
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

    /// The liquid stays level while the phone leans.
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
                guard abs(next - self.lean) > 0.004 else { return }
                self.lean = next
                self.wake()
            }
        }
        #endif
    }

    /// Moves everything on by `dt`. False once nothing is left to move.
    @discardableResult func step(_ dt: Double) -> Bool {
        guard let drink, sheet != nil, dt > 0 else { return sheet == nil ? false : true }
        pose.time += dt
        var moving = false

        if var turn {
            turn.progress = min(1, turn.progress + dt / 0.42)
            let t = turn.progress
            pose.x = turn.from + (-1.25 * turn.direction - turn.from) * t * t
            pose.dry = turn.dry + (1 - turn.dry) * t
            pose.tilt += (0.10 * turn.direction * t - pose.tilt) * min(1, dt * 12)
            self.turn = turn
            // The next print may still be decoding; the empty page waits for it.
            if t >= 1, let image = sheets.first(where: { $0.id == turn.next.id })?.image {
                self.turn = nil
                isTurning = false
                self.drink = turn.next
                sheet = image
                begin(.wet)
                pose.x = 1.25 * turn.direction
                sway = -0.5 * turn.direction
            }
            frame &+= 1
            return true
        }

        if rinsing {
            pose.gate = max(0, pose.gate - dt * 3.2)
            pose.dry = min(1, pose.dry + dt * 2.6)
            if pose.gate <= 0, pose.dry >= 1 { rinsing = false; poured = 0; pose.dry = 0 }
            moving = true
        }
        if held || auto, !rinsing, poured < 1 {
            if pose.stream < 0.5 { pose.streamTop = -0.7; streamHead = -0.7; pose.stream = 1 }
            streamHead = min(1.2, streamHead + dt * 4.2)
            let index = drink.index(at: poured)
            pose.streamColor = drink.paints[index].color
            if pouring != index { pouring = index; sway += 0.10 }
            if streamHead > 0.2 {
                poured = min(1, poured + dt / (auto ? Self.byItself : Self.byHand))
                pose.ring += (1 - pose.ring) * min(1, dt * 4)
            }
            sound?.fill(poured)
            if poured >= 1 {
                if held { finishes += 1; sound?.chime() }
                silence()
                pose.ring = 1
                sway += 0.22
            }
            moving = true
        } else {
            if pouring != nil { pouring = nil }
            if pose.stream > 0 {
                pose.streamTop += dt * 4.6
                if pose.streamTop > 1 { pose.stream = 0; pose.streamTop = 9 }
                moving = true
            }
            pose.ring *= exp(-dt * 1.7)
            if pose.ring < 0.01 { pose.ring = 0 } else { moving = true }
        }
        if poured >= 1, !rinsing {
            if pose.gate < 1 { pose.gate = min(1, pose.gate + dt / (still ? 0.3 : 2.1)); moving = true }
            if pose.dry > 0 { pose.dry = max(0, pose.dry - dt / 1.5); moving = true }
        }
        if !dragging, abs(pose.x) > 0.0005 || abs(slide) > 0.0005 {
            let pull = -pose.x * 70 - slide * 13.5
            slide += pull * dt
            pose.x += slide * dt
            sway += pull * dt * 0.05
            moving = true
        }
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
